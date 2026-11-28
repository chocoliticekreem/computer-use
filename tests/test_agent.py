import pytest

import tomer.agent as agent
from tomer.agent import RISKY, Run, _trim_images


def make_run(driver, approvals=(), max_steps=10):
    answers = list(approvals)
    asked: list[str] = []
    events: list[tuple[str, dict]] = []

    def approve(summary: str) -> bool:
        asked.append(summary)
        return answers.pop(0) if answers else False

    run = Run("task", driver, lambda k, d: events.append((k, d)), approve, max_steps=max_steps)
    return run, asked, events


def taps(driver):
    return [e for e in driver.log if e[0] == "tap"]


def tool_results(client):
    """Tool messages as seen by the model on its final request."""
    return [m for m in client.requests[-1] if m["role"] == "tool"]


def click(element, x=500, y=500, irreversible=False):
    return ("click", {"element": element, "x": x, "y": y, "irreversible": irreversible})


def test_click_maps_0_1000_to_fractions(driver, script):
    script([[click("Orders", 250, 750)], [click("Edge", 1200, -5)], [("answer", {"content": "ok"})]])
    run, asked, _ = make_run(driver)
    assert run.run() == "ok"
    assert taps(driver) == [("tap", 0.25, 0.75), ("tap", 1.0, 0.0)]
    assert asked == []


@pytest.mark.parametrize(
    "label",
    ["Request a refund", "Place your order", "Start return", "Refund", "Get refund", "Open dispute",
     "File claim", "File a dispute", "Continue to payment", "Purchase", "Subscribe", "Start free trial",
     "Top up", "Transfer", "Tip £2", "Send", "Send message", "Submit", "Submit request", "Pay £500",
     "Pay with Apple Pay", "Place order · £12.50", "Confirm", "Confirm and pay", "Book now", "Buy now",
     "Delete account", "Cancel subscription", "  Submit", "“Pay now”"],
)
def test_risky_labels(label):
    assert RISKY.search(label)


@pytest.mark.parametrize(
    "label",
    ["Orders", "Your Orders", "Help", "Next", "Search", "Back", "Done", "Payments", "Payment methods",
     "Order #4821", "View order", "Order details", "Get help with my order", "Report an issue",
     "Add to order", "Go to checkout", "Accept all cookies", "Cancel", "Big Mac Meal £7.49",
     "Coca-Cola 330ml £1.99", "Tips", "Booking history", "Returns policy", "Sender",
     "Help with a refund", "Track my refund", "How do I request a refund?", "Why was my payment sent twice"],
)
def test_navigation_labels_not_risky(label):
    assert not RISKY.search(label)


def test_risky_label_denied_without_approval(driver, script):
    client = script([[click("Request a refund")], [("answer", {"content": "stopped"})]])
    run, asked, events = make_run(driver, approvals=[False])
    assert run.run() == "stopped"
    assert taps(driver) == []
    assert asked == ["Tap “Request a refund”"]
    assert tool_results(client)[0]["content"].startswith("DENIED")
    assert ("approval_result", {"approved": False, "summary": "Tap “Request a refund”"}) in events


def test_irreversible_flag_gates_innocent_label(driver, script):
    script([[click("Continue", irreversible=True)], [("answer", {"content": "x"})]])
    run, asked, _ = make_run(driver, approvals=[False])
    run.run()
    assert taps(driver) == []
    assert asked == ["Tap “Continue”"]


def test_inline_approval_taps_once(driver, script):
    script([[click("Submit")], [click("Submit")], [("answer", {"content": "x"})]])
    run, asked, _ = make_run(driver, approvals=[True, False])
    run.run()
    assert len(taps(driver)) == 1
    assert len(asked) == 2


