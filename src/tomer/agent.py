"""Tomer's agent loop: phone screenshot -> Holo4 (H Models API) -> one action -> repeat."""

import json
import os
import re
import time
from collections.abc import Callable
from dataclasses import dataclass, field
from pathlib import Path

from dotenv import dotenv_values
from openai import OpenAI

from tomer.drivers import Driver

MODEL = os.environ.get("TOMER_MODEL", "holo4-27b")
RISKY = re.compile(
    r"\b(pay|place order|confirm|checkout|submit|send|request refund|buy|book|order now|delete|cancel)\b",
    re.I,
)

SYSTEM_PROMPT = """You are Tomer, an agent that acts on the user's behalf on their real iPhone.
You see one screenshot of the phone per step and do exactly one action per step.

Rules:
- Work like a careful human: open the right app, read the screen, tap clearly visible controls.
- Coordinates are integers 0-1000 relative to the screenshot (0,0 top-left).
- After typing into a search field, use press_enter or tap the suggestion.
- If a popup, cookie banner or tooltip blocks you, dismiss it first.
- Before ANY irreversible or money-related step (submitting a claim, refund request, payment,
  order, message, dispute, cancellation), call request_approval with a plain-English summary of
  exactly what will be sent, and wait. Never submit without approval.
- If you are stuck after 3 attempts at the same thing, try a different route (search, help menu).
- When the task is done, or you reached the requested stopping point, call answer with a short
  report of what you saw and did, including any prices or reference numbers on screen."""

