import json
import time

import pytest
from fastapi.testclient import TestClient

import tomer
from tomer.server import build_app


def wait_for(c: TestClient, kind: str, timeout: float = 5.0) -> dict:
    end = time.time() + timeout
    while time.time() < end:
        for e in c.get("/api/state").json()["history"]:
            if e["kind"] == kind:
                return e
        time.sleep(0.02)
    raise AssertionError(f"no {kind} event; history={c.get('/api/state').json()['history']}")


@pytest.fixture
def client(driver, monkeypatch):
    monkeypatch.setattr(tomer, "_driver", lambda spec: driver)
    with TestClient(build_app("dry:test")) as c:
        yield c


SUBMIT = [("submit", {"summary": "Refund £3.50 for missing drink", "element": "Submit", "x": 500, "y": 900})]


@pytest.mark.parametrize("approved", [True, False])
def test_run_with_approval_decision(client, driver, script, approved):
    script([SUBMIT, [("answer", {"content": "Done, £3.50 requested." if approved else "Not sent."})]])
    assert client.post("/api/run", json={"task": "Deliveroo forgot my drink"}).json() == {"ok": True}
    assert client.post("/api/run", json={"task": "again"}).status_code == 409
    gate = wait_for(client, "approval")
    assert gate["summary"] == "Refund £3.50 for missing drink (tap “Submit”)"
    assert driver.log == []
    client.post("/api/decision", json={"approved": approved})
    done = wait_for(client, "done")
    assert done["answer"] == ("Done, £3.50 requested." if approved else "Not sent.")
    assert driver.log == ([("tap", 0.5, 0.9)] if approved else [])
    result = wait_for(client, "approval_result")
    assert result["approved"] is approved
    assert client.get("/api/state").json()["busy"] is False


def test_stop_during_approval_sends_nothing(client, driver, script):
    script([SUBMIT, [("answer", {"content": "unreachable"})]])
    client.post("/api/run", json={"task": "t"})
    wait_for(client, "approval")
    client.post("/api/stop")
    assert wait_for(client, "done")["answer"] == "Stopped by user."
    assert driver.log == []


def test_stale_decision_does_not_preapprove(client, driver, script):
    client.post("/api/decision", json={"approved": True})
    script([SUBMIT, [("answer", {"content": "x"})]])
    client.post("/api/run", json={"task": "t"})
    wait_for(client, "approval")
    time.sleep(0.2)
    assert driver.log == []
    client.post("/api/decision", json={"approved": False})
    wait_for(client, "done")
    assert driver.log == []


def test_screen_endpoint(client):
    assert client.post("/api/screen").json() == {"ok": True}
    assert client.get("/api/state").json()["screen"]["w"] == 390


def test_frame_endpoint_returns_jpeg(client):
    r = client.get("/api/frame")
    assert r.status_code == 200
    assert r.headers["content-type"] == "image/jpeg"
    assert r.content[:2] == b"\xff\xd8"
    assert (r.headers["x-frame-w"], r.headers["x-frame-h"]) == ("390", "844")


def test_manual_input_reaches_driver(client, driver):
    assert client.post("/api/tap", json={"fx": 0.25, "fy": 0.5}).json() == {"ok": True}
    client.post("/api/swipe", json={"fx1": 0.8, "fy1": 0.5, "fx2": 0.2, "fy2": 0.5})
    client.post("/api/scroll", json={"direction": "down"})
    client.post("/api/type", json={"text": "hello", "enter": True})
    client.post("/api/key", json={"key": "enter"})
    client.post("/api/home")
    client.post("/api/back")
    assert driver.log == [
        ("tap", 0.25, 0.5), ("swipe", 0.8, 0.5, 0.2, 0.5), ("scroll", "down"),
        ("type", "hello"), ("enter",), ("enter",), ("home",), ("back",),
    ]


def test_manual_input_validates(client, driver):
    assert client.post("/api/tap", json={"fx": 1.5, "fy": 0.5}).status_code == 422
    assert client.post("/api/scroll", json={"direction": "sideways"}).status_code == 422
    assert driver.log == []


def test_manual_input_refused_while_agent_runs(client, driver, script):
    script([SUBMIT, [("answer", {"content": "x"})]])
    client.post("/api/run", json={"task": "t"})
    wait_for(client, "approval")
    assert client.post("/api/tap", json={"fx": 0.5, "fy": 0.5}).status_code == 409
    assert client.post("/api/home").status_code == 409
    assert driver.log == []
    client.post("/api/stop")
    wait_for(client, "done")
    end = time.time() + 5
    while client.get("/api/state").json()["busy"] and time.time() < end:
        time.sleep(0.02)
    assert client.post("/api/tap", json={"fx": 0.5, "fy": 0.5}).status_code == 200
    assert driver.log == [("tap", 0.5, 0.5)]


def test_knowledge_endpoint_lists_lessons_and_playbooks(client):
    import tomer.memory as memory

    assert client.get("/api/knowledge").json() == {"lessons": {}, "playbooks": []}
    memory.add_lessons("eat me", ["Scroll down to find 'Get help'.", "Tick each missing item."])
    memory.save_playbook("Open Eat Me and report a missing drink", "eat me", "1. Open Eat Me\n2. Tap Orders")
    data = client.get("/api/knowledge").json()
    assert data["lessons"] == {"eat me": ["Scroll down to find 'Get help'.", "Tick each missing item."]}
    [pb] = data["playbooks"]
    assert pb["app"] == "eat me"
    assert pb["task"] == "Open Eat Me and report a missing drink"
    assert pb["steps"] == ["1. Open Eat Me", "2. Tap Orders"]