def test_request_approval_is_not_a_tool_and_never_unlocks_later_actions(driver, script):
    client = script([
        [("request_approval", {"summary": "Open the refund form"})],
        [("submit", {"summary": "Pay £49.99 for Express", "element": "Pay £49.99", "x": 500, "y": 900})],
        [click("Pay £49.99", irreversible=True)],
        [("answer", {"content": "x"})],
    ])
    run, asked, _ = make_run(driver, approvals=[False, False])
    run.run()
    assert "request_approval" not in {t["function"]["name"] for t in agent.TOOLS}
    assert taps(driver) == []
    assert asked == ["Pay £49.99 for Express (tap “Pay £49.99”)", "Tap “Pay £49.99”"]
    assert tool_results(client)[0]["content"] == "unknown tool request_approval"


def test_each_risky_action_asks_with_its_own_summary(driver, script):
    script([
        [("submit", {"summary": "Report missing drink", "element": "Submit", "x": 500, "y": 900})],
        [("open_app", {"name": "Uber Eats"})],
        [click("Pay £49.99", irreversible=True)],
        [("answer", {"content": "x"})],
    ])
    run, asked, _ = make_run(driver, approvals=[True, False])
    run.run()
    assert taps(driver) == [("tap", 0.5, 0.9)]
    assert asked == ["Report missing drink (tap “Submit”)", "Tap “Pay £49.99”"]


def test_submit_shows_the_button_label_not_just_the_summary(driver, script):
    script([[("submit", {"summary": "Send note to support", "element": "Pay £80", "x": 500, "y": 900})],
            [("answer", {"content": "x"})]])
    run, asked, _ = make_run(driver, approvals=[False])
    run.run()
    assert asked == ["Send note to support (tap “Pay £80”)"]
    assert taps(driver) == []


def test_submit_taps_only_on_approval(driver, script):
    turn = [("submit", {"summary": "Pay £3.50", "element": "Pay", "x": 500, "y": 900})]
    script([turn, turn, [("answer", {"content": "x"})]])
    run, asked, _ = make_run(driver, approvals=[True, False])
    run.run()
    assert taps(driver) == [("tap", 0.5, 0.9)]
    assert asked == ["Pay £3.50 (tap “Pay”)", "Pay £3.50 (tap “Pay”)"]


def test_submit_with_return_key(driver, script):
    script([[("submit", {"summary": "Send message", "key": "return"})], [("answer", {"content": "x"})]])
    run, asked, _ = make_run(driver, approvals=[True])
    run.run()
    assert driver.log == [("enter",)]
    assert asked == ["Send message (press Return)"]


@pytest.mark.parametrize("call", [("submit", {"summary": "Pay"}), ("submit", {"summary": "Pay", "x": "abc", "y": 1}),
                                  ("click", {"element": "Pay now", "x": 500, "irreversible": True})])
def test_bad_target_errors_before_asking(driver, script, call):
    client = script([[call], [("answer", {"content": "x"})]])
    run, asked, _ = make_run(driver, approvals=[True])
    run.run()
    assert asked == [] and driver.log == []
    assert tool_results(client)[0]["content"].startswith("ERROR")


def test_write_never_presses_enter(driver, script):
    client = script([[("write", {"content": "I want a refund", "press_enter": True})], [("answer", {"content": "x"})]])
    run, _, _ = make_run(driver)
    run.run()
    assert driver.log == [("type", "I want a refund")]
    assert "NOT pressed" in tool_results(client)[0]["content"]


@pytest.mark.parametrize("content", ["Hi, my Coke was missing\n", "line one\nline two", "refund me\r", "\r\n"])
def test_write_refuses_newlines(driver, script, content):
    client = script([[("write", {"content": content})], [("answer", {"content": "x"})]])
    run, asked, _ = make_run(driver)
    run.run()
    assert driver.log == [] and asked == []
    assert tool_results(client)[0]["content"].startswith("ERROR: no newlines")


def test_denial_then_answer(driver, script):
    script([[("submit", {"summary": "Refund", "key": "return"})], [("answer", {"content": "User declined."})]])
    run, _, events = make_run(driver, approvals=[False])
    assert run.run() == "User declined."
    assert driver.log == []
    assert events[-1] == ("done", {"answer": "User declined.", "steps": 2})


