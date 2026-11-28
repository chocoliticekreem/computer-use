import os

import pytest

from tomer.agent import Run
from tomer.drivers.dry import DryDriver

IMAGE = os.environ.get("TOMER_LIVE_IMAGE", "")

pytestmark = pytest.mark.live


@pytest.mark.skipif(os.environ.get("TOMER_LIVE") != "1" or not os.path.isfile(IMAGE),
                    reason="set TOMER_LIVE=1 and TOMER_LIVE_IMAGE=<screenshot.png> to call the real Holo4")
def test_holo4_answers_from_dry_screenshot():
    driver = DryDriver(IMAGE)
    events: list[tuple[str, dict]] = []
    asked: list[str] = []
    run = Run(
        "Look at the screen. Report the date shown above the first message, then stop. Do not tap anything.",
        driver,
        lambda k, d: events.append((k, d)),
        lambda s: asked.append(s) or False,
        max_steps=4,
    )
    answer = run.run()
    print("answer:", answer, "| actions:", [(d["tool"], d["args"]) for k, d in events if k == "action"])
    assert [k for k, _ in events if k == "error"] == []
    assert "28" in answer
