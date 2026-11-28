"""incident.io hook: Tomer raises an alert when it needs a human or breaks.

Configured by env (repo .env, gitignored):
  INCIDENT_ALERT_URL + INCIDENT_ALERT_TOKEN   HTTP alert source (preferred), or
  INCIDENT_API_KEY                            API key -> creates an incident directly
Unset = disabled. Sending is fire-and-forget on a background thread so it never slows the agent down.
"""

import hashlib
import os
import threading
import uuid
from pathlib import Path

import httpx
from dotenv import dotenv_values

_ENV = Path(__file__).resolve().parents[2] / ".env"


def _cfg(key: str) -> str | None:
    return os.environ.get(key) or dotenv_values(_ENV).get(key)


def enabled() -> bool:
    return bool((_cfg("INCIDENT_ALERT_URL") and _cfg("INCIDENT_ALERT_TOKEN")) or _cfg("INCIDENT_API_KEY"))


def _post(title: str, description: str, dedup: str, status: str, metadata: dict) -> None:
    try:
        url, token = _cfg("INCIDENT_ALERT_URL"), _cfg("INCIDENT_ALERT_TOKEN")
        if url and token:
            httpx.post(url, headers={"Authorization": f"Bearer {token}"}, timeout=10, json={
                "title": title[:240], "description": description[:4000], "deduplication_key": dedup,
                "status": status, "metadata": metadata, "source_url": "http://127.0.0.1:8787/",
            })
            return
        key = _cfg("INCIDENT_API_KEY")
        if key and status == "firing":
            httpx.post("https://api.incident.io/v2/incidents", headers={"Authorization": f"Bearer {key}"},
                       timeout=10, json={"idempotency_key": dedup, "name": title[:240],
                                         "summary": description[:4000], "visibility": "public"})
    except Exception:
        pass  # alerts must never break a run


def alert(title: str, description: str = "", key: str | None = None, status: str = "firing", **metadata) -> None:
    """Fire (or resolve, with status='resolved' and the same key) an alert in the background."""
    if not enabled():
        return
    dedup = key or hashlib.sha1(title.encode()).hexdigest()[:16]
    threading.Thread(target=_post, args=(title, description, dedup, status, metadata), daemon=True).start()


class RunAlerts:
    """Turns agent events into incident.io alerts for one run. Plug into Run.emit."""

    def __init__(self, task: str):
        self.task = task
        self.run_id = uuid.uuid4().hex[:8]
        self.open: set[str] = set()

    def _fire(self, kind: str, title: str, desc: str, **meta) -> None:
        key = f"tomer-{self.run_id}-{kind}"
        self.open.add(key)
        alert(title, desc, key=key, task=self.task, run=self.run_id, **meta)

    def _resolve(self, kind: str) -> None:
        key = f"tomer-{self.run_id}-{kind}"
        if key in self.open:
            self.open.discard(key)
            alert("resolved", key=key, status="resolved", task=self.task, run=self.run_id)

    def __call__(self, kind: str, data: dict) -> None:
        if kind == "approval":
            self._fire("approval", "Tomer needs your OK", f"{data.get('summary', '')}\n\nTask: {self.task}",
                       event="approval")
        elif kind == "approval_result":
            self._resolve("approval")
        elif kind == "helper":
            self._fire("stuck", "Tomer is stuck and asked for help",
                       f"{data.get('question', '')}\n\nTask: {self.task}", event="stuck")
        elif kind == "error" and "screenshot failed" in str(data.get("error", "")):
            self._fire("phone", "Tomer lost sight of the phone", str(data.get("error", "")), event="phone")
        elif kind == "done":
            answer = str(data.get("answer", ""))
            failed = answer.startswith(("Failed", "Lost sight", "Step budget"))
            if failed:
                self._fire("failed", "Tomer run failed", f"{answer}\n\nTask: {self.task}", event="failed")
            for k in list(self.open):
                if not k.endswith("-failed"):
                    self._resolve(k.rsplit("-", 1)[1])
