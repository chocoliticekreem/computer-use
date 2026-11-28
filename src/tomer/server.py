"""Tomer web server: one run at a time, live events over SSE, approval gate over HTTP."""

import asyncio
import json
import threading
import time
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI, HTTPException
from fastapi.responses import FileResponse
from pydantic import BaseModel
from sse_starlette.sse import EventSourceResponse

from tomer.agent import Run

WEB = Path(__file__).parent / "web"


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


class TaskIn(BaseModel):
    task: str
    max_steps: int = 40


class DecisionIn(BaseModel):
    approved: bool


def build_app(driver_spec: str) -> FastAPI:
    from tomer import _driver

    hub = Hub()
    driver = _driver(driver_spec)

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
        return {"busy": hub.busy, "driver": driver.name, "history": hub.history[-200:], "screen": hub.last_screen}

    @app.post("/api/screen")
    def screen() -> dict:
        try:
            s = driver.screenshot()
        except RuntimeError as e:
            raise HTTPException(503, str(e)) from e
        hub.emit("screen", {"jpeg_b64": s.jpeg_b64(), "w": s.width, "h": s.height})
        return {"ok": True}

    @app.post("/api/run")
    def start(body: TaskIn) -> dict:
        if hub.busy:
            raise HTTPException(409, "Tomer is already working on a task")
        hub.history.clear()
        hub.run = Run(body.task, driver, hub.emit, hub.wait_approval, max_steps=body.max_steps)

        def work() -> None:
            try:
                hub.run.run()
            except Exception as e:
                hub.emit("error", {"error": str(e)})
                hub.emit("done", {"answer": f"Failed: {e}", "steps": 0})

        hub.thread = threading.Thread(target=work, daemon=True)
        hub.thread.start()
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
