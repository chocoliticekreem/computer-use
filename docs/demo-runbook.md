# Demo runbook (stage, about 4 min)

## 15 minutes before

- [ ] iPhone charged, on the same Wi-Fi as the Mac, Bluetooth on. Do Not Disturb **on** so no notifications appear on stage.
- [ ] iPhone Mirroring connected. Then **lock** the phone and leave it next to the Mac.
- [ ] Check it's live:
  ```
  uv run python -c "from tomer.drivers.mirror import MirrorDriver; MirrorDriver().screenshot()"
  ```
  It should exit without an error.
- [ ] Logged in on the phone: Deliveroo (with a recent order), Vinted (with a recent purchase).
- [ ] Start the server: `uv run tomer serve --driver mirror`. Open http://127.0.0.1:8787 in Chrome, full screen, zoom 110%.
- [ ] iPhone Mirroring window visible on screen and not covered. The driver refuses to click a covered window.
- [ ] Voice toggle on. Projector audio tested with one approval read-out.
- [ ] Fallback clips recorded: `docs/clips/` (screen recordings of each moment from a good rehearsal run).
- [ ] Gate passes: `uv run pytest -q`.

## Script

| Time | Beat | On screen | Fallback |
|-|-|-|-|
| 0:00 | **Hook:** "Same McDonald's, different price." | Two totals side by side (live, or the price-audit chart) | Recorded clip |
| 0:60 | **Action:** "Deliveroo forgot my drink." Say it into the mic, or click the chip. | Live phone, steps streaming, tap ripples | Clip |
| 1:45 | **Approval gate:** "Tomer needs your OK." Read the summary aloud, then press **A** | Approval sheet, then receipt with £ | n/a |
| 2:30 | **Third app:** "Vinted parcel never came." | Live or clip | Clip |
| 3:15 | **Close:** "Three apps. Three companies that never wanted this to be easy. No APIs. **Because Tomer can use any app you can.**" | Receipt wall | n/a |
| 3:40 | Why H: "Holo4: about 85% on OSWorld at about 8p a task. Pixels are the only door into iOS." | n/a | n/a |

## If something breaks live

- **"iPhone locked or in use":** unlock the phone, click Connect, lock it again. Say: "Real phone, real security."
- **A wrong tap:** let it recover. The agent re-reads the screen every step, and recovering live is part of the story.
- **Stuck for more than 30 s:** press Stop and play the clip for that moment.

## Q&A prep

- **"Isn't this refund fraud?"** You state the problem, you supply the photo, and you approve exactly what's sent. Tomer is an advocate, not a fabricator.
- **"Why not just an API, or Siri App Intents?"** Developers choose which intents to expose. Deliveroo will never expose "refund me", because the friction is the business model.
- **"Why H?"** iOS is closed to agents, so it has to be pixels. Holo4 is near-frontier on OSWorld at a fraction of the cost per task, which makes it affordable to run for every customer.
- **"Scale?"** `phoned` drives several phones per Mac over Bluetooth HID, with nothing installed on the phones.
