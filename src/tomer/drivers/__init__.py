from tomer.drivers.base import Driver, Screen


def make_driver(kind: str) -> Driver:
    if kind == "mirror":
        from tomer.drivers.mirror import MirrorDriver

        return MirrorDriver()
    if kind == "phoned":
        from tomer.drivers.phoned import PhonedDriver

        return PhonedDriver()
    raise ValueError(f"unknown driver {kind!r}: use 'mirror' or 'phoned'")


__all__ = ["Driver", "Screen", "make_driver"]