TOOLS = [
    {
        "type": "function",
        "function": {
            "name": "click",
            "description": "Tap an element on the phone screen.",
            "parameters": {
                "type": "object",
                "properties": {
                    "element": {"type": "string", "description": "Visible label of what you tap"},
                    "x": {"type": "integer", "description": "X coordinate as integer in [0, 1000]"},
                    "y": {"type": "integer", "description": "Y coordinate as integer in [0, 1000]"},
                },
                "required": ["element", "x", "y"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "write",
            "description": "Type text into the currently focused field (tap the field first).",
            "parameters": {
                "type": "object",
                "properties": {
                    "content": {"type": "string"},
                    "press_enter": {"type": "boolean", "default": False},
                },
                "required": ["content"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "scroll",
            "description": "Scroll the screen. 'down' reveals content further down.",
            "parameters": {
                "type": "object",
                "properties": {"direction": {"type": "string", "enum": ["up", "down", "left", "right"]}},
                "required": ["direction"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "open_app",
            "description": "Open an installed app by its exact name.",
            "parameters": {
                "type": "object",
                "properties": {"name": {"type": "string"}},
                "required": ["name"],
            },
        },
    },
    {
        "type": "function",
        "function": {"name": "back", "description": "Go back one screen.", "parameters": {"type": "object", "properties": {}}},
    },
    {
        "type": "function",
        "function": {"name": "home", "description": "Go to the home screen.", "parameters": {"type": "object", "properties": {}}},
    },
    {
        "type": "function",
        "function": {
            "name": "wait",
            "description": "Wait for the screen to load.",
            "parameters": {
                "type": "object",
                "properties": {"seconds": {"type": "number", "default": 2}},
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "request_approval",
            "description": "Ask the user to approve an irreversible step before doing it.",
            "parameters": {
                "type": "object",
                "properties": {"summary": {"type": "string", "description": "Exactly what will be submitted"}},
                "required": ["summary"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "answer",
            "description": "Finish the task with a short report for the user.",
            "parameters": {
                "type": "object",
                "properties": {"content": {"type": "string"}},
                "required": ["content"],
            },
        },
    },
]

SCROLLS = {
    "down": (0.5, 0.75, 0.5, 0.3),
    "up": (0.5, 0.3, 0.5, 0.75),
    "left": (0.85, 0.5, 0.15, 0.5),
    "right": (0.15, 0.5, 0.85, 0.5),
}

Emit = Callable[[str, dict], None]
Approve = Callable[[str], bool]


def _client() -> OpenAI:
    key = os.environ.get("HAI_API_KEY") or dotenv_values(Path.home() / ".config/hai/.env").get("HAI_API_KEY")
    if not key:
        raise RuntimeError("HAI_API_KEY missing: run `holo login --key` or export it")
    return OpenAI(base_url="https://api.hcompany.ai/v1/", api_key=key)


def _trim_images(messages: list[dict], keep: int = 3) -> None:
    seen = 0
    for m in reversed(messages):
        if m["role"] != "user" or not isinstance(m["content"], list):
            continue
        for i, part in enumerate(m["content"]):
            if part.get("type") == "image_url":
                seen += 1
                if seen > keep:
                    m["content"][i] = {"type": "text", "text": "[screenshot evicted]"}


@dataclass
class Run:
    task: str
    driver: Driver
    emit: Emit
    approve: Approve
    max_steps: int = 40
    stop_requested: bool = False
    steps: list[dict] = field(default_factory=list)
    _approved: bool = False

    def _observe(self) -> dict:
        screen = self.driver.screenshot()
        b64 = screen.jpeg_b64()
        self.emit("screen", {"jpeg_b64": b64, "w": screen.width, "h": screen.height})
        return {
            "role": "user",
            "content": [
                {"type": "text", "text": "<observation>\n"},
                {"type": "image_url", "image_url": {"url": f"data:image/jpeg;base64,{b64}"}},
                {"type": "text", "text": "\n</observation>"},
            ],
        }

    def _execute(self, name: str, args: dict) -> str:
        d = self.driver
        if name == "click":
            if RISKY.search(args.get("element", "")) and not self._approved:
                return "BLOCKED: this looks irreversible. Call request_approval first."
            self._approved = False
            d.tap(args["x"] / 1000, args["y"] / 1000)
            time.sleep(1.2)
            return f"tapped {args.get('element')}"
        if name == "write":
            d.type_text(args["content"])
            if args.get("press_enter"):
                d.press_enter()
            time.sleep(0.8)
            return "typed"
        if name == "scroll":
            d.swipe(*SCROLLS[args["direction"]])
            time.sleep(0.8)
            return f"scrolled {args['direction']}"
        if name == "open_app":
            d.open_app(args["name"])
            time.sleep(2.0)
            return f"opened {args['name']}"
        if name == "back":
            d.back()
            time.sleep(0.8)
            return "went back"
        if name == "home":
            d.home()
            time.sleep(0.8)
            return "home"
        if name == "wait":
            time.sleep(min(float(args.get("seconds", 2)), 10))
            return "waited"
        if name == "request_approval":
            self.emit("approval", {"summary": args["summary"]})
            ok = self.approve(args["summary"])
            self._approved = ok
            self.emit("approval_result", {"approved": ok})
            return "APPROVED: go ahead with exactly that step." if ok else "DENIED: do not submit. Call answer."
        return f"unknown tool {name}"

    def run(self) -> str:
        client = _client()
        messages: list[dict] = [
            {"role": "system", "content": SYSTEM_PROMPT},
            {"role": "user", "content": self.task},
        ]
        self.emit("start", {"task": self.task, "driver": self.driver.name, "model": MODEL})
        for step in range(1, self.max_steps + 1):
            if self.stop_requested:
                self.emit("done", {"answer": "Stopped by user.", "steps": step - 1})
                return "Stopped by user."
            messages.append(self._observe())
            _trim_images(messages)
            t0 = time.time()
            resp = client.chat.completions.create(
                model=MODEL,
                messages=messages,
                tools=TOOLS,
                tool_choice="required",
                temperature=0.8,
                reasoning_effort=os.environ.get("TOMER_EFFORT", "low"),
            )
            msg = resp.choices[0].message
            messages.append(
                {
                    "role": "assistant",
                    "content": msg.content,
                    "tool_calls": [tc.model_dump() for tc in msg.tool_calls or []],
                }
            )
            if not msg.tool_calls:
                continue
            for call in msg.tool_calls:
                name = call.function.name
                args = json.loads(call.function.arguments or "{}")
                self.emit("action", {"step": step, "tool": name, "args": args, "think_s": round(time.time() - t0, 1)})
                if name == "answer":
                    self.emit("done", {"answer": args.get("content", ""), "steps": step})
                    return args.get("content", "")
                try:
                    result = self._execute(name, args)
                except Exception as e:  # surface driver failures to the model so it can recover
                    result = f"ERROR: {e}"
                    self.emit("error", {"step": step, "error": str(e)})
                self.steps.append({"step": step, "tool": name, "args": args, "result": result})
                messages.append({"role": "tool", "tool_call_id": call.id, "content": result})
        self.emit("done", {"answer": "Step budget exhausted.", "steps": self.max_steps})
        return "Step budget exhausted."
