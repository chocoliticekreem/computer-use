import base64
import io
import json
import types

import httpx
import pytest
from PIL import Image

import tomer.drivers.mirror as mirror
from tomer.drivers.phoned import PhonedDriver

NOT_PAIRED = {"ok": False, "phone": "p1", "text": "[iPhone] Not connected to the iPhone over Bluetooth."}


def phoned(handler) -> tuple[PhonedDriver, list]:
    seen: list = []

    def record(req: httpx.Request) -> httpx.Response:
        body = json.loads(req.content or b"{}")
        seen.append((req.url.path, body))
        return httpx.Response(200, json=handler(req.url.path, body))

    d = PhonedDriver()
    d._client = httpx.Client(base_url="http://phoned.test", transport=httpx.MockTransport(record))
    return d, seen


@pytest.mark.parametrize("act", [lambda d: d.tap(0.5, 0.5), lambda d: d.type_text("café"),
                                 lambda d: d.press_enter(), lambda d: d.open_app("Uber Eats"),
                                 lambda d: d.scroll("down"), lambda d: d.home(), lambda d: d.back()])
def test_phoned_ok_false_raises_with_its_text(act):
    d, _ = phoned(lambda path, body: NOT_PAIRED)
    with pytest.raises(RuntimeError, match="Not connected to the iPhone over Bluetooth"):
        act(d)


def test_phoned_success_returns_quietly_and_scales_pixels():
    d, seen = phoned(lambda path, body: {"ok": True, "text": "tapped"})
    d.tap(0.5, 0.25)
    assert seen == [("/tap", {"x": 296, "y": 320})]


def test_phoned_screenshot_without_usb_frame_is_a_clear_error():
    no_usb = {"ok": True, "text": "[iPhone] No screenshot: phoned can't see this iPhone's screen"}
    d, _ = phoned(lambda path, body: no_usb)
    with pytest.raises(RuntimeError, match="phoned /screenshot: .*can't see this iPhone's screen"):
        d.screenshot()


def test_phoned_screenshot_decodes_frame_and_tracks_size():
    buf = io.BytesIO()
    Image.new("RGB", (300, 650), "white").save(buf, format="JPEG")
    frame = {"ok": True, "jpeg_b64": base64.b64encode(buf.getvalue()).decode(), "text": "shot"}
    d, _ = phoned(lambda path, body: frame)
    assert d.screenshot().width == 300
    assert d._px(1.0, 1.0) == (300, 650)


MIRROR = {"kCGWindowOwnerName": "iPhone Mirroring", "kCGWindowLayer": 0, "kCGWindowAlpha": 1.0,
          "kCGWindowBounds": {"X": 400, "Y": 50, "Width": 400, "Height": 860}}
DOCK = {"kCGWindowOwnerName": "Dock", "kCGWindowLayer": 20, "kCGWindowAlpha": 1.0,
        "kCGWindowBounds": {"X": 0, "Y": 0, "Width": 1512, "Height": 982}}
NAMED_MIRROR = MIRROR | {"kCGWindowName": "iPhone Mirroring"}
CHROME = {"kCGWindowOwnerName": "Google Chrome", "kCGWindowLayer": 0, "kCGWindowAlpha": 1.0,
          "kCGWindowBounds": {"X": 0, "Y": 0, "Width": 700, "Height": 900}}


@pytest.fixture
def fake_mac(monkeypatch):
    """A MirrorDriver over a fake window list; records posted mouse events instead of clicking."""
    state = {"windows": [DOCK, MIRROR], "front": mirror.BUNDLE_ID, "posted": []}
    quartz = types.SimpleNamespace(
        kCGWindowListOptionOnScreenOnly=1, kCGWindowListExcludeDesktopElements=16, kCGNullWindowID=0,
        kCGWindowListOptionAll=0, kCGEventMouseMoved=5, kCGEventLeftMouseDown=1, kCGEventLeftMouseUp=2,
        kCGEventLeftMouseDragged=6, kCGMouseButtonLeft=0, kCGHIDEventTap=0, kCGScrollEventUnitPixel=0,
        CGWindowListCopyWindowInfo=lambda opts, wid: state["windows"] if opts else [NAMED_MIRROR],
        CGEventCreateMouseEvent=lambda src, kind, pt, btn: ("mouse", kind, pt),
        CGEventCreateScrollWheelEvent=lambda *a: ("wheel",),
        CGEventPost=lambda tap, ev: state["posted"].append(ev),
    )
    front = types.SimpleNamespace(bundleIdentifier=lambda: state["front"])
    monkeypatch.setattr(mirror, "Quartz", quartz)
    monkeypatch.setattr(mirror, "NSRunningApplication",
                        types.SimpleNamespace(runningApplicationsWithBundleIdentifier_=lambda b: []))
    monkeypatch.setattr(mirror, "NSWorkspace", types.SimpleNamespace(
        sharedWorkspace=lambda: types.SimpleNamespace(frontmostApplication=lambda: front)))
    monkeypatch.setattr(mirror, "time", types.SimpleNamespace(sleep=lambda s: None))
    monkeypatch.setattr(mirror, "_keymap", lambda: {})
    # activation fallbacks (osascript / open -b) must never touch the real Mac in tests
    monkeypatch.setattr(mirror, "subprocess", types.SimpleNamespace(
        run=lambda *a, **k: None, TimeoutExpired=TimeoutError))
    return mirror.MirrorDriver(), state


def test_mirror_tap_lands_inside_the_window_past_the_dock_overlay(fake_mac):
    d, state = fake_mac
    d.tap(0.5, 0.5)
    assert state["posted"][-1] == ("mouse", 2, (600, 480))


def test_mirror_refuses_to_click_when_another_window_covers_it(fake_mac):
    d, state = fake_mac
    state["windows"] = [DOCK, CHROME, MIRROR]
    for act in (lambda: d.tap(0.2, 0.5), lambda: d.scroll("down"), lambda: d.swipe(0.1, 0.5, 0.9, 0.5)):
        with pytest.raises(RuntimeError, match="Google Chrome is covering iPhone Mirroring"):
            act()
    assert state["posted"] == []


def test_mirror_refuses_keys_when_another_app_is_frontmost(fake_mac):
    d, state = fake_mac
    elsewhere = CHROME | {"kCGWindowBounds": {"X": 900, "Y": 0, "Width": 300, "Height": 300}}
    state["windows"] = [DOCK, elsewhere, MIRROR]
    with pytest.raises(RuntimeError, match="not the frontmost app"):
        d.press_enter()
    assert state["posted"] == []


def test_mirror_front_check_uses_window_order_not_stale_nsworkspace(fake_mac):
    d, state = fake_mac
    state["front"] = "com.apple.Safari"   # NSWorkspace is stale in a server process
    d.tap(0.5, 0.5)                       # Mirroring is the top window: the tap goes through
    assert state["posted"][-1] == ("mouse", 2, (600, 480))


def test_mirror_refuses_when_window_is_on_another_space(fake_mac):
    d, state = fake_mac
    state["windows"] = [DOCK]
    with pytest.raises(RuntimeError, match="not visible on this screen"):
        d.tap(0.5, 0.5)
    assert state["posted"] == []