def test_chat_keeps_history_and_passes_earlier_turns(monkeypatch, tmp_path):
    import time as _t

    from fastapi.testclient import TestClient
    from PIL import Image

    import tomer.agent as agent
    from conftest import FakeClient
    from tomer.server import build_app

    img = tmp_path / "s.png"
    Image.new("RGB", (390, 844), "white").save(img)
    client = FakeClient([[("answer", {"content": "first answer"})], [("answer", {"content": "second"})]])
    monkeypatch.setattr(agent, "_client", lambda: client)
    with TestClient(build_app(f"dry:{img}")) as c:
        for task in ("first task", "now a follow-up"):
            c.post("/api/run", json={"task": task})
            for _ in range(100):
                if not c.get("/api/state").json()["busy"]:
                    break
                _t.sleep(0.02)
        hist = c.get("/api/state").json()["history"]
        assert [e["task"] for e in hist if e["kind"] == "start"] == ["first task", "now a follow-up"]
        second = json.dumps(client.requests[1])
        assert "first task" in second and "first answer" in second  # full earlier transcript carried over
        assert "answer delivered to the user" in second  # the earlier answer call is closed properly
        assert c.post("/api/clear").json() == {"ok": True}
        assert c.get("/api/state").json()["history"] == []


class FakeResp:
    def __init__(self, status=200, content=b"", payload=None):
        self.status_code, self.content, self._payload = status, content, payload

    def json(self):
        return self._payload


@pytest.fixture
def eleven(monkeypatch):
    """Mock ElevenLabs: no network, a fake key, and a fresh TTS cache."""
    import tomer.server as server
    calls = []
    monkeypatch.setenv("ELEVENLABS_API_KEY", "test-key")
    monkeypatch.delenv("ELEVENLABS_VOICE_ID", raising=False)
    monkeypatch.setattr(server, "_tts_cache", {})
    monkeypatch.setattr(server, "ENV", server.Path("/nonexistent/.env"))  # ignore the real repo .env

    def post(url, **kw):
        calls.append((url, kw))
        if "text-to-speech" in url:
            return FakeResp(content=b"ID3fake-mp3")
        return FakeResp(payload={"text": "  Open Lingbuy and check my order  "})

    monkeypatch.setattr(server.httpx, "post", post)
    return calls


def test_tts_calls_elevenlabs_and_caches(client, eleven):
    r = client.post("/api/tts", json={"text": "Tomer needs your OK."})
    assert r.status_code == 200
    assert r.headers["content-type"] == "audio/mpeg"
    assert r.content == b"ID3fake-mp3"
    url, kw = eleven[0]
    assert url.endswith("/text-to-speech/JBFqnCBsd6RMkjVDRZzb")
    assert kw["params"]["output_format"] == "mp3_44100_128"
    assert kw["json"]["text"] == "Tomer needs your OK."
    assert kw["json"]["model_id"] == "eleven_turbo_v2_5"
    assert kw["json"]["voice_settings"]["speed"] == 0.95
    assert kw["headers"]["xi-api-key"] == "test-key"
    assert client.post("/api/tts", json={"text": "Tomer needs your OK."}).content == b"ID3fake-mp3"
    assert len(eleven) == 1  # second identical phrase served from the cache
    assert b"test-key" not in r.content


def test_tts_voice_override_and_failure(client, eleven, monkeypatch):
    import tomer.server as server
    monkeypatch.setenv("ELEVENLABS_VOICE_ID", "abc123")
    client.post("/api/tts", json={"text": "hi"})
    assert eleven[-1][0].endswith("/text-to-speech/abc123")
    monkeypatch.setattr(server.httpx, "post", lambda url, **kw: FakeResp(status=401))
    r = client.post("/api/tts", json={"text": "different"})
    assert r.status_code == 502 and "test-key" not in r.text
    assert client.post("/api/tts", json={"text": ""}).status_code == 422


def test_stt_transcribes_upload(client, eleven):
    r = client.post("/api/stt", files={"audio": ("speech.webm", b"\x1aE\xdf\xa3" * 400, "audio/webm")})
    assert r.status_code == 200
    assert r.json() == {"text": "Open Lingbuy and check my order"}
    url, kw = eleven[0]
    assert url.endswith("/speech-to-text")
    assert kw["data"]["model_id"] == "scribe_v1" and kw["data"]["language_code"] == "en"
    name, data, ctype = kw["files"]["file"]
    assert (name, ctype, len(data)) == ("speech.webm", "audio/webm", 1600)


def test_stt_rejects_empty_and_reports_failure(client, eleven, monkeypatch):
    import tomer.server as server
    assert client.post("/api/stt", files={"audio": ("s.webm", b"", "audio/webm")}).status_code == 422
    monkeypatch.setattr(server.httpx, "post", lambda url, **kw: FakeResp(status=500))
    assert client.post("/api/stt", files={"audio": ("s.webm", b"abc", "audio/webm")}).status_code == 502
