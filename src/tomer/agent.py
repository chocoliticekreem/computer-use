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

from tomer import incidents, memory
from tomer.drivers import Driver
from tomer.drivers.base import SCROLLS

MODEL = os.environ.get("TOMER_MODEL", "holo4-27b")
# Anchored at the label start: only buttons that commit something, not navigation that mentions it.
RISKY = re.compile(
    r"^\W*(pay|place(\s+(your|my|the))?\s+order|order\s+now|submit|send|confirm|buy|purchase|subscribe"
    r"|request(\s+a)?\s+refund|(get|issue)(\s+a)?\s+refund|refund|start(\s+a)?\s+return"
    r"|start(\s+(your|my|a))?\s+(free\s+)?trial|top\s?up|transfer|tip|donate|book(\s+now)?"
    r"|file(\s+a)?\s+(claim|dispute|complaint)|open(\s+a)?\s+dispute|continue\s+to\s+pay(ment)?"
    r"|complete\s+(purchase|order|payment)|delete|cancel\s+(order|subscription|membership|booking|plan))\b",
    re.I,
)
# The user's hard limits: personal data and money apps are never opened, whatever the task says.
OFF_LIMITS = {
    a.strip().lower()
    for a in os.environ.get(
        "TOMER_OFF_LIMITS", "Photos,App Store,Wallet,AlipayHK,Tap & Go,Camera,Messages,Mail,Banking"
    ).split(",")
    if a.strip()
}
# Demo safety: real consumer apps are swapped for our parody mock apps (mockapps/) so a live demo never
# touches a real account. Any mention in the task, open_app, or typed search text is translated.
MOCK_MODE = os.environ.get("TOMER_MOCK", "1") != "0"
MOCK_APPS = {
    "uber eats": "Munch Box", "deliveroo": "Eat Me", "just eat": "Eat Me", "uber": "Ryde Me",
    "ebay": "FondleBay", "vinted": "Strippd", "evri": "Big Package", "joybuy": "Lingbuy", "bolt": "Bonk",
    "amazon": "Amazin", "tesco": "Tease-co", "popeyes": "Pop Thighs",
    "jd wetherspoon": "WetHerSpoons", "wetherspoons": "WetHerSpoons", "wetherspoon": "WetHerSpoons", "spoons": "WetHerSpoons",
    "greene king": "Greene Kink", "lyft": "Pull", "blablacar": "Pull",
}
_MOCK_RE = re.compile(r"\b(" + "|".join(re.escape(k) for k in sorted(MOCK_APPS, key=len, reverse=True)) + r")('s)?\b", re.I)


def mockify(text: str) -> str:
    """Rewrite real app/brand names to their parody mock app ("Open Deliveroo" -> "Open Eat Me")."""
    if not MOCK_MODE:
        return text
    return _MOCK_RE.sub(lambda m: MOCK_APPS[m.group(1).lower()] + (m.group(2) or ""), text)


if MOCK_MODE:  # the real apps themselves are hard-blocked, the parodies are the only way in
    # (skip names that ARE a mock app's name once lowercased, e.g. "wetherspoons" vs "WetHerSpoons")
    OFF_LIMITS |= {k for k in MOCK_APPS if k != "popeyes" and k not in {v.lower() for v in MOCK_APPS.values()}}
OFF_LIMITS_MSG = "REFUSED: {app} is off-limits on this phone (the user's rule). Do not open it; call answer."
OBSERVE_TRIES = 3
SKIPPED = "SKIPPED: one action per step, re-observe first"

