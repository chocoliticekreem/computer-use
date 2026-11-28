import base64
import io
from dataclasses import dataclass
from typing import Protocol

from PIL import Image


@dataclass
class Screen:
    image: Image.Image

    @property
    def width(self) -> int:
        return self.image.width

    @property
    def height(self) -> int:
        return self.image.height

    def jpeg_b64(self, max_edge: int = 1280, quality: int = 80) -> str:
        img = self.image.convert("RGB")
        scale = max_edge / max(img.size)
        if scale < 1:
            img = img.resize((round(img.width * scale), round(img.height * scale)))
        buf = io.BytesIO()
        img.save(buf, format="JPEG", quality=quality)
        return base64.b64encode(buf.getvalue()).decode()


SCROLLS = {
    "down": (0.5, 0.75, 0.5, 0.3),
    "up": (0.5, 0.3, 0.5, 0.75),
    "left": (0.85, 0.5, 0.15, 0.5),
    "right": (0.15, 0.5, 0.85, 0.5),
}


class Driver(Protocol):
    """A phone the agent can see and touch. Coordinates are fractions 0..1 of the screen."""

    name: str

    def screenshot(self) -> Screen: ...

    def tap(self, fx: float, fy: float) -> None: ...

    def swipe(self, fx1: float, fy1: float, fx2: float, fy2: float) -> None: ...

    def scroll(self, direction: str) -> None: ...

    def type_text(self, text: str) -> None: ...

    def press_enter(self) -> None: ...

    def press_backspace(self) -> None: ...

    def home(self) -> None: ...

    def back(self) -> None: ...

    def open_app(self, name: str) -> None: ...
