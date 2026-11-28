# phoned

A macOS daemon that drives a real iPhone with nothing installed on the phone. It re-implements the Zeptap method described in [`../docs/zeptap/`](../docs/zeptap/):

- **Input:** the Mac acts as a Bluetooth Classic HID keyboard and absolute pointer. That means an SDP record with the 124-byte descriptor, Class of Device 0x002540, and L2CAP control 0x11 and interrupt 0x13 through the private `CBClassicPeer` path.
- **Output:** the iPhone screen is read over the USB cable as a CoreMediaIO screen-capture device. Vision OCR runs on the frames.
- **API:** a local JSON HTTP API on `127.0.0.1:47802`. It binds to loopback only and has no auth.

```
agent ──HTTP JSON──► phoned ──Bluetooth HID (taps, keys)──► iPhone
                        ▲                                      │
                        └──── USB: screen as capture device ◄──┘
```

## Build and run

```sh
cd phoned
./run.sh doctor     # build (release) + environment report; works with no iPhone attached
./run.sh            # build + `phoned serve`
```

Requirements: macOS 14+ and a Swift 5.9+ toolchain (built here with Swift 6.4.2, in Swift 5 language mode).

The binary embeds an Info.plist (`Support/Info.plist`, linked with `-sectcreate __TEXT __info_plist`) that carries `NSBluetoothAlwaysUsageDescription` and `NSCameraUsageDescription`.

**Permissions.** macOS grants permissions to the terminal app that launches a CLI, so give your terminal (Terminal, iTerm, Ghostty, …) these two:

- **Bluetooth:** System Settings > Privacy & Security > Bluetooth. `serve` triggers the prompt when the state is undetermined. `doctor` prints the current state.
- **Camera:** System Settings > Privacy & Security > Camera. The iPhone screen is exposed as a camera. The prompt appears on the first screenshot.

Do not sandbox it. It swizzles a CoreBluetooth class, `dlopen`s private frameworks and uses raw sockets.

## Phone setup (once per phone)

1. `./run.sh`, then `curl -s -X POST 127.0.0.1:47802/pair -d '{}'`. This makes the Mac advertise as a keyboard and pointer for 180 s: SDP record, CoD 0x002540 and discoverable, with a keep-alive every 5 s.
2. **On the iPhone, open Settings > Bluetooth** and tap this Mac's name under Other Devices. Confirm the code.
3. **Plug the iPhone in over USB**, unlock it and tap **Trust This Computer**.
4. **Turn AssistiveTouch on.** `/pair` tries this over USB lockdown (`com.apple.Accessibility` / `AssistiveTouchEnabledByiTunes = true`) for every trusted USB phone. If that fails, set it on the phone: Settings > Accessibility > Touch > AssistiveTouch. iOS only shows the pointer when AssistiveTouch is on.
5. Set the iPhone's hardware keyboard layout to **US**. Typing is US-ASCII only.
6. `curl -s -X POST 127.0.0.1:47802/list_phones -d '{}'`. Taps work when the phone shows `ready=yes`.

Keep the phone unlocked with the screen on. A locked phone sends no frames.

Once a phone has been ready, its Bluetooth address is remembered in UserDefaults (domain `phoned`, key `phonedPhones`). phoned reconnects it when it comes into range, and also on demand when a tool call targets it.

## API

Every endpoint is `POST` with a JSON body (`{}` or empty is fine) and returns JSON.

**Common response.** Action endpoints return:

```json
{"ok": true, "phone": "<id>", "text": "[iPhone] tap done; settled in 640 ms\nScreenshot 591x1280 px.",
 "width": 591, "height": 1280, "jpeg_b64": "<JPEG q0.8, longest side 1280>", "settled": true}
```

Action results always come after a settle wait. When the phone isn't on USB, the result has `text` but no `jpeg_b64`.

**Selecting a phone.** Any endpoint accepts `"phone": "<id or name>"`. Without it, the request goes to the first Bluetooth-ready phone.

**Coordinates.** Coordinates are **pixels of the last screenshot returned for that phone**. The default before any screenshot is 591x1280. They are converted to 0..1 fractions and then to ×32767 absolute HID coordinates.

**Concurrency.** Calls for the same phone are queued in FIFO order. Calls for different phones run in parallel.

