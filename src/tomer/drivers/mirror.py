import subprocess
import tempfile
import time

import Quartz
from AppKit import NSApplicationActivateIgnoringOtherApps, NSRunningApplication
from PIL import Image

from tomer.drivers.base import Screen

OWNER = "iPhone Mirroring"
BUNDLE_ID = "com.apple.ScreenContinuity"
KEY_RETURN = 36
KEY_SPACE = 49
KEY_1 = 18
KEY_3 = 20


class MirrorDriver:
    """Drives the real iPhone through macOS iPhone Mirroring: window screenshots + synthetic mouse."""

    name = "mirror"

    def _window(self) -> dict:
        wins = Quartz.CGWindowListCopyWindowInfo(Quartz.kCGWindowListOptionAll, Quartz.kCGNullWindowID)
        for w in wins:
            if (
                w.get("kCGWindowOwnerName") == OWNER
                and w.get("kCGWindowLayer") == 0
                and w.get("kCGWindowName") == OWNER
            ):
                return w
        raise RuntimeError("iPhone Mirroring window not found: open iPhone Mirroring and keep it on screen")

    def _bounds(self) -> tuple[float, float, float, float]:
        b = self._window()["kCGWindowBounds"]
        return b["X"], b["Y"], b["Width"], b["Height"]

    def _activate(self) -> None:
        for app in NSRunningApplication.runningApplicationsWithBundleIdentifier_(BUNDLE_ID):
            app.activateWithOptions_(NSApplicationActivateIgnoringOtherApps)
        time.sleep(0.15)

    def _point(self, fx: float, fy: float) -> tuple[float, float]:
        x, y, w, h = self._bounds()
        return x + fx * w, y + fy * h

    def _mouse(self, kind: int, x: float, y: float) -> None:
        ev = Quartz.CGEventCreateMouseEvent(None, kind, (x, y), Quartz.kCGMouseButtonLeft)
        Quartz.CGEventPost(Quartz.kCGHIDEventTap, ev)

    def _key(self, code: int, flags: int = 0) -> None:
        for down in (True, False):
            ev = Quartz.CGEventCreateKeyboardEvent(None, code, down)
            Quartz.CGEventSetFlags(ev, flags)
            Quartz.CGEventPost(Quartz.kCGHIDEventTap, ev)
            time.sleep(0.03)

    def screenshot(self) -> Screen:
        wid = self._window()["kCGWindowNumber"]
        with tempfile.NamedTemporaryFile(suffix=".png") as f:
            subprocess.run(["screencapture", "-x", "-o", "-l", str(wid), f.name], check=True)
            img = Image.open(f.name)
            img.load()
        return Screen(img)

    def tap(self, fx: float, fy: float) -> None:
        self._activate()
        x, y = self._point(fx, fy)
        self._mouse(Quartz.kCGEventMouseMoved, x, y)
        time.sleep(0.05)
        self._mouse(Quartz.kCGEventLeftMouseDown, x, y)
        time.sleep(0.08)
        self._mouse(Quartz.kCGEventLeftMouseUp, x, y)

    def swipe(self, fx1: float, fy1: float, fx2: float, fy2: float) -> None:
        self._activate()
        x1, y1 = self._point(fx1, fy1)
        x2, y2 = self._point(fx2, fy2)
        self._mouse(Quartz.kCGEventLeftMouseDown, x1, y1)
        steps = 20
        for i in range(1, steps + 1):
            t = i / steps
            self._mouse(Quartz.kCGEventLeftMouseDragged, x1 + (x2 - x1) * t, y1 + (y2 - y1) * t)
            time.sleep(0.015)
        self._mouse(Quartz.kCGEventLeftMouseUp, x2, y2)

    def type_text(self, text: str) -> None:
        self._activate()
        for ch in text:
            for down in (True, False):
                ev = Quartz.CGEventCreateKeyboardEvent(None, 0, down)
                Quartz.CGEventKeyboardSetUnicodeString(ev, len(ch), ch)
                Quartz.CGEventPost(Quartz.kCGHIDEventTap, ev)
            time.sleep(0.02)

    def press_enter(self) -> None:
        self._activate()
        self._key(KEY_RETURN)

    def home(self) -> None:
        self._activate()
        self._key(KEY_1, Quartz.kCGEventFlagMaskCommand)

    def back(self) -> None:
        self.swipe(0.01, 0.5, 0.6, 0.5)

    def open_app(self, name: str) -> None:
        self.home()
        time.sleep(0.6)
        self._key(KEY_3, Quartz.kCGEventFlagMaskCommand)
        time.sleep(0.8)
        self.type_text(name)
        time.sleep(1.0)
        self.press_enter()
