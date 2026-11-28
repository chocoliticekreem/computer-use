from PIL import Image

from tomer.drivers.base import Screen


class DryDriver:
    """Replays a fixed screenshot and logs actions. For testing the loop without a phone."""

    def __init__(self, image_path: str):
        self.name = f"dry:{image_path}"
        self._img = Image.open(image_path)
        self._img.load()
        self.log: list[tuple] = []

    def screenshot(self) -> Screen:
        return Screen(self._img)

    def tap(self, fx, fy):
        self.log.append(("tap", round(fx, 3), round(fy, 3)))

    def swipe(self, fx1, fy1, fx2, fy2):
        self.log.append(("swipe", fx1, fy1, fx2, fy2))

    def scroll(self, direction):
        self.log.append(("scroll", direction))

    def type_text(self, text):
        self.log.append(("type", text))

    def press_enter(self):
        self.log.append(("enter",))

    def home(self):
        self.log.append(("home",))

    def back(self):
        self.log.append(("back",))

    def press_backspace(self):
        self.log.append(("backspace",))

    def open_app(self, name):
        self.log.append(("open_app", name))