**Settle time.** Pointer actions accept `settle_ms`: default 3000, clamped to 300–5000. Pass about 800 on video feeds, where the screen never settles.

| Endpoint | Body | Notes |
|---|---|---|
| `/status` | `{}` | BT power, address, SDP published, discoverable, CBClassicPeer API present, HID peers, capture devices, USB phones |
| `/list_phones` | `{}` | id, name, model, iOS version, Bluetooth / USB state, `ready` with a reason |
| `/pair` | `{}` | 180 s discoverable + SDP + CoD; AssistiveTouch on for trusted USB phones; returns instructions |
| `/screenshot` | `{}` | settles (up to 1500 ms), then a screenshot |
| `/find_text` | `{query?, exact?=false}` | OCR. Returns `lines[]` with `text`, `center [x,y]` and `box [x,y,w,h]` in screenshot pixels, sorted top to bottom. No image. |
| `/tap` | `{x, y}` | |
| `/double_tap` | `{x, y}` | |
| `/long_press` | `{x, y, ms?=800}` | `duration_ms` is also accepted |
| `/drag` | `{from_x, from_y, to_x, to_y, duration_ms?=800}` | 125 Hz ease-in-out, holds at the end so there's no momentum |
| `/flick` | `{x, y, direction}` | `up`, `down`, `left` or `right`, ±0.3 of the screen, with momentum |
| `/tap_text` | `{text, exact?=true, index?=0}` | OCR, then taps the topmost match (or `index`). Errors without tapping if there's no match. |
| `/type_text` | `{text}` | US-ASCII only. If any character is unsupported, nothing is typed and an error is returned. |
| `/press_key` | `{key, modifiers?, repeat?=1}` | `key` is `enter`, `escape`, `backspace`, `tab`, `space`, `arrow_up/down/left/right`, or one character. `modifiers` takes `command`, `shift`, `control` and `alternate`. |
| `/back` | `{}` | edge flick from (0.005, 0.5) to (0.45, 0.5) |
| `/home` | `{}` | Esc, Esc, Cmd+H. If the screen barely changed (fewer than 40 of 2048 cells), it falls back to a swipe up from the bottom. |
| `/open_app` | `{name}` | Home, then Cmd+Space, Cmd+A, Backspace, type the name, then OCR for an exact match above y 0.78 and tap it |
| `/wait` | `{ms?=1000}` | sleeps (at most 120000 ms), settles, then a screenshot |

Examples:

```sh
P=127.0.0.1:47802
curl -s -X POST $P/status -d '{}' | python3 -m json.tool
curl -s -X POST $P/list_phones -d '{}'
curl -s -X POST $P/screenshot -d '{}' | python3 -c 'import json,sys,base64; d=json.load(sys.stdin); open("shot.jpg","wb").write(base64.b64decode(d["jpeg_b64"])); print(d["text"])'
curl -s -X POST $P/find_text -d '{"query":"settings"}'
curl -s -X POST $P/tap -d '{"x":295,"y":640}' | python3 -c 'import json,sys; print(json.load(sys.stdin)["text"])'
curl -s -X POST $P/tap_text -d '{"text":"General"}'
curl -s -X POST $P/drag -d '{"from_x":295,"from_y":1000,"to_x":295,"to_y":400}'
curl -s -X POST $P/flick -d '{"x":295,"y":900,"direction":"up","settle_ms":800}'
curl -s -X POST $P/type_text -d '{"text":"hello world"}'
curl -s -X POST $P/press_key -d '{"key":"a","modifiers":["command"]}'
curl -s -X POST $P/open_app -d '{"name":"Settings"}'
curl -s -X POST $P/home -d '{}'
curl -s -X POST $P/tap -d '{"phone":"Anson iPhone","x":100,"y":200}'
```

## Layout

| File | Contents |
|---|---|
| `Sources/phoned/HID.swift` | descriptor, SDP dictionary, CoD, the CBClassicPeer swizzle and callbacks, socket dup and readers, HIDP control replies (doc 01 §3.3), sendmsg with EAGAIN retry and drop-on-EPIPE, connect (ACL, then 0x11, then 0x13), and discoverability (classicManager, then preference, then coordinator, plus keep-alive) |
| `Sources/phoned/InputEngine.swift` | US keymap; tap, double_tap, long_press, drag, flick, back, key and type with the doc 01 §5 timings |
| `Sources/phoned/Screen.swift` | CMIO opt-in, AVCaptureSession 32BGRA, 32×64 luma signature, waitForSettle, JPEG, Vision OCR and matching |
| `Sources/phoned/Device.swift` | MobileDevice.framework via dlopen: attach/detach, DeviceName, ProductType, ProductVersion, BluetoothAddress, and AssistiveTouch read/write |
| `Sources/phoned/Server.swift` | phone registry (joins USB, camera and BT), per-phone lanes, tool handlers, NWListener HTTP |
| `Sources/phoned/Main.swift` | `serve` and `doctor` |

