import json
import time
import types

import pytest
from PIL import Image

import tomer.agent as agent
from tomer.drivers.dry import DryDriver


class FakeCall:
    def __init__(self, i: int, name: str, args):
        self.id = f"call_{i}"
        self.type = "function"
        arguments = args if isinstance(args, str) else json.dumps(args)
        self.function = types.SimpleNamespace(name=name, arguments=arguments)

    def model_dump(self) -> dict:
        return {"id": self.id, "type": "function",
                "function": {"name": self.function.name, "arguments": self.function.arguments}}


class FakeClient:
    """Scripted Holo4: each create() returns the next turn's tool calls and records the request."""

    def __init__(self, turns: list, on_create=None):
        self.turns = list(turns)
        self.requests: list[list[dict]] = []
        self.on_create = on_create
        self.chat = types.SimpleNamespace(completions=types.SimpleNamespace(create=self._create))
        self.n = 0

    def _create(self, **kw):
        self.requests.append(json.loads(json.dumps(kw["messages"])))
        if self.on_create:
            self.on_create(len(self.requests))
        turn = self.turns.pop(0) if self.turns else [("answer", {"content": "script exhausted"})]
        calls = []
        for name, args in turn:
            self.n += 1
            calls.append(FakeCall(self.n, name, args))
        msg = types.SimpleNamespace(content=None, tool_calls=calls)
        return types.SimpleNamespace(choices=[types.SimpleNamespace(message=msg)])


@pytest.fixture(autouse=True)
def no_learning(monkeypatch, tmp_path):
    """Unit tests script every model call, so reflection/helper calls stay off unless a test opts in."""
    import tomer.memory as memory
    monkeypatch.setenv("TOMER_LEARN", "0")
    monkeypatch.setenv("TOMER_START_HOME", "0")
    import tomer.incidents as incidents
    monkeypatch.setattr(incidents, "enabled", lambda: False)  # never page anyone from tests
    monkeypatch.setattr(memory, "KNOWLEDGE", tmp_path / "knowledge")


@pytest.fixture(autouse=True)
def no_sleep(monkeypatch):
    monkeypatch.setattr(agent, "time", types.SimpleNamespace(sleep=lambda s: None, time=time.time))


@pytest.fixture
def screen_png(tmp_path) -> str:
    path = tmp_path / "phone.png"
    Image.new("RGB", (390, 844), "white").save(path)
    return str(path)


@pytest.fixture
def driver(screen_png) -> DryDriver:
    return DryDriver(screen_png)


@pytest.fixture
def script(monkeypatch):
    def install(turns: list, on_create=None) -> FakeClient:
        client = FakeClient(turns, on_create)
        monkeypatch.setattr(agent, "_client", lambda: client)
        return client

    return install
