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