## Verified vs untested

Verified on this Mac (macOS 27 / Darwin 27.0, BCM_4388C2 controller, no iPhone attached):

- `swift build -c release` succeeds with 0 errors and 0 warnings. The Info.plist is embedded in `__TEXT,__info_plist`.
- The HID descriptor is 124 bytes, byte-identical to doc 01 §2.4.
- `IOBluetoothSDPServiceRecord.publishedServiceRecord(with:)` accepts the dictionary and returns a handle (`0x4F491124`), and the record can be removed again.
- Every private selector exists on this macOS: `CBClassicPeer` `openL2CAPChannel:`, `setConnectL2CAPCallback:`, `setDisconnectL2CAPCallback:`, `handleL2CAPChannelOpened:`; `CBL2CAPChannel` `PSM`/`socketFD`/`peer`; `-[IOBluetoothDevice classicPeer]`; `IOBluetoothCoreBluetoothCoordinator.classicManager`; and `IOBluetoothPreferenceSetDiscoverableState`. The swizzle installs.
- `/pair`: `setClassOfDevice(0x002540, 180)` returns 0. Discoverable through the classicManager strategy is confirmed with `system_profiler` (`attrib_on`). SIGTERM turns it back off (`attrib_off`) and removes the SDP record.
- `kCMIOHardwarePropertyAllowScreenCaptureDevices = 1` returns status 0. The first call in a process loads the iOSScreenCapture/RemotePairing plugins, which took 3–5 s here. `serve` runs it off the main thread so the API answers within 250 ms of launch. Capture devices only show up after it finishes.
- `MobileDevice.framework` dlopen works, all 13 symbols resolve, and `AMDeviceNotificationSubscribe` returns 0.
- `serve` listens on 127.0.0.1:47802 only (checked with lsof). `/status`, `/list_phones`, the action endpoints (error path with no phone), unknown paths (404) and bad JSON (400) all return JSON.

Untested, because no iPhone was attached. These are the risky parts, in order:

1. **The L2CAP channel path end to end.** Unverified: that iOS opens the HID channels after pairing and the swizzled `handleL2CAPChannelOpened:` reaches our callback, and that the Mac-initiated `openL2CAPChannel:` works. The callback block signature `(channel, NSInteger error)` comes from the spec; it could not be read from the binary because no default callback is set. It is declared so that a nonzero value means error either way.
2. **Pairing.** It relies on bluetoothd's normal SSP. The broken-bond pairing-request swizzle, Mac-initiated `IOBluetoothDevicePair` and `unpairPeer:` were deliberately not built.
3. **Reported Class of Device.** `classOfDevice()` reads `0x000000` on this macOS even after `setClassOfDevice` returns 0. Whether the iPhone actually sees a keyboard CoD is unverified.
4. **Pointer behaviour.** Not yet observed: whether AssistiveTouch shows the absolute pointer and maps 0..32767 linearly. The doc 01 §4.4 pointer self-test and Always Show Menu hiding are not built.
5. **Screen capture.** Unverified: that the iPhone camera's `uniqueID` matches the lockdown UDID. If MobileDevice can't read the phone, a lone camera is paired with a lone BT peer instead. Frame flow, settle timings and OCR quality on real frames are also unverified.
6. **Lockdown.** Unverified: the reads (`BluetoothAddress` and the others) and the `AMDeviceSetValue` for AssistiveTouch. The C signatures follow the commonly used MobileDevice prototypes. Lock/unlock, diagnostics_relay, the USB reset and the stall/restart supervisor are not built.
7. **Multi-phone.** Per-phone lanes and engines exist, but none of it has been tested with more than one phone.
8. Not built: the stdio MCP bridge, `dismiss`, `lock`/`unlock` and `load_skill`, because the task's endpoint list didn't include them.
