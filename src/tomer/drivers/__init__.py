from tomer.drivers.base import Driver, Screen


def make_driver(kind: str) -> Driver:
    if kind == "mirror":
        from tomer.drivers.mirror import MirrorDriver

        return MirrorDriver()
    if kind == "phoned" or kind.startswith("phoned:"):
        from tomer.drivers.phoned import PhonedDriver

        # phoned:<udid or name> pins one phone when several are connected
        return PhonedDriver(kind.split(":", 1)[1] or None if ":" in kind else None)
    raise ValueError(f"unknown driver {kind!r}: use 'mirror', 'phoned' or 'phoned:<udid|name>'")


__all__ = ["Driver", "Screen", "make_driver"]
