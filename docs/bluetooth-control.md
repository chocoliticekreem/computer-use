# Driving an iPhone over Bluetooth (the Zeptap method)

The Mac pretends to be a **Bluetooth keyboard + mouse**. The iPhone pairs with it like any keyboard. From then on the Mac can tap, swipe and type on the phone, and it sees the screen over the **USB cable**, which shows up as a webcam. Nothing is installed on the phone: no signing, no developer mode.

The full reverse-engineering notes are in [`docs/zeptap/`](zeptap/); the Bluetooth part is [`01-bluetooth-hid.md`](zeptap/01-bluetooth-hid.md). This page is the short version.

```
 agent (H Agents API, custom tools)
        │  tap(x,y) / swipe / type / screenshot      x,y = 0..1 fractions of the screenshot
        ▼
 Mac app ──Bluetooth Classic HID──►  iPhone   (taps, swipes, keys)
     ▲                                  │
     └──────── USB cable: screen as a video device (AVCapture) ◄──┘
```

## 1. How the phone gets controlled

| Step | What happens | Detail |
|---|---|---|
| 1. Look like a keyboard | The Mac publishes a Bluetooth **HID service record** (SDP) with a 124-byte report descriptor: report 1 = keyboard, report 2 = **absolute** pointer (x, y 0..32767). | `IOBluetoothSDPServiceRecord.publishedServiceRecord(with:)`. Descriptor bytes in 01 §2.4. |
| 2. Advertise as a peripheral | Class of Device set to `0x002540` (peripheral / keyboard) for 180 s, and the Mac made discoverable. | `IOBluetoothHostController.setClassOfDevice(_:forTimeInterval:)`. Discoverable uses private calls (01 §4.1), re-applied every 5 s because macOS turns it off. |
| 3. Pair | On the iPhone: **Settings → Bluetooth → tap the Mac**, confirm the code. Or the Mac starts the pairing itself and auto-confirms. | `IOBluetoothDevicePair` + `replyUserConfirmation(true)`. The phone's Bluetooth address comes from USB (lockdown key `BluetoothAddress`), so the Mac knows which phone is which. |
| 4. Open the HID channels | Mac opens two L2CAP channels: **control (PSM 0x11)** and **interrupt (PSM 0x13)**. | Recent macOS owns those PSMs, so Zeptap goes through private CoreBluetooth classes (`CBClassicPeer.openL2CAPChannel`) and grabs the raw socket fds. This is the fragile bit. |
| 5. Turn on the pointer | iOS only shows a mouse pointer with **AssistiveTouch on**. Zeptap switches it on over USB (lockdown `com.apple.Accessibility` → `AssistiveTouchEnabledByiTunes = true`). | Then it checks: move pointer to two points, diff the screen pixels. |
| 6. Send input | Every action is a HID report written to the interrupt socket: `[0xA1, reportID, payload…]`. | Pointer report = buttons + x + y (0..32767) + wheel. Keyboard report = modifiers + key codes. |

## 2. Gestures (timings from the binary)

Coordinates are fractions of the screenshot (0..1) × 32767. The phone maps that straight onto its screen, so no per-model table is needed.

| Gesture | How |
|---|---|
| **tap** | move pointer there (button up), wait 250 ms so iOS registers it, button down 120 ms, button up |
| **double tap** | same, 90 ms between taps |
| **long press** | hover 250 ms, button down for N ms, up |
| **drag / swipe** | hover, press, then 125 position reports a second with ease-in-out, pause at the end (no momentum), release |
| **flick** (scroll a feed) | same but ~11 steps over ~90 ms and release straight away (momentum) |
| **back** | flick from the left edge (0.005, 0.5) to (0.45, 0.5) |
| **home / spotlight** | keyboard shortcuts: Cmd+H = Home, Cmd+Space = Spotlight. No app switcher in Zeptap 0.6.0. |
| **type text** | key reports per character, US layout only. Non-ASCII (é, emoji) is refused. |

There is no scroll wheel: all scrolling is drag or flick.

## 3. Seeing the screen

Plug the phone in by USB. After setting the CoreMediaIO flag `kCMIOHardwarePropertyAllowScreenCaptureDevices`, the iPhone appears as an `AVCaptureDevice` (same thing QuickTime uses). Zeptap keeps only the newest frame. A screenshot for the model is that frame scaled to max 1280 px, JPEG 0.8. Text finding uses Apple Vision OCR (`VNRecognizeTextRequest`, accurate). "Settled" = the screen hasn't changed for a few hundred ms. Details: [`02-screen-ocr-device.md`](zeptap/02-screen-ocr-device.md).

## 4. Using it from our agent

Zeptap.app is on this Mac and runs an MCP server at **`http://127.0.0.1:47801/mcp`** (loopback only, no auth). Its tools: `list_phones`, `screenshot`, `tap`, `double_tap`, `long_press`, `drag`, `flick`, `back`, `home`, `type_text`, `press_key`, `find_text`, `tap_text`, `open_app`, `lock`, `unlock`, `wait`, … Full list: [`03-mcp-tools.md`](zeptap/03-mcp-tools.md).

For the H Agents API, wrap these as **custom tools**: the agent asks for `tap(x, y)`, our code forwards it to the MCP server and returns the new screenshot.

## 5. Gotchas

- **AssistiveTouch must be on**, phone **unlocked**, or taps go nowhere. Zeptap hides the floating button by turning off "Always Show Menu".
- **If the phone forgets the Mac**, reconnects fail until you pair again.
- **Typing is US-ASCII only.** Set the phone's hardware keyboard layout to US.
- **Private macOS APIs** (step 4) can break on a macOS update.
- One Bluetooth radio drives several phones, but nobody has measured 6 phones swiping at once.