def test_answer_ends_run(driver, script):
    client = script([[("answer", {"content": "Price is £4"}), click("Next")], [click("Next")]])
    run, _, events = make_run(driver)
    assert run.run() == "Price is £4"
    assert len(client.requests) == 1
    assert driver.log == []
    assert events[-1] == ("done", {"answer": "Price is £4", "steps": 1})


def test_malformed_args_do_not_crash(driver, script):
    client = script([[("click", '{"element":"Next","x":5')], [("click", "[1, 2]")], [("answer", {"content": "ok"})]])
    run, _, events = make_run(driver)
    assert run.run() == "ok"
    results = tool_results(client)
    assert [m["tool_call_id"] for m in results] == ["call_1", "call_2"]
    assert all(m["content"] == "ERROR: invalid JSON arguments, resend the call" for m in results)
    assert sum(1 for k, _ in events if k == "error") == 2


def test_driver_error_reported_to_model(driver, script):
    client = script([[("click", {"element": "Next"})], [("answer", {"content": "ok"})]])
    run, _, _ = make_run(driver)
    assert run.run() == "ok"
    assert tool_results(client)[0]["content"].startswith("ERROR")


def test_only_first_call_runs(driver, script):
    client = script([[click("Next"), click("Pay £9", irreversible=True)], [("answer", {"content": "x"})]])
    run, asked, _ = make_run(driver, approvals=[True])
    run.run()
    assert len(taps(driver)) == 1 and asked == []
    results = tool_results(client)
    assert [m["tool_call_id"] for m in results] == ["call_1", "call_2"]
    assert results[1]["content"].startswith("SKIPPED")


def test_scroll_uses_driver_scroll(driver, script):
    client = script([[("scroll", {"direction": "down"})], [("scroll", {"direction": "sideways"})],
                     [("answer", {"content": "x"})]])
    run, _, _ = make_run(driver)
    run.run()
    assert driver.log == [("scroll", "down")]
    assert tool_results(client)[1]["content"].startswith("ERROR")


def test_stop_during_model_call_cancels_actions(driver, script):
    holder = {}
    script([[click("Next"), click("Other")]], on_create=lambda n: setattr(holder["run"], "stop_requested", True))
    run, _, events = make_run(driver)
    holder["run"] = run
    assert run.run() == "Stopped by user."
    assert driver.log == []
    assert events[-1] == ("done", {"answer": "Stopped by user.", "steps": 0})


def test_keeps_last_three_screenshots(driver, script):
    client = script([[("wait", {"seconds": 0})]] * 5 + [[("answer", {"content": "x"})]])
    run, _, _ = make_run(driver)
    run.run()
    last = client.requests[-1]
    parts = [p for m in last if m["role"] == "user" and isinstance(m["content"], list) for p in m["content"]]
    assert sum(p["type"] == "image_url" for p in parts) == 3
    assert sum(p.get("text") == "[screenshot evicted]" for p in parts) == 3
    observations = [m for m in last if m["role"] == "user" and isinstance(m["content"], list)]
    assert [any(p["type"] == "image_url" for p in m["content"]) for m in observations] == [False] * 3 + [True] * 3


def test_trim_images_unit():
    def obs(tag):
        return {"role": "user", "content": [{"type": "image_url", "image_url": {"url": tag}}]}

    msgs = [{"role": "system", "content": "s"}, {"role": "user", "content": "task"}] + [obs(str(i)) for i in range(5)]
    _trim_images(msgs)
    kept = [m["content"][0]["image_url"]["url"] for m in msgs[2:] if m["content"][0]["type"] == "image_url"]
    assert kept == ["2", "3", "4"]


def test_no_reasoning_or_extra_fields_fed_back(driver, script):
    client = script([[click("Next")], [("answer", {"content": "x"})]])
    run, _, _ = make_run(driver)
    run.run()
    assistant = [m for m in client.requests[-1] if m["role"] == "assistant"]
    assert set(assistant[0]) == {"role", "content", "tool_calls"}


