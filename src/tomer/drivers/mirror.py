import ctypes
import subprocess
import tempfile
import time
from ctypes import POINTER, byref, c_uint8, c_uint16, c_uint32, c_ulong, c_void_p

import ApplicationServices as AX
import objc
import Quartz
from AppKit import (
    NSApplicationActivateIgnoringOtherApps,
    NSPasteboard,
    NSPasteboardTypeString,
    NSRunningApplication,
    NSWorkspace,
)
from PIL import Image

from tomer.drivers.base import Screen

OWNER = "iPhone Mirroring"
BUNDLE_ID = "com.apple.ScreenContinuity"
KEY_RETURN = 36
KEY_DELETE = 51
KEY_SHIFT = 56
KEY_1 = 18
KEY_3 = 20
KEY_V = 9
EDGE_PT = 2
WHEEL = {"down": (-40, 0), "up": (40, 0), "left": (0, -40), "right": (0, 40)}
LOCKED = "iPhone locked or in use: unlock it, then press Connect in iPhone Mirroring"


def _keymap() -> dict[str, tuple[int, bool]]:
    """Printable ASCII -> (virtual keycode, shift) for the current keyboard layout."""
    carbon = ctypes.CDLL("/System/Library/Frameworks/Carbon.framework/Carbon")
    cf = ctypes.CDLL("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
    carbon.TISCopyCurrentKeyboardLayoutInputSource.restype = c_void_p
    carbon.TISGetInputSourceProperty.restype = c_void_p
    carbon.TISGetInputSourceProperty.argtypes = [c_void_p, c_void_p]
    carbon.LMGetKbdType.restype = c_uint8
    cf.CFDataGetBytePtr.restype = c_void_p
    cf.CFDataGetBytePtr.argtypes = [c_void_p]
    carbon.UCKeyTranslate.argtypes = [c_void_p, c_uint16, c_uint16, c_uint32, c_uint32, c_uint32,
                                      POINTER(c_uint32), c_ulong, POINTER(c_ulong), POINTER(c_uint16)]
    src = carbon.TISCopyCurrentKeyboardLayoutInputSource()
    data = carbon.TISGetInputSourceProperty(src, c_void_p.in_dll(carbon, "kTISPropertyUnicodeKeyLayoutData"))
    if not data:
        return {}
    layout, kbd, buf, out = cf.CFDataGetBytePtr(data), carbon.LMGetKbdType(), (c_uint16 * 4)(), {}
    for shift in (False, True):
        for code in range(128):
            if 65 <= code <= 92:  # keypad: avoid sending numpad keys for digits and operators
                continue
            dead, n = c_uint32(0), c_ulong(0)
            carbon.UCKeyTranslate(layout, code, 0, 2 if shift else 0, kbd, 1, byref(dead), 4, byref(n), buf)
            ch = "".join(map(chr, buf[: n.value]))
            if len(ch) == 1 and 32 <= ord(ch) < 127:
                out.setdefault(ch, (code, shift))
    return out


class MirrorDriver:
    """Drives the real iPhone through macOS iPhone Mirroring: window screenshots + synthetic mouse."""

    name = "mirror"

    def __init__(self):
        self._content = (16 / 762, 76 / 1674, 746 / 762, 1658 / 1674)
        try:
            self._keys = _keymap()
        except (OSError, ValueError):
            self._keys = {}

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

    @staticmethod
    def _is_front() -> bool:
        """NSWorkspace.frontmostApplication() goes stale in a process without a run loop (our server),
        so read the real front-to-back window order instead: the first normal on-screen window wins."""
        wins = Quartz.CGWindowListCopyWindowInfo(
            Quartz.kCGWindowListOptionOnScreenOnly | Quartz.kCGWindowListExcludeDesktopElements, Quartz.kCGNullWindowID)
        for w in wins or []:
            if w.get("kCGWindowLayer") == 0 and w.get("kCGWindowAlpha", 1) > 0:
                return w.get("kCGWindowOwnerName") == OWNER
        return False

    def _activate(self) -> None:
        """Bring Mirroring to the front. macOS ignores activate requests from a background process
        (our server when the user is in the browser), so escalate: NSRunningApplication, then
        AppleScript `activate`, then `open -b`, polling up to ~1.5 s."""
        for app in NSRunningApplication.runningApplicationsWithBundleIdentifier_(BUNDLE_ID):
            app.activateWithOptions_(NSApplicationActivateIgnoringOtherApps)
        time.sleep(0.15)
        if self._is_front():
            return
        for cmd in (["osascript", "-e", f'tell application id "{BUNDLE_ID}" to activate'],
                    ["open", "-b", BUNDLE_ID]):
            try:
                subprocess.run(cmd, timeout=3, capture_output=True)
            except (OSError, subprocess.TimeoutExpired):
                continue
            for _ in range(7):
                time.sleep(0.1)
                if self._is_front():
                    return

    def _focus(self) -> None:
        """Key events go to the focused app, so refuse to type unless Mirroring is in front."""
        self._activate()
        if not self._is_front():
            raise RuntimeError("iPhone Mirroring is not the frontmost app: not sending keys elsewhere")

    def _menu_item(self, title: str):
        def get(el, attr):
            err, value = AX.AXUIElementCopyAttributeValue(el, attr, None)
            return value if err == 0 else None

        app = AX.AXUIElementCreateApplication(self._window()["kCGWindowOwnerPID"])
        for top in get(get(app, "AXMenuBar"), "AXChildren") or []:
            if get(top, "AXTitle") != "View":
                continue
            for menu in get(top, "AXChildren") or []:
                for item in get(menu, "AXChildren") or []:
                    if get(item, "AXTitle") == title:
                        return item, bool(get(item, "AXEnabled"))
        return None, True

    def _connected(self) -> bool:
        if self._menu_item("Home Screen")[1]:
            return True
        self._activate()
        return self._menu_item("Home Screen")[1]

    def _press_menu(self, title: str, key: int) -> None:
        item, enabled = self._menu_item(title)
        if item is not None and not enabled:
            raise RuntimeError(LOCKED)
        if item is None or AX.AXUIElementPerformAction(item, "AXPress") != 0:
            self._focus()
            self._key(key, Quartz.kCGEventFlagMaskCommand)

    def _point(self, fx: float, fy: float) -> tuple[float, float]:
        x, y, w, h = self._bounds()
        return x + fx * w, y + fy * h

    def _pointer_target(self, fx: float, fy: float) -> tuple[float, float]:
        """Mouse events are posted globally, so refuse unless Mirroring is in front and on top at (x, y)."""
        # Window order lags activation by a few frames, so re-check before refusing.
        owner = None
        for _ in range(8):
            if not self._is_front():
                self._activate()
            x, y = self._point(fx, fy)
            owner = self._top_owner_at(x, y)
            if owner == OWNER:
                return x, y
            time.sleep(0.15)
        if owner:
            raise RuntimeError(f"{owner} is covering iPhone Mirroring: not clicking it")
        raise RuntimeError("iPhone Mirroring is not visible on this screen: not clicking")

    def _top_owner_at(self, x: float, y: float) -> str | None:
        opts = Quartz.kCGWindowListOptionOnScreenOnly | Quartz.kCGWindowListExcludeDesktopElements
        for w in Quartz.CGWindowListCopyWindowInfo(opts, Quartz.kCGNullWindowID) or []:
            b = w.get("kCGWindowBounds") or {}
            left, top = b.get("X", 0), b.get("Y", 0)
            # Layer 0 only: the Dock and Window Server keep full-screen overlay windows above it.
            if w.get("kCGWindowLayer") != 0 or w.get("kCGWindowAlpha", 1) == 0:
                continue
            if left <= x < left + b.get("Width", 0) and top <= y < top + b.get("Height", 0):
                return w.get("kCGWindowOwnerName")
        return None

    def _mouse(self, kind: int, x: float, y: float) -> None:
        ev = Quartz.CGEventCreateMouseEvent(None, kind, (x, y), Quartz.kCGMouseButtonLeft)
        Quartz.CGEventPost(Quartz.kCGHIDEventTap, ev)

    def _post(self, code: int, down: bool, flags: int = 0) -> None:
        ev = Quartz.CGEventCreateKeyboardEvent(None, code, down)
        Quartz.CGEventSetFlags(ev, flags)
        Quartz.CGEventPost(Quartz.kCGHIDEventTap, ev)
        time.sleep(0.03)

    def _key(self, code: int, flags: int = 0) -> None:
        self._post(code, True, flags)
        self._post(code, False, flags)

    def _shifted(self, code: int) -> None:
        self._post(KEY_SHIFT, True, Quartz.kCGEventFlagMaskShift)
        self._key(code, Quartz.kCGEventFlagMaskShift)
        self._post(KEY_SHIFT, False)

    def screenshot(self) -> Screen:
        if not self._connected():
            raise RuntimeError(LOCKED)
        wid = self._window()["kCGWindowNumber"]
        with tempfile.NamedTemporaryFile(suffix=".png") as f:
            subprocess.run(["screencapture", "-x", "-o", "-l", str(wid), f.name], check=True)
            img = Image.open(f.name)
            img.load()
        if "A" in img.getbands():
            box = img.getchannel("A").point(lambda v: 255 if v > 250 else 0).getbbox()
            if box:
                self._content = (box[0] / img.width, box[1] / img.height, box[2] / img.width, box[3] / img.height)
        return Screen(img)

    def frame(self) -> Screen:
        """Cheap live-feed capture (~40 ms): grabs the window in-process, no lock-state check, no focus change."""
        wid = self._window()["kCGWindowNumber"]
        with objc.autorelease_pool():
            cg = Quartz.CGWindowListCreateImage(
                Quartz.CGRectNull, Quartz.kCGWindowListOptionIncludingWindow, wid,
                Quartz.kCGWindowImageBoundsIgnoreFraming,
            )
            if cg is None:
                return self.screenshot()
            w, h, bpr = Quartz.CGImageGetWidth(cg), Quartz.CGImageGetHeight(cg), Quartz.CGImageGetBytesPerRow(cg)
            data = bytes(Quartz.CGDataProviderCopyData(Quartz.CGImageGetDataProvider(cg)))
        return Screen(Image.frombuffer("RGBA", (w, h), data, "raw", "BGRA", bpr, 1))

    @property
    def content_box(self) -> tuple[float, float, float, float]:
        """Phone screen area inside the window image, as fractions (left, top, right, bottom)."""
        return self._content

    def tap(self, fx: float, fy: float) -> None:
        x, y = self._pointer_target(fx, fy)
        self._mouse(Quartz.kCGEventMouseMoved, x, y)
        time.sleep(0.05)
        self._mouse(Quartz.kCGEventLeftMouseDown, x, y)
        time.sleep(0.08)
        self._mouse(Quartz.kCGEventLeftMouseUp, x, y)

    def _drag(self, fx1: float, fy1: float, fx2: float, fy2: float, ease: bool = False) -> None:
        x1, y1 = self._pointer_target(fx1, fy1)
        x2, y2 = self._pointer_target(fx2, fy2)
        self._mouse(Quartz.kCGEventMouseMoved, x1, y1)
        time.sleep(0.05)
        self._mouse(Quartz.kCGEventLeftMouseDown, x1, y1)
        time.sleep(0.05)
        steps = 20
        for i in range(1, steps + 1):
            t = (i / steps) ** 2 if ease else i / steps
            self._mouse(Quartz.kCGEventLeftMouseDragged, x1 + (x2 - x1) * t, y1 + (y2 - y1) * t)
            time.sleep(0.015)
        time.sleep(0.05)
        self._mouse(Quartz.kCGEventLeftMouseUp, x2, y2)

    def swipe(self, fx1: float, fy1: float, fx2: float, fy2: float) -> None:
        self._drag(fx1, fy1, fx2, fy2)

    def scroll(self, direction: str) -> None:
        dy, dx = WHEEL[direction]
        left, top, right, bottom = self._content
        x, y = self._pointer_target((left + right) / 2, (top + bottom) / 2)
        self._mouse(Quartz.kCGEventMouseMoved, x, y)
        time.sleep(0.05)
        for _ in range(10):
            ev = Quartz.CGEventCreateScrollWheelEvent(None, Quartz.kCGScrollEventUnitPixel, 2, dy, dx)
            Quartz.CGEventPost(Quartz.kCGHIDEventTap, ev)
            time.sleep(0.016)

    def type_text(self, text: str) -> None:
        self._focus()
        if not all(ch in self._keys for ch in text):
            # No real key for this text (non-ASCII, newline): paste via the clipboard Mirroring shares.
            pb = NSPasteboard.generalPasteboard()
            pb.clearContents()
            pb.setString_forType_(text, NSPasteboardTypeString)
            self._key(self._keys.get("v", (KEY_V, False))[0], Quartz.kCGEventFlagMaskCommand)
            return
        for ch in text:
            code, shift = self._keys[ch]
            if shift:
                self._shifted(code)
            else:
                self._key(code)
            time.sleep(0.02)

    def press_enter(self) -> None:
        self._focus()
        self._key(KEY_RETURN)

    def press_backspace(self) -> None:
        self._focus()
        self._key(KEY_DELETE)

    def home(self) -> None:
        self._press_menu("Home Screen", KEY_1)

    def back(self) -> None:
        left, _, right, _ = self._content
        fx = left + EDGE_PT / self._bounds()[2]
        self._drag(fx, 0.5, fx + 0.6 * (right - left), 0.5, ease=True)

    def open_app(self, name: str) -> None:
        self.home()
        time.sleep(0.6)
        self._press_menu("Spotlight", KEY_3)
        time.sleep(0.8)
        self.type_text(name)
        time.sleep(1.0)
        self.press_enter()
