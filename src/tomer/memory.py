"""Tomer's self-learning memory: lessons per app, playbooks per task, and a helper agent for when it's stuck.

knowledge/
  lessons/<app>.md      bullet list of things learned the hard way in that app ("tap the text box itself...")
  playbooks/<slug>.md   the route that worked for a task, written after a successful run

Before a run, recall() puts the relevant lessons and the closest playbook into the system prompt.
After a run, reflect() asks the model what went wrong / what worked and appends to those files.
"""

import json
import os
import re
from datetime import date
from pathlib import Path

from PIL import Image, ImageChops, ImageStat

KNOWLEDGE = Path(os.environ.get("TOMER_KNOWLEDGE", Path(__file__).resolve().parents[2] / "knowledge"))
HELPER_MODEL = os.environ.get("TOMER_HELPER_MODEL", "holo4-27b")
MAX_LESSONS_PER_APP = 40

KNOWN_APPS = [
    "deliveroo", "uber eats", "uber", "ebay", "vinted", "evri", "amazon", "bolt", "just eat", "mail",
    "gmail", "settings", "safari", "tesco", "sainsbury's", "monzo", "revolut", "whatsapp", "instagram",
]

_WORD = re.compile(r"[a-z0-9']+")
_STOP = {"the", "a", "an", "and", "or", "to", "of", "in", "on", "my", "me", "it", "is", "for", "with", "do",
         "not", "find", "open", "app", "then", "that", "this", "from", "your", "you", "i", "be", "at", "any"}


def slug(s: str) -> str:
    return re.sub(r"[^a-z0-9]+", "-", s.lower()).strip("-")[:60] or "task"


def _words(s: str) -> set[str]:
    return {w for w in _WORD.findall(s.lower()) if w not in _STOP and len(w) > 2}


def apps_in(text: str) -> list[str]:
    """Apps named in a task: the built-in list plus any app we already have lessons for."""
    t = text.lower()
    known = set(KNOWN_APPS) | {p.stem.replace("-", " ") for p in (KNOWLEDGE / "lessons").glob("*.md")}
    found = [a for a in sorted(known, key=len, reverse=True) if re.search(rf"\b{re.escape(a)}\b", t)]
    # "uber eats" already covers "uber"
    return [a for a in found if not any(a != b and a in b for b in found)]


def _lesson_path(app: str) -> Path:
    return KNOWLEDGE / "lessons" / f"{slug(app)}.md"


def read_lessons(app: str) -> list[str]:
    p = _lesson_path(app)
    if not p.exists():
        return []
    return [ln[2:].strip() for ln in p.read_text().splitlines() if ln.startswith("- ")]


def add_lessons(app: str, lessons: list[str]) -> list[str]:
    """Append new lessons (skipping near-duplicates). Returns the ones actually added."""
    existing = read_lessons(app)
    seen = [_words(x) for x in existing]
    added = []
    for raw in lessons:
        lesson = " ".join(str(raw).split())
        if not lesson:
            continue
        w = _words(lesson)
        if any(w and len(w & s) / len(w | s) > 0.6 for s in seen):
            continue
        seen.append(w)
        added.append(lesson)
    if added:
        keep = (existing + added)[-MAX_LESSONS_PER_APP:]
        p = _lesson_path(app)
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(f"# Lessons: {app}\n\nLearned by Tomer from its own runs. Newest last. Edit freely.\n\n"
                     + "\n".join(f"- {x}" for x in keep) + "\n")
    return added


def best_playbook(task: str) -> tuple[str, str] | None:
    """The saved playbook whose task is most similar to this one (word overlap), if any is close enough."""
    tw = _words(task)
    best, score = None, 0.0
    for p in (KNOWLEDGE / "playbooks").glob("*.md"):
        text = p.read_text()
        m = re.search(r"^Task: (.+)$", text, re.M)
        pw = _words(m.group(1) if m else p.stem.replace("-", " "))
        s = len(tw & pw) / max(len(tw | pw), 1)
        if s > score:
            best, score = (p.stem, text), s
    return best if score >= 0.3 else None


def save_playbook(task: str, app: str, steps_md: str) -> Path:
    p = KNOWLEDGE / "playbooks" / f"{slug(app)}-{slug(' '.join(sorted(_words(task) - set(app.split()))))[:40]}.md"
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(f"# Playbook: {app}\n\nTask: {' '.join(task.split())}\nLast worked: {date.today()}\n\n"
                 f"{steps_md.strip()}\n")
    return p


def recall(task: str) -> str:
    """Text block for the system prompt: lessons for the apps in the task, plus the closest playbook."""
    parts = []
    for app in apps_in(task):
        lessons = read_lessons(app)
        if lessons:
            parts.append(f"Lessons you learned before in {app} (follow them):\n" + "\n".join(f"- {x}" for x in lessons))
    pb = best_playbook(task)
    if pb:
        parts.append(f"A route that worked before for a similar task ({pb[0]}). Use it as a guide, "
                     f"but trust the screen if it differs:\n{pb[1]}")
    return "\n\n".join(parts)


# ---------- stuck detection ----------

def signature(img: Image.Image) -> Image.Image:
    return img.convert("L").resize((32, 64))