class FlakyScreen:
    """Wraps a driver so chosen screenshot() calls (1-based) raise like a Mirroring pause."""

    def __init__(self, inner, fail_on):
        self.inner, self.fail_on, self.calls = inner, set(fail_on), 0

    def screenshot(self):
        self.calls += 1
        if self.calls in self.fail_on:
            raise RuntimeError("iPhone locked or in use")
        return self.inner.screenshot()

    def __getattr__(self, name):
        return getattr(self.inner, name)


def test_transient_screenshot_failure_is_retried(driver, script):
    script([[click("Next")], [("answer", {"content": "ok"})]])
    flaky = FlakyScreen(driver, fail_on={2, 3})
    run, _, events = make_run(flaky)
    assert run.run() == "ok"
    assert taps(driver) == [("tap", 0.5, 0.5)]
    errors = [d["error"] for k, d in events if k == "error"]
    assert errors == ["screenshot failed (1/3): iPhone locked or in use", "screenshot failed (2/3): iPhone locked or in use"]
    assert events[-1] == ("done", {"answer": "ok", "steps": 2})


def test_persistent_screenshot_failure_ends_with_real_step_count(driver, script):
    client = script([[click("Next")], [("answer", {"content": "unreachable"})]])
    flaky = FlakyScreen(driver, fail_on={2, 3, 4})
    run, _, events = make_run(flaky)
    result = run.run()
    assert result == "Lost sight of the phone: iPhone locked or in use"
    assert len(client.requests) == 1
    assert sum(1 for k, _ in events if k == "error") == 3
    assert events[-1] == ("done", {"answer": result, "steps": 1})


def test_stop_during_screenshot_retry(driver, script):
    script([[click("Next")]])
    flaky = FlakyScreen(driver, fail_on={1})
    run, _, events = make_run(flaky)
    run.emit = lambda k, d: (events.append((k, d)), k == "error" and setattr(run, "stop_requested", True))
    assert run.run() == "Stopped by user."
    assert flaky.calls == 1 and driver.log == []
    assert events[-1] == ("done", {"answer": "Stopped by user.", "steps": 0})


def test_approval_granted_after_stop_is_ignored(driver, script):
    script([[("submit", {"summary": "Pay", "x": 500, "y": 900})]])
    run, _, _ = make_run(driver)
    run.approve = lambda s: setattr(run, "stop_requested", True) or True
    assert run.run() == "Stopped by user."
    assert driver.log == []


@pytest.mark.parametrize("label", ["Photos", "Photos app", "App Store", "Wallet", "AlipayHK", "Tap & Go"])
def test_off_limits_apps_never_opened_or_tapped(driver, script, label):
    script([[("open_app", {"name": label})], [click(label)], [("write", {"content": label})],
            [("answer", {"content": "ok"})]])
    run, asked, _ = make_run(driver)
    run.run()
    assert driver.log == []
    assert asked == []


@pytest.mark.parametrize("label", ["Add photos", "Take a photo", "Settings", "Eat Me", "Order from Deliveroo"])
def test_mentions_of_off_limits_words_still_allowed(label):
    assert not agent._off_limits(label)


def test_real_apps_are_swapped_for_mock_apps(driver, script):
    assert agent.mockify("Popeyes on Uber Eats vs Deliveroo, then Uber") == "Pop Thighs on Munch Box vs Eat Me, then Ryde Me"
    assert agent._off_limits("Deliveroo") and agent._off_limits("Uber Eats app")
    for mock in set(agent.MOCK_APPS.values()):  # every mock app stays reachable
        assert not agent._off_limits(mock), mock
    client = script([[("open_app", {"name": "Deliveroo"})], [("write", {"content": "Popeyes"})],
                     [("answer", {"content": "ok"})]])
    run, _, events = make_run(driver)
    run.task = "Open Deliveroo and search Popeyes"
    assert run.run() == "ok"
    assert ("open_app", "Eat Me") in driver.log and ("type", "Pop Thighs") in driver.log
    assert any(k == "mock" for k, _ in events)
    assert "Open Eat Me and search Pop Thighs" in str(client.requests[0])
