import base64
import io
import os

import httpx
from PIL import Image

from tomer.drivers.base import SCROLLS, Screen

PHONED_URL = os.environ.get("PHONED_URL", "http://127.0.0.1:47802")


class PhonedDriver:
    """Our own Zeptap: Mac as Bluetooth HID to the iPhone, screen over USB (see phoned/)."""

    def __init__(self, phone: str | None = None):
        self.phone = phone
        self.name = f"phoned:{phone or 'default'}"
        self._client = httpx.Client(base_url=PHONED_URL, timeout=60)
        self._size = (591, 1280)

    def _call(self, path: str, **body) -> dict:
        if self.phone:
            body["phone"] = self.phone
        r = self._client.post(path, json=body)
        r.raise_for_status()
        data = r.json()
        # phoned reports failures as HTTP 200 with ok=false and the reason in text.
        if data.get("ok") is False or data.get("error"):
            raise RuntimeError(f"phoned {path}: {data.get('text') or data.get('error')}")
        return data

    def _px(self, fx: float, fy: float) -> tuple[int, int]:
        return round(fx * self._size[0]), round(fy * self._size[1])

    def screenshot(self) -> Screen:
        data = self._call("/screenshot")
        if "jpeg_b64" not in data:
            raise RuntimeError(f"phoned /screenshot: {data.get('text') or 'no screen frame (is the iPhone on USB?)'}")
        img = Image.open(io.BytesIO(base64.b64decode(data["jpeg_b64"])))
        self._size = img.size
        return Screen(img)

    def tap(self, fx: float, fy: float) -> None:
        x, y = self._px(fx, fy)
        self._call("/tap", x=x, y=y)

    def swipe(self, fx1: float, fy1: float, fx2: float, fy2: float) -> None:
        x1, y1 = self._px(fx1, fy1)
        x2, y2 = self._px(fx2, fy2)
        self._call("/drag", from_x=x1, from_y=y1, to_x=x2, to_y=y2)

    def scroll(self, direction: str) -> None:
        self.swipe(*SCROLLS[direction])

    def type_text(self, text: str) -> None:
        self._call("/type_text", text=text)

    def press_enter(self) -> None:
        self._call("/press_key", key="return")

    def home(self) -> None:
        self._call("/home")

    def back(self) -> None:
        self._call("/back")

    def open_app(self, name: str) -> None:
        self._call("/open_app", name=name)
