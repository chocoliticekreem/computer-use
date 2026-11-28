# Tomer: plan

**One line:** heyclicky, but for your iPhone. You get stuck in an app, ask out loud, and an AI buddy looks at your phone screen, **points at exactly where to tap**, and talks you through it. Or you say "just do it", and it taps for you, stopping before anything you can't undo.

**Customer frustration it removes:** "I'm stuck in this app" (bank, energy supplier, airline, carrier, Settings). Today the options are a support call queue, a 40-step help article with screenshots from an older version, or a grandchild. The help pages never match what's on *your* screen.

**Why it's new (originality, 15%):** H Companion and Rio, the Paris winners, did this on the **desktop**. Nobody has done it on a **real phone**. H's own roadmap says "mobile is next", and we're shipping it today on the H Agents API. **Nothing is installed on the phone:** no app, no signing, no developer mode. The phone just thinks a Bluetooth keyboard and mouse are connected.

---

## 1. heyclicky → phone

| Clicky (desktop) | Tomer (iPhone) |
|---|---|
| Hold a hotkey to invoke | **Back Tap:** double-tap the back of the phone (Accessibility → Touch → Back Tap → runs a Shortcut that hits our Mac's webhook). Fallback: a push-to-talk button / spacebar on the Mac. |
| Sees the screen only when invoked | Grabs **one frame** from the USB screen capture on invoke. No continuous recording. Same privacy line as Clicky. |
| Ask out loud, it answers out loud | Mac mic → speech-to-text. Reply through **ElevenLabs TTS** (partner, free Creator month). |
| "Points to exactly where to click" | **Moves the iPhone's own pointer** (the AssistiveTouch cursor, driven by our Bluetooth HID mouse) onto the target **without pressing**. The pointer sits on the button on the real phone. A ring and arrow are also drawn on the Mac-side mirror for the audience. |
| Talk mode: teaches you | **Teach:** one step at a time. Point, say "tap Wi-Fi Calling", wait until the screen changes (the user tapped), then the next step. |
| Agents: do the task | **Do:** the agent taps, types and swipes itself, and you watch. |
| Works in any app, no integrations | Works in any iOS app, because it only sees pixels and sends taps. |

## 2. Architecture

```
 Back Tap / spacebar ──► Mac app (Python server + mirror UI)
                             │  voice in: STT      voice out: ElevenLabs
                             ▼
                H Agents API session (Holo4), mode = teach | do
                             │  custom tools (awaiting_tool_results)
                             ▼
     our tools: screenshot · point(x,y) · tap(x,y) · swipe · type · home · ask_user · approve
                             │
                             ▼
               OUR phone bridge ("our own Zeptap")
     ├─ input:  Mac as Bluetooth Classic HID keyboard + absolute mouse ──► iPhone
     └─ screen: iPhone over USB as an AVCaptureDevice (newest frame only)
```

- **The H agent does the seeing and grounding.** Every custom tool returns the newest screenshot, so Holo picks the coordinates. Coordinates are fractions (0..1) of the screenshot, which map straight onto HID absolute 0..32767, so no per-model table is needed.
- **`point(x,y)`** is a HID pointer move with the button up. That's the whole "Clicky pointing" trick on a phone.
- **Teach-mode wait:** after `point`, poll the frame until it changes and settles (frame diff, a few hundred ms stable), then return the new screenshot to the agent.

### 2a. Building our bridge (from `docs/zeptap/`)
| Part | How | Risk |
|---|---|---|
| Screen | CoreMediaIO `kCMIOHardwarePropertyAllowScreenCaptureDevices` → the iPhone shows up as an AVCaptureDevice → keep newest frame → JPEG ≤1280 px | Low. Well-trodden (QuickTime does it). |
| HID input | Publish SDP HID record (124-byte descriptor: kbd + absolute pointer), set CoD `0x002540`, pair, open L2CAP 0x11/0x13, write `[0xA1, id, …]` reports | **High.** Recent macOS owns those PSMs, and Zeptap needs private CoreBluetooth calls (01 §4). |
| Pointer visible | AssistiveTouch on (Settings, or lockdown `AssistiveTouchEnabledByiTunes`) | Low. Just do it in Settings by hand today. |
| **Fallback for HID** | **ESP32 as the Bluetooth keyboard and mouse**, driven from the Mac over USB serial (`BleKeyboard`/`BleMouse`-style firmware, absolute pointer). Avoids the private macOS APIs entirely. | Medium. Needs an ESP32 on hand. |

**Rule:** timebox Mac-native HID to **90 min**. If it isn't tapping by 12:30, switch to the ESP32 path.

## 3. User control (10%), enforced in code

- **Approval gate:** `tap` checks OCR text under/near the target. Anything matching `Pay|Confirm|Buy|Place order|Delete|Send|Transfer|Cancel subscription|Sign out` turns into an `approve` custom tool call. A big Approve / Stop card on the Mac, plus voice ("say yes to go ahead").
- **Stop anytime:** Back Tap again, or saying "stop", interrupts the H session.
- **Live view:** mirror of the phone plus the agent's current step and reasoning on the Mac screen.
- **Privacy:** one frame per invoke in teach mode; frames are kept in memory only; no screenshots saved unless "record demo" is on.

## 4. Today's build (now → 16:00 submission)

| Time | Task | Done when |
|---|---|---|
| 11:00–11:30 | Repo skeleton. H API key works with a hello session. AssistiveTouch on, phone unlocked, keyboard layout US. | `holo` returns an answer. |
| 11:00–12:30 (A) | **Screen capture**: Swift/PyObjC helper that serves `GET /frame.jpg`. | Mirror shows live phone. |
| 11:00–12:30 (B) | **HID input**: Mac-native path; ESP32 fallback ready in parallel. | `tap(0.5,0.5)` opens something on the phone. |
| 12:30–13:30 | Custom tools on an H session: screenshot, point, tap, swipe, type, home. **Do mode** completes "turn on Dark Mode" end to end. | 3 runs in a row succeed. |
| 13:30–14:15 | **Teach mode**: point + voice + wait-for-change loop. | Agent walks a human through a 4-step Settings flow. |
| 14:15–14:45 | Voice in (STT) and out (ElevenLabs). Back Tap → webhook invoke. | Double-tap the phone, ask, hear the answer. |
| 14:45–15:15 | Approval gate + stop. Mirror UI polish (pointer ring, step list). | A "Pay" button triggers the Approve card. |
| 15:15–15:45 | Rehearse demo 3×, record a backup video, write the submission. | Video saved. |
| **15:45** | **Submit at showcase.hcompany.ai/submit** (closes 16:00 sharp). | |

**Scope:** **one phone**, two rehearsed flows. Multi-phone is a "next" slide, not a build task.

## 5. Demo script (≈2 min)

1. **The pain (15s):** "Your mum is stuck in her banking app and calls you. You can't see her screen."
2. **Teach (45s):** Double-tap the back of the phone. "How do I turn on Wi-Fi Calling?" The pointer glides onto **Phone** on the real iPhone, and the voice says "tap Phone". The user taps, the pointer moves to the next step, and so on until it's done. The audience sees the real phone on the big screen.
3. **Do (40s):** "Just set up a Do Not Disturb schedule for 10pm." It taps through itself while the step list fills in.
4. **Control (15s):** We ask it to do something with a **Pay / Delete** button. It stops and asks "Approve?", and we say no.
5. **Why it wins (5s):** "No app installed. Any iOS app. Runs on Holo4 at cents a task. The first phone agent on the H API."

Demo flows run in **iOS Settings / built-in apps**: no logins, captchas or network flakiness (reliability, 25%). A real third-party app is a bonus only.

## 6. Honest limits (say them if asked)

- Tethered: the phone must be on USB (screen) and paired over Bluetooth (input). It's a desk-side helper today, not in your pocket yet.
- Phone must be unlocked, with AssistiveTouch on.
- Typing is US-ASCII only (no é or emoji).
- The Mac-native HID path uses private macOS APIs and can break on an update. That's why the ESP32 path exists.
- Holo grounding on small phone UIs isn't measured yet. Test early (12:30).

## 7. After the hackathon

- **Phone-native invoke:** a tiny Shortcut or widget, so the Mac is only the bridge.
- **Remote help:** family or a support agent sees the mirror and can hand over to Tomer.
- **B2B:** companies embed it in support ("we'll show you on your own screen") instead of screenshot help docs. Pairs with Zendesk (partner).
- Multi-phone (4–5 per Mac, or ESP32 per phone; see `docs/zeptap/05`) for QA testing of mobile apps.

## 8. Open questions

- [ ] Does an H custom tool result accept an **image**, so Holo grounds on our phone frame? If not: return the frame via an "upload screenshot" path, or run on `Desktop` with the mirror window as its screen. **Test this first (11:00).**
- [ ] Do we have an **ESP32** on hand for the HID fallback?
- [ ] Which phone do we demo on? A Home-button SE is simpler (Home = Cmd+H; no swipe-up gestures).
- [ ] STT: ElevenLabs Scribe, or macOS built-in dictation?
- [ ] Back Tap → Shortcut → webhook needs the phone and Mac on the same Wi-Fi at the venue.

*(The previous Price Audit plan is in git history, commit `4f2318e`.)*
