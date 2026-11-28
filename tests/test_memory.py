import json
import types

from PIL import Image

import tomer.memory as memory
from tomer.agent import Run


def text_reply(content: str):
    msg = types.SimpleNamespace(content=content, tool_calls=[])
    return types.SimpleNamespace(choices=[types.SimpleNamespace(message=msg)])


def test_lessons_dedupe_and_recall():
    added = memory.add_lessons("ebay", [
        "The message box is the grey 'Send a message...' field at the bottom; tap it before typing.",
        "the message box is the grey 'Send a message' field at the bottom, tap it before typing",
        "Purchases live under My eBay > Purchases.",
    ])
    assert len(added) == 2
    assert memory.read_lessons("ebay")[1] == "Purchases live under My eBay > Purchases."
    block = memory.recall("Open the eBay app and message the seller")
    assert "Send a message" in block and "ebay" in block


def test_apps_in_prefers_longest_name():
    assert memory.apps_in("order on Uber Eats") == ["uber eats"]
    assert memory.apps_in("price of an Uber to Kings Cross") == ["uber"]


def test_playbook_saved_and_matched():
    memory.save_playbook("Open Uber and find the price of an UberX to King's Cross", "uber",
                         "1. Tap 'Where to?'\n2. Pick the destination\n3. Read the price list")
    pb = memory.best_playbook("find the price of an UberX to Heathrow on Uber")
    assert pb and "Where to?" in pb[1]
    assert memory.best_playbook("cancel my gym membership") is None


def test_changed_detects_difference():
    a = memory.signature(Image.new("RGB", (390, 844), "white"))
    b = memory.signature(Image.new("RGB", (390, 844), "black"))
    assert not memory.changed(a, a)
    assert memory.changed(a, b)


def test_reflect_writes_lessons_and_playbook():
    reply = {"app": "ebay", "lessons": ["Tap the grey 'Send a message...' field before typing."],
             "playbook": "1. My eBay\n2. Purchases\n3. Contact seller"}
    client = types.SimpleNamespace(chat=types.SimpleNamespace(completions=types.SimpleNamespace(
        create=lambda **kw: text_reply("sure:\n" + json.dumps(reply)))))
    saved = memory.reflect(client, "message the eBay seller", [{"step": 1, "tool": "click", "args": {}, "result": "ok"}],
                           "success", "done")
    assert saved["lessons"] and saved["playbook"]
    assert "Contact seller" in open(saved["playbook"]).read()
    # failed runs keep lessons but never save a playbook
    saved = memory.reflect(client, "message the eBay seller again", [], "failed", "")
    assert "playbook" not in saved


def test_stuck_screen_calls_helper_and_learns(driver, script, monkeypatch):
    monkeypatch.setenv("TOMER_LEARN", "1")
    click = ("click", {"element": "Send a message", "x": 500, "y": 900, "irreversible": False})
    client = script([[click], [click], [click], [("answer", {"content": "typed"})]])
    helper_qs = []
    monkeypatch.setattr(memory, "ask_helper", lambda c, task, steps, b64, q="": helper_qs.append(q) or "tap lower")
    reflected = []
    monkeypatch.setattr(memory, "reflect", lambda c, task, steps, outcome, ans, img="": reflected.append(outcome) or
                        {"app": "ebay", "lessons": ["x"]})
    events = []
    run = Run("message the eBay seller", driver, lambda k, d: events.append((k, d)), lambda s: False)
    assert run.run() == "typed"
    # the dry screen never changes, so after two missed taps the helper is consulted
    assert helper_qs
    seen = json.dumps(client.requests[-1])
    assert "did NOT visibly change" in seen and "tap lower" in seen
    assert reflected == ["success"]
    assert ("learned", {"app": "ebay", "lessons": ["x"]}) in events


def test_ask_helper_tool(driver, script, monkeypatch):
    script([[("ask_helper", {"question": "where is the box?"})], [("answer", {"content": "ok"})]])
    monkeypatch.setattr(memory, "ask_helper", lambda c, task, steps, b64, q="": f"advice for {q}")
    run = Run("t", driver, lambda k, d: None, lambda s: False)
    assert run.run() == "ok"
    assert run.steps[0]["result"] == "HELPER: advice for where is the box?\n(Reminder: never tap send/pay/submit/confirm directly; use the submit tool.)"


def test_comparison_cannot_answer_before_opening_every_app(driver, script):
    client = script([[("open_app", {"name": "Greene Kink"})], [("answer", {"content": "GK only"})],
                     [("open_app", {"name": "WetHerSpoons"})], [("answer", {"content": "both"})]])
    run = Run("Compare Spoons and Greene King deals", driver, lambda k, d: None, lambda s: False)
    assert run.run() == "both"
    assert any("NOT DONE" in str(m.get("content")) for m in client.requests[-1] if m["role"] == "tool")


def test_typing_that_shows_nothing_refocuses_and_retypes(driver, script):
    # dry screen never changes, so the first write "shows nothing": Tomer re-taps the last field and retypes
    script([[("click", {"element": "Table number field", "x": 500, "y": 360, "irreversible": False})],
            [("write", {"content": "12"})], [("answer", {"content": "ok"})]])
    run = Run("t", driver, lambda k, d: None, lambda s: False)
    assert run.run() == "ok"
    assert [e for e in driver.log if e[0] in ("tap", "type")] == [
        ("tap", 0.5, 0.36), ("type", "12"), ("tap", 0.5, 0.36), ("type", "12")]
    assert "NOTHING appeared" in run.steps[1]["result"]


def test_text_appeared_detects_small_changes():
    from PIL import ImageDraw
    a = Image.new("RGB", (591, 1280), "white")
    b = a.copy()
    from PIL import ImageFont
    ImageDraw.Draw(b).text((40, 440), "12", fill="black", font=ImageFont.load_default(size=30))
    assert memory.text_appeared(a, b) and not memory.text_appeared(a, a)



def test_run_alerts_fire_and_resolve(monkeypatch):
    import tomer.incidents as incidents
    sent = []
    monkeypatch.setattr(incidents, "alert", lambda title, desc="", key=None, status="firing", **m: sent.append((title, key, status)))
    a = incidents.RunAlerts("refund my drink")
    a("approval", {"summary": "Request a £2.29 refund"})
    a("approval_result", {"approved": True})
    a("helper", {"question": "stuck"})
    a("done", {"answer": "Step budget exhausted."})
    titles = [(t, s) for t, _, s in sent]
    assert ("Tomer needs your OK", "firing") in titles and ("Tomer run failed", "firing") in titles
    assert sum(1 for _, _, s in sent if s == "resolved") == 2  # approval + stuck resolved