def changed(a: Image.Image | None, b: Image.Image | None, threshold: float = 2.0) -> bool:
    """Did the screen visibly change? Mean absolute luma difference on a 32x64 thumbnail."""
    if a is None or b is None:
        return True
    return ImageStat.Stat(ImageChops.difference(a, b)).mean[0] > threshold


def text_appeared(before: Image.Image | None, after: Image.Image | None, min_pixels: int = 6) -> bool:
    """Finer than changed(): did *anything* small (a couple of typed characters) change on screen?
    Compares 180x390 grayscale thumbnails and counts clearly different pixels."""
    if before is None or after is None:
        return True
    a, b = before.convert("L").resize((180, 390)), after.convert("L").resize((180, 390))
    diff = ImageChops.difference(a, b).point(lambda v: 255 if v > 40 else 0)
    return (diff.histogram()[255]) >= min_pixels


# ---------- helper agent and reflection ----------

HELPER_PROMPT = """You are a senior iPhone UI expert helping another agent that is stuck.
You get the task, the agent's recent actions with their results, and the current screenshot.
Say in 2-4 short lines: what is actually on screen, why the agent is stuck, and the exact next
action(s) to take (element name and 0-1000 x,y coordinates). Known iOS traps: a text box must be
tapped on its own grey field (not the label above it) before typing; the keyboard can hide buttons;
sheets close by swiping down; 'Back' is top-left. Never suggest paying, sending or submitting."""

REFLECT_PROMPT = """You review a finished run of Tomer, an agent that drives a real iPhone.
From the task, the step log and the outcome, return ONLY JSON:
{"app": "<main app name, lowercase>",
 "lessons": ["<short, concrete, reusable rule for this app learned from a mistake or a trick that worked>", ...],
 "playbook": "<numbered markdown steps of the route that worked, with the visible labels tapped, or null if the run failed>"}
Lessons must be specific to the app's UI (e.g. "The message box is the grey 'Send a message...' field at
the bottom of the chat; tap it before typing"). 0-4 lessons. No generic advice. Never record that an app is off-limits/refused/blocked (that is policy,
not UI knowledge) and never record prices, totals or order details (they change; always read the screen).
If the task covers several apps, the playbook must cover EVERY app in order (open A, ..., then open B, ...). No personal data,
order numbers, names or addresses in lessons or playbooks."""


def _text(resp) -> str:
    try:
        return resp.choices[0].message.content or ""
    except (AttributeError, IndexError):
        return ""


def ask_helper(client, task: str, recent: list[dict], image_b64: str, question: str = "") -> str:
    log = "\n".join(f"{s['step']}. {s['tool']} {json.dumps(s['args'])[:160]} -> {str(s['result'])[:160]}"
                    for s in recent[-8:])
    resp = client.chat.completions.create(
        model=HELPER_MODEL,
        messages=[
            {"role": "system", "content": HELPER_PROMPT},
            {"role": "user", "content": [
                {"type": "text", "text": f"Task: {task}\n\nRecent actions:\n{log or '(none)'}\n\n"
                                         f"Agent's question: {question or 'I seem to be stuck. What now?'}"},
                {"type": "image_url", "image_url": {"url": f"data:image/jpeg;base64,{image_b64}"}},
            ]},
        ],
        temperature=0.2,
        reasoning_effort=os.environ.get("TOMER_HELPER_EFFORT", "medium"),
    )
    return _text(resp).strip() or "(helper had no advice)"


def reflect(client, task: str, steps: list[dict], outcome: str, answer: str, image_b64: str = "") -> dict:
    """Ask the model what to remember, then write lessons and (on success) a playbook. Returns what was saved."""
    log = "\n".join(f"{s['step']}. {s['tool']} {json.dumps(s['args'])[:200]} -> {str(s['result'])[:200]}"
                    for s in steps)
    resp = client.chat.completions.create(
        model=HELPER_MODEL,
        messages=[
            {"role": "system", "content": REFLECT_PROMPT},
            {"role": "user", "content": [
                {"type": "text", "text": f"Task: {task}\nOutcome: {outcome}\nFinal report: {answer[:800]}\n\n"
                                         f"Steps:\n{log}\n\nThe last screenshot of the run follows. Name the exact "
                                         "on-screen labels and positions in your lessons."},
                *([{"type": "image_url", "image_url": {"url": f"data:image/jpeg;base64,{image_b64}"}}]
                  if image_b64 else []),
            ]},
        ],
        temperature=0.2,
    )
    raw = _text(resp)
    m = re.search(r"\{.*\}", raw, re.S)
    try:
        data = json.loads(m.group(0)) if m else {}
    except json.JSONDecodeError:
        data = {}
    if not isinstance(data, dict):
        return {}
    app = str(data.get("app") or (apps_in(task) or ["general"])[0]).lower()
    saved: dict = {"app": app, "lessons": add_lessons(app, [x for x in data.get("lessons") or [] if isinstance(x, str)])}
    pb = data.get("playbook")
    if outcome == "success" and isinstance(pb, str) and pb.strip() and pb.strip().lower() != "null":
        saved["playbook"] = str(save_playbook(task, app, pb))
    return saved
