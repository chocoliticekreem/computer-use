"""Tomer web server: one run at a time, live events over SSE, approval gate over HTTP."""

import asyncio
import io
import json
import threading
import time
from contextlib import asynccontextmanager, contextmanager
from pathlib import Path
from typing import Literal

import httpx
from dotenv import dotenv_values
from fastapi import FastAPI, File, HTTPException, UploadFile
from fastapi.responses import FileResponse, Response
from pydantic import BaseModel, Field
from sse_starlette.sse import EventSourceResponse

from tomer.agent import Run

WEB = Path(__file__).parent / "web"
ENV = Path(__file__).resolve().parents[2] / ".env"
ELEVEN = "https://api.elevenlabs.io/v1"
DEFAULT_VOICE = "JBFqnCBsd6RMkjVDRZzb"  # George: warm British narrator (ELEVENLABS_VOICE_ID overrides)
TTS_MODEL = "eleven_turbo_v2_5"  # ~0.3s and honours style; ELEVENLABS_TTS_MODEL overrides
# Lively, casual delivery at natural speed (low stability = more expressive intonation).
VOICE_SETTINGS = {"stability": 0.25, "similarity_boost": 0.85, "style": 0.7, "use_speaker_boost": True, "speed": 0.95}


def _cfg(key: str) -> str | None:
    """Server-side config from the environment or the repo .env (never sent to the browser)."""
    import os
    return os.environ.get(key) or dotenv_values(ENV).get(key)


def _eleven_key() -> str:
    key = _cfg("ELEVENLABS_API_KEY")
    if not key:
        raise HTTPException(503, "ElevenLabs is not configured")
    return key


_tts_cache: dict[tuple[str, str], bytes] = {}
_TTS_CACHE_MAX = 300


class Hub:
    def __init__(self):
        self.history: list[dict] = []
        self.subscribers: list[asyncio.Queue] = []
        self.loop: asyncio.AbstractEventLoop | None = None
        self.run: Run | None = None
        self.thread: threading.Thread | None = None
        self.decision = threading.Event()
        self.approved = False
        self.last_screen: dict | None = None
        self.turns: list[dict] = []  # the chat so far: [{"task", "answer"}]
        self.full_turns: list[list[dict]] = []  # same turns, full message transcripts

    def emit(self, kind: str, data: dict) -> None:
        event = {"kind": kind, "ts": time.time(), **data}
        if kind == "screen":
            self.last_screen = event
        else:
            if kind == "approval":
                self.decision.clear()
            self.history.append(event)
        if self.loop:
            for q in list(self.subscribers):
                self.loop.call_soon_threadsafe(q.put_nowait, event)

    def wait_approval(self, summary: str) -> bool:
        self.decision.wait(timeout=600)
        return self.decision.is_set() and self.approved

    @property
    def busy(self) -> bool:
        return bool(self.thread and self.thread.is_alive())


class LockedDriver:
    """Serialises every driver call (agent, live feed, manual input) through one lock."""

    def __init__(self, driver):
        self._driver = driver
        self.lock = threading.RLock()

    def __getattr__(self, name):
        attr = getattr(self._driver, name)
        if not callable(attr):
            return attr

        def call(*args, **kwargs):
            with self.lock:
                return attr(*args, **kwargs)

        return call


@contextmanager
def keep_desktop(enabled: bool):
    """Mirror input moves the real cursor and focuses iPhone Mirroring; put both back afterwards."""
    if not enabled:
        yield
        return
    try:
        import Quartz
        from AppKit import NSApplicationActivateIgnoringOtherApps, NSWorkspace

        front = NSWorkspace.sharedWorkspace().frontmostApplication()
        cursor = Quartz.CGEventGetLocation(Quartz.CGEventCreate(None))
    except Exception:
        yield
        return
    try:
        yield
    finally:
        time.sleep(0.15)  # let trailing events land in Mirroring before focus moves back
        try:
            Quartz.CGWarpMouseCursorPosition(cursor)
            if front is not None:
                front.activateWithOptions_(NSApplicationActivateIgnoringOtherApps)
        except Exception:
            pass