SYSTEM_PROMPT = """You are Tomer, an agent that acts on the user's behalf on their real iPhone.
You see one screenshot of the phone per step and do exactly one action per step.

Rules:
- Work like a careful human: open the right app, read the screen, tap clearly visible controls.
- Coordinates are integers 0-1000 relative to the screenshot (0,0 top-left).
- After typing into a search field, tap the suggestion or the keyboard's search key.
- If a popup, cookie banner or tooltip blocks you, dismiss it first.
- Do ANY irreversible or money-related step (submitting a claim, refund request, payment, order,
  message, dispute, cancellation) with submit, giving a plain-English summary of exactly what will
  be sent. submit asks the user and only taps if they approve. Never submit any other way.
- Set irreversible=true on a click that pays, orders, sends, submits or requests anything.
- If the user denies a step, do not retry it: call answer.
- Never open or look inside these apps, even if asked: {off_limits}.{mock_rule}
- If you are stuck after 3 attempts at the same thing, try a different route (search, help menu),
  or call ask_helper to get advice from a second agent that looks at the same screen.
- If an observation says your last action did not change the screen, the tap missed: aim at the
  centre of the control itself (for text boxes, the grey input field), do not repeat it blindly.
- You only remember the last 3 screenshots. Whenever you reach a screen with numbers you need later
  (a basket total, fees, a deal price, a delivery date), call note with ALL of them before moving on.
  Build your final answer from your notes.
- If the task names several apps (a comparison), open and read EACH of them during this run before you
  answer. Never answer prices, totals or statuses from memory, lessons or an earlier run: only from what
  you saw on screen in this run.
- When the task is done, or you reached the requested stopping point, call answer with a short
  report of what you saw and did, including any prices or reference numbers on screen."""
SYSTEM_PROMPT = SYSTEM_PROMPT.replace("{off_limits}", ", ".join(sorted(OFF_LIMITS))).replace(
    "{mock_rule}",
    "\n- This is a demo phone: only use the demo apps "
    + ", ".join(sorted(set(MOCK_APPS.values()) - {"Pop Thighs"}))
    + ". They are the stand-ins for the real apps (Eat Me = Deliveroo, Munch Box = Uber Eats, Ryde Me = Uber, "
    "FondleBay = eBay, Strippd = Vinted, Big Package = Evri, Lingbuy = Joybuy, Bonk = Bolt, Amazin = Amazon, "
    "Tease-co = Tesco, WetHerSpoons = Wetherspoons, Greene Kink = Greene King, Pull = Lyft). Open them with open_app using these names."
    if MOCK_MODE else "",
)


