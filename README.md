# Tomer: your side of every app

Tomer is an agent that works on **your real iPhone**. It does what companies hide inside their apps: the price you're quietly charged, the refund maze, the dispute window that closes in two days.

Companies put prices, refunds and disputes inside apps on purpose. There is no API for them, and there never will be, because the friction makes them money. The only way in is the way you get in: the screen. iOS is closed to agents, so pixels are the only door.

Built at the H Company Computer Use Agents Hackathon, London, 28 Nov 2026, on **H Company's Holo4**.

## How it works

```
 you (voice / text) ──► Tomer UI ──► agent loop ──► Holo4 (H Models API)
                          ▲  │            │  screenshot → one action → verify
                          │  │            ▼
                 approval │  │      phone driver
                    gate  │  │      ├─ mirror : macOS iPhone Mirroring window
                          │  │      └─ phoned : our Zeptap rebuild, Bluetooth HID in + USB screen out
                          └──┴── live SSE: screen, steps, approvals, receipt
```

- **Brain:** `holo4-27b` through the H Models API, using function calling. Coordinates are on a 0–1000 grid of the exact screenshot sent, and only the last 3 screenshots stay in context.
- **Hands:** each driver turns a 0–1 fraction of the screen into a real touch.
  - `mirror` posts CGEvents into the iPhone Mirroring window. It refuses to send input if that window isn't in front and visible.
  - `phoned` makes the Mac a Bluetooth keyboard and absolute pointer to the phone. Nothing is installed on the phone.
- **Safety:** irreversible steps (pay, order, send, submit, request) can only go through the `submit` tool. `submit` asks you in plain English first, and one approval covers exactly one action. Pressing Return to submit is gated too.

## Run it

```bash
uv sync
uv run holo login --key            # paste your H API key (stored in ~/.config/hai/.env)
uv run tomer serve --driver mirror # http://127.0.0.1:8787
# or from the terminal:
uv run tomer run "Open Deliveroo and show my last order" --driver mirror
```

- **iPhone Mirroring:** needs macOS 15+ and an iPhone on iOS 18+ signed into the same Apple ID. The phone must be locked and nearby.
- **phoned:** see [`phoned/README.md`](phoned/README.md).
- **Without a phone:** `--driver dry:screenshot.png` runs the loop against a fixed image.

## Mock apps

Parody iPhone apps (food delivery, rides, marketplace, courier, shopping...) for demoing Tomer without risking real accounts. Everything is fake and local. Install them all on a paired iPhone with:

```bash
mockapps/install.sh            # or: --all (every phone), <UDID>..., or app names like Grubroo Ryde
```

See [`mockapps/README.md`](mockapps/README.md) for each app's demo flow.

## Tests

```bash
uv run pytest -q                    # 108 tests: loop, approval gate, server, drivers
TOMER_LIVE=1 TOMER_LIVE_IMAGE=shot.png uv run pytest -q   # also hits the real Holo4
```

## Docs

- [`docs/pitch.md`](docs/pitch.md): demo script, three daily-life moments, and the close.
- [`docs/strategy.md`](docs/strategy.md): H's moat, the "can an API replace it?" test, and the ideas we killed.
- [`docs/agents-api.md`](docs/agents-api.md): H API notes.
- [`docs/zeptap/`](docs/zeptap/): reverse-engineering notes behind `phoned`.
- [`PLAN.md`](PLAN.md): the multi-phone price-audit plan.