def frame_jpeg(screen, max_edge: int = 900, quality: int = 62) -> bytes:
    img = screen.image.convert("RGB")
    scale = max_edge / max(img.size)
    if scale < 1:
        img = img.resize((round(img.width * scale), round(img.height * scale)))
    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=quality)
    return buf.getvalue()


Frac = Field(ge=0.0, le=1.0)


class TapIn(BaseModel):
    fx: float = Frac
    fy: float = Frac


class SwipeIn(BaseModel):
    fx1: float = Frac
    fy1: float = Frac
    fx2: float = Frac
    fy2: float = Frac


class ScrollIn(BaseModel):
    direction: Literal["up", "down", "left", "right"]


class TypeIn(BaseModel):
    text: str = Field(default="", max_length=2000)
    enter: bool = False


class KeyIn(BaseModel):
    key: Literal["enter", "backspace"]


class TaskIn(BaseModel):
    task: str
    max_steps: int = 60


class DecisionIn(BaseModel):
    approved: bool


class TtsIn(BaseModel):
    text: str = Field(min_length=1, max_length=1200)


def build_app(driver_spec: str) -> FastAPI:
    from tomer import _driver

    hub = Hub()
    raw = _driver(driver_spec)
    driver = LockedDriver(raw)
    restore = getattr(raw, "name", "") == "mirror"

    @asynccontextmanager
    async def lifespan(_: FastAPI):
        hub.loop = asyncio.get_running_loop()
        yield

    app = FastAPI(title="Tomer", lifespan=lifespan)

    @app.get("/")
    def index() -> FileResponse:
        return FileResponse(WEB / "index.html")

    @app.get("/api/state")
    def state() -> dict:
        stream = None
        if driver.name.startswith("phoned"):
            from tomer.drivers.phoned import PHONED_URL
            stream = f"{PHONED_URL}/stream.mjpeg?fps=60&max=960&q=0.6"
        return {"busy": hub.busy, "driver": driver.name, "history": hub.history[-200:], "screen": hub.last_screen,
                "stream_url": stream}

    @app.get("/api/knowledge")
    def knowledge() -> dict:
        """Read-only view of what Tomer has learned: lessons per app and saved playbooks."""
        import re

        from tomer import memory

        root = memory.KNOWLEDGE
        lessons: dict[str, list[str]] = {}
        for p in sorted((root / "lessons").glob("*.md")):
            head = re.search(r"^# Lessons: (.+)$", p.read_text(errors="replace"), re.M)
            name = head.group(1).strip() if head else p.stem.replace("-", " ")
            items = memory.read_lessons(p.stem.replace("-", " "))
            if items:
                lessons[name] = items
        playbooks = []
        for p in sorted((root / "playbooks").glob("*.md")):
            text = p.read_text(errors="replace")
            task = re.search(r"^Task: (.+)$", text, re.M)
            app_m = re.search(r"^# Playbook: (.+)$", text, re.M)
            when = re.search(r"^Last worked: (.+)$", text, re.M)
            steps = [ln.strip() for ln in text.splitlines() if re.match(r"\s*\d+[.)]\s", ln)]
            playbooks.append({
                "name": p.stem, "app": app_m.group(1).strip() if app_m else "",
                "task": task.group(1).strip() if task else p.stem.replace("-", " "),
                "last_worked": when.group(1).strip() if when else "", "steps": steps[:20],
            })
        return {"lessons": lessons, "playbooks": playbooks}

    @app.post("/api/screen")
    def screen() -> dict:
        try:
            s = driver.screenshot()
        except RuntimeError as e:
            raise HTTPException(503, str(e)) from e
        hub.emit("screen", {"jpeg_b64": s.jpeg_b64(), "w": s.width, "h": s.height})
        return {"ok": True}

    @app.get("/api/frame")
    def frame(max_edge: int = 900, quality: int = 62) -> Response:
        """Live feed: one cheap JPEG, never queued behind a long agent action (204 = try again)."""
        if not driver.lock.acquire(timeout=1.0):
            return Response(status_code=204, headers={"Cache-Control": "no-store"})
        try:
            grab = getattr(raw, "frame", None) or raw.screenshot
            shot = grab()
        except Exception as e:
            raise HTTPException(503, str(e))
        finally:
            driver.lock.release()
        body = frame_jpeg(shot, max(240, min(max_edge, 1600)), max(30, min(quality, 90)))
        return Response(body, media_type="image/jpeg", headers={
            "Cache-Control": "no-store", "X-Frame-W": str(shot.width), "X-Frame-H": str(shot.height),
        })

    def clamp(fx: float, fy: float) -> tuple[float, float]:
        left, top, right, bottom = getattr(raw, "content_box", (0.0, 0.0, 1.0, 1.0))
        return min(max(fx, left), right - 1e-3), min(max(fy, top), bottom - 1e-3)

    def manual(fn, *args) -> dict:
        if hub.busy:
            raise HTTPException(409, "Tomer is driving the phone: take over first")
        with driver.lock, keep_desktop(restore):
            try:
                fn(*args)
            except RuntimeError as e:
                raise HTTPException(503, str(e))
        return {"ok": True}

    @app.post("/api/tap")
    def tap(body: TapIn) -> dict:
        return manual(raw.tap, *clamp(body.fx, body.fy))

    @app.post("/api/swipe")
    def swipe(body: SwipeIn) -> dict:
        return manual(raw.swipe, *clamp(body.fx1, body.fy1), *clamp(body.fx2, body.fy2))

    @app.post("/api/scroll")
    def scroll(body: ScrollIn) -> dict:
        return manual(raw.scroll, body.direction)

    @app.post("/api/type")
    def type_text(body: TypeIn) -> dict:
        def go() -> None:
            if body.text:
                raw.type_text(body.text)
            if body.enter:
                raw.press_enter()
        return manual(go)

    @app.post("/api/key")
    def key(body: KeyIn) -> dict:
        return manual(raw.press_backspace if body.key == "backspace" else raw.press_enter)

    @app.post("/api/home")
    def home() -> dict:
        return manual(raw.home)

    @app.post("/api/back")
    def back() -> dict:
        return manual(raw.back)

    @app.post("/api/run")
    def start(body: TaskIn) -> dict:
        if hub.busy:
            raise HTTPException(409, "Tomer is already working on a task")
        del hub.history[:-600]  # keep the chat on screen; cap memory
        # One continuous chat: the last few turns go in with their full transcripts, older ones as summaries.
        full = hub.full_turns[-4:]
        summarised = hub.turns[: max(0, len(hub.turns) - len(full))]
        prior = [m for t in full for m in t]
        hub.run = Run(body.task, driver, hub.emit, hub.wait_approval, max_steps=body.max_steps,
                      context=list(summarised), prior=prior)

        def work() -> None:
            try:
                answer = hub.run.run()
                if answer and answer != "Stopped by user.":
                    hub.turns.append({"task": hub.run.task, "answer": answer[:1500]})
                    # this turn's own messages (after the system prompt and the earlier context)
                    start = 1 + 2 * len(summarised) + len(prior)
                    hub.full_turns.append(hub.run.messages[start:])
            except Exception as e:
                hub.emit("error", {"error": str(e)})
                hub.emit("done", {"answer": f"Failed: {e}", "steps": 0})

        hub.thread = threading.Thread(target=work, daemon=True)
        hub.thread.start()
        return {"ok": True}

    @app.post("/api/clear")
    def clear() -> dict:
        if hub.busy:
            raise HTTPException(409, "Tomer is working")
        hub.history.clear()
        hub.turns.clear()
        hub.full_turns.clear()
        return {"ok": True}

    @app.post("/api/decision")
    def decide(body: DecisionIn) -> dict:
        hub.approved = body.approved
        hub.decision.set()
        return {"ok": True}

    @app.post("/api/stop")
    def stop() -> dict:
        if hub.run:
            hub.run.stop_requested = True
        hub.approved = False
        hub.decision.set()
        return {"ok": True}

    @app.post("/api/tts")
    def tts(body: TtsIn) -> Response:
        """ElevenLabs text-to-speech (Turbo v2.5, British voice); identical phrases are served from memory."""
        text = body.text.strip()
        if not text:
            raise HTTPException(422, "empty text")
        voice = _cfg("ELEVENLABS_VOICE_ID") or DEFAULT_VOICE
        model = _cfg("ELEVENLABS_TTS_MODEL") or TTS_MODEL
        hit = _tts_cache.get((voice, text))
        if hit is None:
            try:
                r = httpx.post(f"{ELEVEN}/text-to-speech/{voice}", params={"output_format": "mp3_44100_128"},
                               headers={"xi-api-key": _eleven_key(), "Accept": "audio/mpeg"}, timeout=20,
                               json={"text": text, "model_id": model, "voice_settings": VOICE_SETTINGS})
            except httpx.HTTPError as e:
                raise HTTPException(502, f"ElevenLabs TTS unreachable: {type(e).__name__}") from e
            if r.status_code != 200:
                raise HTTPException(502, f"ElevenLabs TTS failed ({r.status_code})")
            hit = r.content
            if len(_tts_cache) >= _TTS_CACHE_MAX:
                _tts_cache.pop(next(iter(_tts_cache)))
            _tts_cache[(voice, text)] = hit
        return Response(hit, media_type="audio/mpeg", headers={"Cache-Control": "no-store"})

    @app.post("/api/stt")
    def stt(audio: UploadFile = File(...)) -> dict:
        """ElevenLabs Scribe speech-to-text for the mic button."""
        data = audio.file.read()
        if not data:
            raise HTTPException(422, "empty audio")
        if len(data) > 25 * 1024 * 1024:
            raise HTTPException(413, "recording too long")
        try:
            r = httpx.post(f"{ELEVEN}/speech-to-text", headers={"xi-api-key": _eleven_key()}, timeout=60,
                           data={"model_id": "scribe_v1", "language_code": "en", "tag_audio_events": "false"},
                           files={"file": (audio.filename or "speech.webm", data,
                                           audio.content_type or "audio/webm")})
        except httpx.HTTPError as e:
            raise HTTPException(502, f"ElevenLabs STT unreachable: {type(e).__name__}") from e
        if r.status_code != 200:
            raise HTTPException(502, f"ElevenLabs STT failed ({r.status_code})")
        return {"text": str(r.json().get("text") or "").strip()}

    @app.get("/api/voice-session")
    def voice_session() -> dict:
        """Signed URL for the ElevenLabs voice agent, so the API key stays on the server."""
        agent_id = _cfg("ELEVENLABS_AGENT_ID")
        if not agent_id:
            raise HTTPException(503, "ElevenLabs voice agent is not configured")
        try:
            r = httpx.get(f"{ELEVEN}/convai/conversation/get-signed-url", params={"agent_id": agent_id},
                          headers={"xi-api-key": _eleven_key()}, timeout=15)
        except httpx.HTTPError as e:
            raise HTTPException(502, f"ElevenLabs unreachable: {type(e).__name__}") from e
        if r.status_code != 200:
            raise HTTPException(502, f"ElevenLabs signed URL failed ({r.status_code})")
        return {"signed_url": r.json()["signed_url"]}

    @app.get("/api/events")
    async def events() -> EventSourceResponse:
        q: asyncio.Queue = asyncio.Queue()
        hub.subscribers.append(q)

        async def gen():
            try:
                while True:
                    event = await q.get()
                    yield {"data": json.dumps(event)}
            finally:
                hub.subscribers.remove(q)

        return EventSourceResponse(gen())

    return app