def _off_limits(label: str) -> bool:
    """True when a label names an off-limits app itself ("Photos", "Photos app"), not text that mentions it."""
    words = re.sub(r"[^\w&\s]", " ", label.lower()).split()
    while words and words[-1] in ("app", "icon", "application"):
        words.pop()
    return " ".join(words) in OFF_LIMITS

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
                    "irreversible": {
                        "type": "boolean",
                        "description": "true if this tap pays, orders, sends, submits or requests anything",
                    },
                },
                "required": ["element", "x", "y", "irreversible"],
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
                "properties": {"content": {"type": "string"}},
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
            "name": "submit",
            "description": "Do an irreversible step (pay, order, send, submit, request). Asks the user "
            "first and taps (x,y) or presses key only if they approve.",
            "parameters": {
                "type": "object",
                "properties": {
                    "summary": {"type": "string", "description": "Exactly what will be sent or paid"},
                    "element": {"type": "string", "description": "Visible label of the button"},
                    "x": {"type": "integer", "description": "X coordinate as integer in [0, 1000]"},
                    "y": {"type": "integer", "description": "Y coordinate as integer in [0, 1000]"},
                    "key": {"type": "string", "enum": ["return"], "description": "Press Return instead of tapping"},
                },
                "required": ["summary"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "note",
            "description": "Write down facts you can see right now (prices, every fee, totals, promos, dates, "
            "reference numbers) so you still have them later. Old screenshots are forgotten; notes are not.",
            "parameters": {
                "type": "object",
                "properties": {"content": {"type": "string", "description": "e.g. 'Munch Box basket: subtotal £5.49, delivery £0.99 (was £1.99), service £1.82, small order £6.51, total £14.81'"}},
                "required": ["content"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "ask_helper",
            "description": "Ask a second, more careful agent for advice when stuck. It sees the current screen "
            "and your recent actions and replies with what to do next.",
            "parameters": {
                "type": "object",
                "properties": {"question": {"type": "string", "description": "What you are stuck on"}},
                "required": ["question"],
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

Emit = Callable[[str, dict], None]
Approve = Callable[[str], bool]


def _client() -> OpenAI:
    key = os.environ.get("HAI_API_KEY") or dotenv_values(Path.home() / ".config/hai/.env").get("HAI_API_KEY")
    if not key:
        raise RuntimeError("HAI_API_KEY missing: run `holo login --key` or export it")
    # The H API occasionally hangs for minutes: cap each call and retry instead of freezing the run.
    return OpenAI(base_url="https://api.hcompany.ai/v1/", api_key=key,
                  timeout=float(os.environ.get("TOMER_MODEL_TIMEOUT", "40")), max_retries=2)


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


def _point(args: dict) -> tuple[float, float]:
    """0..1000 model coordinates -> 0..1 fractions, validated before any approval is asked."""
    try:
        return tuple(min(max(int(args[k]), 0), 1000) / 1000 for k in ("x", "y"))
    except (KeyError, TypeError, ValueError):
        raise ValueError("needs integer x and y in [0, 1000] (or key='return' for submit)") from None


@dataclass
class Run:
    task: str
    driver: Driver
    emit: Emit
    approve: Approve
    max_steps: int = 60
    context: list = field(default_factory=list)  # earlier turns in this chat: [{"task", "answer"}]
    prior: list = field(default_factory=list)    # full message history of recent earlier turns (no system msg)
    messages: list = field(default_factory=list)  # this run's full message list, readable after run()
    stop_requested: bool = False
    steps: list[dict] = field(default_factory=list)
    learn: bool = field(default_factory=lambda: os.environ.get("TOMER_LEARN", "1") != "0")
    max_helper_calls: int = 4
    _sig: object = None
    _b64: str = ""
    _client: object = None
    _helper_calls: int = 0
    _no_change: int = 0
    _visited: set = field(default_factory=set)
    notes: list = field(default_factory=list)
    _img: object = None
    _last_tap: tuple | None = None
    _early_answers: int = 0

    def _required_apps(self) -> set[str]:
        """Mock apps a comparison task names: each must be opened before answering."""
        if not MOCK_MODE:
            return set()
        t = self.task.lower()
        return {v for v in set(MOCK_APPS.values()) - {"Pop Thighs"} if re.search(rf"\b{re.escape(v.lower())}", t)}

    def _note_visit(self, name: str, args: dict) -> None:
        label = str(args.get("name") or args.get("element") or "").lower()
        for app in self._required_apps():
            if app.lower() in label and (name == "open_app" or "icon" in label or "app" in label):
                self._visited.add(app)

    def _observe(self) -> dict:
        screen = self.driver.screenshot()
        b64 = screen.jpeg_b64()
        self._sig, self._b64 = memory.signature(screen.image), b64
        self._img = screen.image
        self.emit("screen", {"jpeg_b64": b64, "w": screen.width, "h": screen.height})
        return {
            "role": "user",
            "content": [
                {"type": "text", "text": "<observation>\n"},
                {"type": "image_url", "image_url": {"url": f"data:image/jpeg;base64,{b64}"}},
                {"type": "text", "text": "\n</observation>"},
            ],
        }

    def _ask(self, summary: str) -> bool:
        self.emit("approval", {"summary": summary})
        ok = self.approve(summary) and not self.stop_requested
        self.emit("approval_result", {"approved": ok, "summary": summary})
        return ok

    def _tap(self, point: tuple[float, float]) -> None:
        self.driver.tap(*point)
        self._last_tap = point
        time.sleep(1.2)

    def _type_verified(self, text: str) -> str:
        """Type, then check the text actually appeared. If nothing changed, the field wasn't focused:
        tap the field we last tapped (or the model's guess) again and retype once."""
        d = self.driver
        before = self._img
        d.type_text(text)
        time.sleep(0.8)
        if before is None or os.environ.get("TOMER_VERIFY_TYPING", "1") == "0":
            return "typed"
        try:
            after = d.screenshot().image
        except Exception:
            return "typed"
        if memory.text_appeared(before, after):
            return "typed"
        if self._last_tap is None:
            return ("typed, but NOTHING appeared on screen: the text box was not focused. Tap the text box itself "
                    "(the input field, not its label), then write again.")
        self.emit("error", {"error": "typing didn't appear: re-focusing the text box and retyping"})
        d.tap(*self._last_tap)
        time.sleep(0.8)
        d.type_text(text)
        time.sleep(0.8)
        try:
            again = d.screenshot().image
        except Exception:
            return "typed (re-focused the field and retyped)"
        if memory.text_appeared(before, again):
            return "typed (the field wasn't focused at first: re-tapped it and retyped)"
        return ("typed twice but NOTHING appeared: the field is not focused or not a text box. Tap the input "
                "field itself (look for the placeholder text inside the box), then write again.")

    def _execute(self, name: str, args: dict) -> str:
        d = self.driver
        if name == "open_app" and isinstance(args.get("name"), str):
            args["name"] = mockify(args["name"])
        if name == "write" and isinstance(args.get("content"), str):
            args["content"] = mockify(args["content"])  # "Popeyes" typed into search -> "Pop Thighs"
        if name in ("click", "open_app", "write"):
            label = str(args.get("element") or args.get("name") or args.get("content") or "")
            if _off_limits(label):
                return OFF_LIMITS_MSG.format(app=label.strip())
        if name == "click":
            element, point = str(args.get("element", "")), _point(args)
            if str(args.get("irreversible")).lower() == "true" or RISKY.search(element):
                if not self._ask(f"Tap \u201c{element}\u201d"):
                    return "DENIED: the user did not approve this. Do not retry it; call answer."
                self._tap(point)
                return f"tapped {element} (approved by the user)"
            self._tap(point)
            return f"tapped {element}"
        if name == "submit":
            point = None if args.get("key") == "return" else _point(args)
            # The user approves the button too, not just the model's own description of it.
            how = "press Return" if point is None else f"tap \u201c{args.get('element') or 'the button'}\u201d"
            if not self._ask(f"{args['summary']} ({how})"):
                return "DENIED: do not submit. Call answer."
            if point:
                self._tap(point)
            else:
                d.press_enter()
                time.sleep(1.2)
            return f"submitted: {args['summary']}"
        if name == "write":
            # A newline is a Return key press on the phone, which would send or submit ungated.
            if any(c in args["content"] for c in "\r\n"):
                return "ERROR: no newlines in write; type one line, then use submit with key='return' to send"
            result = self._type_verified(args["content"])
            if args.get("press_enter"):
                return result + "; Return was NOT pressed: tap the on-screen key, or use submit with key='return'"
            return result
        if name == "scroll":
            if args.get("direction") not in SCROLLS:
                return f"ERROR: direction must be one of {sorted(SCROLLS)}"
            d.scroll(args["direction"])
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
        if name == "ask_helper":
            return "HELPER: " + self._helper(str(args.get("question", "")))
        if name == "note":
            self.notes.append(str(args.get("content", "")))
            return "noted. Your notes so far:\n" + "\n".join(f"- {n}" for n in self.notes)
        return f"unknown tool {name}"

    def _observe_retrying(self, step: int) -> dict | str:
        """A Mirroring pause or a dropped phoned frame is usually transient: retry before giving up.
        Returns the observation message, or the last error once every attempt failed."""
        error = ""
        for attempt in range(1, OBSERVE_TRIES + 1):
            if attempt > 1:
                if self.stop_requested:
                    break
                time.sleep(2.0)
            try:
                return self._observe()
            except Exception as e:
                error = str(e)
                self.emit("error", {"step": step, "error": f"screenshot failed ({attempt}/{OBSERVE_TRIES}): {e}"})
        return error

    def _helper(self, question: str) -> str:
        if self._helper_calls >= self.max_helper_calls:
            return "helper budget used up for this run: try a different route yourself"
        self._helper_calls += 1
        self.emit("helper", {"question": question or "stuck"})
        try:
            advice = memory.ask_helper(self._client, self.task, self.steps, self._b64, question)
        except Exception as e:
            advice = f"(helper unavailable: {e})"
        self.emit("helper_advice", {"advice": advice})
        # The helper only advises; anything that sends, pays or submits still goes through submit + approval.
        return advice + "\n(Reminder: never tap send/pay/submit/confirm directly; use the submit tool.)"

    def _stuck_note(self, before) -> str:
        """Compare the screen before and after the last action; nudge or call the helper when stuck."""
        last = self.steps[-1] if self.steps else None
        if not last or last["tool"] not in ("click", "write", "scroll", "back", "open_app"):
            return ""
        if memory.changed(before, self._sig):
            self._no_change = 0
            return ""
        self._no_change += 1
        last["result"] = f"{last['result']} [screen did not change]"
        note = (f"Note: your last action ({last['tool']} {last['args'].get('element', '')}) did NOT visibly "
                "change the screen. It probably missed.")
        repeats = sum(1 for s in self.steps[-4:] if s["tool"] == last["tool"] and s["args"] == last["args"])
        if self.learn and (self._no_change >= 2 or repeats >= 3):
            self._no_change = 0
            note += "\nAdvice from the helper agent:\n" + self._helper("My actions are not changing the screen.")
        return note

    def _learn(self, outcome: str, answer: str) -> None:
        if not (self.learn and self.steps):
            return
        try:
            saved = memory.reflect(self._client, self.task, self.steps, outcome, answer, self._b64)
        except Exception as e:
            self.emit("error", {"error": f"reflection failed: {e}"})
            return
        if saved.get("lessons") or saved.get("playbook"):
            self.emit("learned", saved)

    def _stopped(self, steps: int) -> str:
        self.emit("done", {"answer": "Stopped by user.", "steps": steps})
        return "Stopped by user."

    def run(self) -> str:
        if incidents.enabled():  # mirror approvals / stuck / lost phone / failures into incident.io
            alerts, emit = incidents.RunAlerts(self.task), self.emit
            self.emit = lambda kind, data: (emit(kind, data), alerts(kind, data))[0]
        self._outcome = "failed"
        demo_task = mockify(self.task)
        if demo_task != self.task:
            self.emit("mock", {"task": demo_task, "original": self.task})
            self.task = demo_task
        answer = self._loop()
        if not self.stop_requested:
            self._learn(self._outcome, answer)
        return answer

    def _loop(self) -> str:
        client = self._client = _client()
        system = SYSTEM_PROMPT
        if self.learn:
            known = memory.recall(self.task)
            if known:
                system += "\n\n" + known
                self.emit("recall", {"apps": memory.apps_in(self.task), "chars": len(known)})
        messages: list[dict] = [{"role": "system", "content": system}]
        # The chat so far: older turns as summaries, recent turns in full (actions, notes, results), so a
        # follow-up ("now book the cheapest") has the whole context. Screenshots are trimmed to the last 3.
        for turn in self.context[-12:]:
            messages.append({"role": "user", "content": f"(earlier task) {turn['task']}"})
            messages.append({"role": "assistant", "content": f"(earlier answer) {turn['answer']}"})
        messages.extend(self.prior)
        self.messages = messages
        if self.context or self.prior:
            messages.append({"role": "user", "content": "This is a follow-up in the same chat. The phone is still "
                             "where the last task left it: continue from the current screen if it fits.\n\n" + self.task})
        else:
            messages.append({"role": "user", "content": self.task})
        self.emit("start", {"task": self.task, "driver": self.driver.name, "model": MODEL})
        if hasattr(self.driver, "new_run"):
            self.driver.new_run()
        if os.environ.get("TOMER_START_HOME", "0") == "1":
            try:  # start from a clean home screen so a leftover app screen can't be mistaken for the answer
                self.driver.home()
                time.sleep(2.0)  # let the home animation finish so the first screenshot isn't the last app
            except Exception as e:
                self.emit("error", {"step": 0, "error": f"home at start failed: {e}"})
        for step in range(1, self.max_steps + 1):
            if self.stop_requested:
                return self._stopped(step - 1)
            before = self._sig
            observation = self._observe_retrying(step)
            if self.stop_requested:
                return self._stopped(step - 1)
            if isinstance(observation, str):
                answer = f"Lost sight of the phone: {observation}"
                self.emit("done", {"answer": answer, "steps": step - 1})
                return answer
            note = self._stuck_note(before)
            if note:
                observation["content"].insert(0, {"type": "text", "text": note + "\n"})
            messages.append(observation)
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
            if self.stop_requested:
                return self._stopped(step - 1)
            msg = resp.choices[0].message
            calls = msg.tool_calls or []
            dumped = [c.model_dump() for c in calls]
            messages.append({"role": "assistant", "content": msg.content, "tool_calls": dumped})
            if not calls:
                continue
            # One action per step: later calls were planned on a screen that the first one changes.
            call, name = calls[0], calls[0].function.name
            try:
                args = json.loads(call.function.arguments or "{}")
            except json.JSONDecodeError:
                args = None
            if not isinstance(args, dict):
                result = "ERROR: invalid JSON arguments, resend the call"
                self.emit("error", {"step": step, "error": f"{name}: {result}"})
            else:
                self.emit("action", {"step": step, "tool": name, "args": args, "think_s": round(time.time() - t0, 1)})
                missing = sorted(self._required_apps() - self._visited) if name == "answer" else []
                if missing and len(self._required_apps()) > 1 and self._early_answers < 2:
                    self._early_answers += 1
                    result = (f"NOT DONE: this task compares several apps and you have not opened {', '.join(missing)} "
                              "in this run. Open it now (open_app), read its screen, then answer with every app.")
                    self.emit("error", {"step": step, "error": f"answer rejected: {', '.join(missing)} not checked yet"})
                    self.steps.append({"step": step, "tool": name, "args": args, "result": result})
                    messages.append({"role": "tool", "tool_call_id": call.id, "content": result})
                    for extra in calls[1:]:
                        messages.append({"role": "tool", "tool_call_id": extra.id, "content": SKIPPED})
                    continue
                if name == "answer":
                    # close the tool call so this transcript can be continued by the next chat message
                    messages.append({"role": "tool", "tool_call_id": call.id, "content": "answer delivered to the user"})
                    self._outcome = "success"
                    self.emit("done", {"answer": args.get("content", ""), "steps": step})
                    return args.get("content", "")
                try:
                    result = self._execute(name, args)
                    if name in ("open_app", "click") and not str(result).startswith(("ERROR", "REFUSED")):
                        self._note_visit(name, args)
                except Exception as e:  # surface driver failures to the model so it can recover
                    result = f"ERROR: {e}"
                    self.emit("error", {"step": step, "error": str(e)})
                self.steps.append({"step": step, "tool": name, "args": args, "result": result})
            messages.append({"role": "tool", "tool_call_id": call.id, "content": result})
            for extra in calls[1:]:
                messages.append({"role": "tool", "tool_call_id": extra.id, "content": SKIPPED})
        self.emit("done", {"answer": "Step budget exhausted.", "steps": self.max_steps})
        return "Step budget exhausted."
