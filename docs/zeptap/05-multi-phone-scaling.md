# 05 — Multi-phone scaling: how many iPhones can one Mac drive?

Scope: how far one Mac can drive several iPhones at once. Covers Zeptap 0.6.0's own handling, Bluetooth limits, USB and capture limits, a phones-per-Mac recommendation and a fleet sketch. Out of scope: licence enforcement, billing and keys. Docs 01–04 are not repeated here.

**Labels**
- **[C]** confirmed in code: file under `scratchpad/zeptap-decomp/` plus address.
- **[S]** sourced from the web: URL given.
- **[I]** inferred: reasoning or arithmetic, not measured.

Nothing was run on the Mac. Every number marked [I] needs the measurement plan in §6 before it is relied on.

---

## 0. Answer in brief

| | Number | Basis |
|---|---|---|
| Spec ceiling for Classic Bluetooth links from one Mac | **7** | [S] Apple |
| Apple's stated practical limit | **3–4 devices** | [S] Apple |
| Zeptap's own tested figure | **"up to five iPhones at once"** | [S] Zeptap docs |
| Zeptap's top plan | **5 iPhones** | [S] Zeptap pricing |
| **Our recommendation, built-in radio** | **4 phones per Mac safe; 5 tested stretch; never plan past 6** | [I] |
| With one ESP32 HID bridge per phone (no Mac radio) | **~10–12 per Mac**, limited by USB capture and hubs | [I], needs a soak test |

The binding limit is the Mac's single Bluetooth radio: link count, master/slave role, and airtime under bursty 125 Hz drags. USB capture comes second. Zeptap's code adds artefacts on top of these: all HID I/O and OCR on the main thread, the global lock and unlock task, and active-phone-only screen recovery. Our build should remove them. They lower the real number but are not physics.

---

## 1. Multi-phone in Zeptap's own code

### 1.1 One HID device, one SDP record, per-phone peers [C]
- **One radio identity for all phones.** `AppModel.link: ZeptapHID.ClassicHIDDevice` is a single `let` (`_meta/swift-types.txt`, AppModel layout, field `0x1003fd7dc`).
- **One SDP record for all phones.** `ClassicHIDDevice.record: IOBluetoothSDPServiceRecord?` is a single optional field. It is published once by `ZeptapHID/_shared.c` `shared__fn_10023d02c` (doc 01 §2.1). Every iPhone pairs with the same Mac BD_ADDR and sees the same "keyboard/pointer" service.
- **Per-phone link state.** `ClassicHIDDevice.peers: [String: Peer]` holds one `Peer` per BT address. Each Peer owns:
  - `fds: [UInt16: Int32]`, its own L2CAP control (0x11) and interrupt (0x13) socket pair;
  - `readers`, `isReady`, `suspended`, `lastPointer`, `lastKeyboard`, `failure`;
  - its own CBClassicPeer hook (`hooked`).

  Field layout: doc 01 §1. Channel-open path: `ClassicHIDDevice.c` `__fn_10024218c`. So the Mac runs **one ACL link plus one socket pair per phone**.
- **Connection bookkeeping is per address:** `connects: [String: Task]`, `aclWaiters`, `zeptapAddresses` and `readyAddresses`.
  - Some published UI state is single-valued: `isReady`, `peerName`, `peerSuspended`, `targetAddress`. These are left over from a one-phone design.

### 1.2 One InputEngine per phone [C]
- `AppModel.inputs: [String: InputEngine]` (swift-types, `0x1003fd848`) is filled lazily by `Zeptap/ZeptapApp.c` `ZeptapApp__fn_1001957e4`. That function:
  1. looks up `inputs[addr]`;
  2. on a miss, builds `ClassicHIDDevice.PhoneSink(weak link, addr.lowercased().replacing(":", "-"))` (`ZeptapHID/ClassicHIDDevice.c` `ClassicHIDDevice_PhoneSink__fn_1002416f8`);
  3. allocates an `InputEngine` around it (`InputEngine__helper_100258bd8`) and stores it.
- Its only caller is `ZeptapApp__helper_100113668`, the MCP phone-target resolver (string `" isn't plugged in over USB, so Zeptap can't see its screen…"`). So **every MCP phone gets its own InputEngine**, with its own glide, press and drag timing and its own live queues.
- There is a **second, older engine**, `AppModel.lazy input: InputEngine` (field `0x1003fd83c`).
  - **[C]** Its getter is `shared__fn_100046fe4`. It builds the engine with `sink = AppModel.link`, the `ClassicHIDDevice` itself, through its own `HIDReportSink` witness (`PTR_1004628b0`), not through a PhoneSink.
  - **[C]** Callers include the mirror (`PhoneCanvas__helper_100051250` paste/typing, `PhoneCanvas__fn_100051a18`) and `ZeptapApp__fn_1000eb9ec` (DebugConsole). Other references are in `Zeptap/MainWindow.c` ~9912 and ~10616, `Zeptap/ActivityItem.c` ~475 and ~1380, and `Zeptap/AppModel.c` ~6640.
  - **[I]** The roles of those other references (lock and unlock flows, the AssistiveTouch menu hider, the pointer test) come from the strings near them, not from reading the code.
  - **[I]** The device-level sink sends to the active phone (`targetAddress`).
- **The active phone can therefore receive reports from two InputEngine instances that share no lane** [C for the two engines, I for the effect]. An MCP agent and the mirror (a human) or the AssistiveTouch hider can interleave pointer reports on the same peer. The idle >15 s guard on the hider (doc 01 §4.4) reduces this but does not exclude it.

### 1.3 Report serialisation: per phone logically, global physically
- **Send path [C].** `PhoneSink.sendPointer` is `ClassicHIDDevice.c` `__fn_10024194c` (thunk `__fn_10024213c`). It:
  - weak-loads `link`;
  - normalises the address and looks up `peers[addr]`;
  - builds the report (`__helper_1002567b4`);
  - calls `ClassicHIDDevice__helper_10024b988(peer, 0x13, bytes)` **synchronously**.

  Its import list has no `swift_task_switch` and no async entry. Keyboard reports take the same path (`__fn_100241d28` via `__fn_100242140`).
- **The send can block the thread [C].** `__helper_10024b988` calls `sendmsg(fd, …, MSG_DONTWAIT)`. On `EAGAIN` (35) it calls `usleep(2000)` and retries until a deadline of `now + 0.5 s` (`Date.addingTimeInterval(0x3fe0000000000000)`). That is a **blocking sleep of up to 500 ms**.
- **Executor [C].**
  - InputEngine is MainActor-isolated: `ZeptapHID/InputEngine.c` has 149 `MainActor` references, and its gesture functions switch via `MainActor.shared`.
  - ClassicHIDDevice also hops to MainActor (31 references), and every channel reader is `DispatchSource.makeReadSource(fd, queue: .main)` (`ClassicHIDDevice.c` ~4132).
  - So **every phone's HID writes and reads run on the main thread**.
- **No global HID lock [C, by absence].** There is no mutex or queue around `peers` or `send`. Ordering between phones is whatever order their MainActor continuations resume in. Within one phone, ordering is set by that phone's InputEngine and its MCP lane (§1.4).

### 1.4 MCP lanes and the cross-phone exceptions [C, from doc 03 §1.3, re-checked]
- **Lanes.** `MCPServer.lanes: [String: AsyncLock]` keys a FIFO async mutex by phone id. Calls for different phones run side by side; calls for the same phone take turns. The instructions literal says so (`0x10041d9a0`).
- **Lock and unlock are global.**
  - `AppModel` has a single `_lockTask`, `lockedByZeptap`, `lockedUDID` and `lockedAt` (swift-types, AppModel layout).
  - `lock`/`unlock` switch the **active phone** (`shared__fn_1001949ac`).
  - The switch is refused with `"phones: not switching to … while … is being locked|unlocked"` when a lock task or `recoveringScreen` is running.
  - The MCP tool then returns `"Zeptap is busy with another iPhone right now…"` (`ZeptapApp__fn_100113c94`).
  - **Only one phone can be locked or unlocked at a time, Mac-wide.**
- **Sub-agents.** `AgentHub` allows **one sub-agent per phone** (doc 04 §10), and each sub-agent is a separate CLI process.

### 1.5 Screen streams: all USB phones stream, only the active phone is fully supervised [C]
- **Streams.** `AppModel._streams: [String: ScreenStream]`, keyed by camera id, and `_activeStreamID`.
  - Each `ScreenStream` makes its own serial queue `"com.afterlume.zeptap.screen"` (`ZeptapScreen/ScreenStream.c` ~141).
  - Its `AVCaptureVideoDataOutput` sets `alwaysDiscardsLateVideoFrames = true` (~793).
  - So frame signatures are computed per phone, off the main thread.
- **Background streams (non-active phones).**
  - `Zeptap/PhoneCanvas.c` `PhoneCanvas__fn_1001a4cc0` logs `"screen: streaming <name> alongside the active iPhone"` and starts the stream with a **1.0 s** start timeout (`ScreenStream__fn_10026e260(0x3ff0000000000000, …)`).
  - On failure, `__fn_1001a5590` logs `screen_start_background` and sets `backgroundStreamRetry[id] = now + 15 s` (`0x402e000000000000`).
  - `__fn_1001a3190` stops streams for phones that left, and restarts a background stream after **45 s** with no picture (`"… for 45 s, restarting its stream"`), tracked in `backgroundFrames`.
- **No count cap on streams [C, by absence].** No numeric limit on the number of streams or phones was found in PhoneCanvas, AppModel or the Supervisor.
- **Which phones qualify [I].** Every USB phone the app knows about appears to get a background stream. `PhoneCanvas` has an `@AppStorage _hiddenList` (swift-types, PhoneCanvas layout), and the UI offers "Hide This iPhone", so phones hidden on the canvas may be excluded. The filter in `__fn_1001a3190` was not decoded.
- **The Supervisor is mostly single-phone** (swift-types `Zeptap.Supervisor`):
  - single-valued `startFailures`, `lastFrames`, `lastFrameChange`, `restartsWhileAwake`, `awakeWithoutPictureSince` and `activeUDID`;
  - the 3 s screen-off detection, the 6 s restart and the USB-reset ladder (doc 02 §3) run **only for the active phone**;
  - `lastUSBReset` is a **single Date**, so the "at most once per 60 s" USB reset is Mac-wide, not per phone;
  - other phones only get per-phone **Bluetooth reconnect backoff**, `otherLinks: [String: (failures, next)]`.
- **Shared capture toggle.** `"supervisor: resetting screen-capture devices"` (`ZeptapApp__fn_10020a74c`) toggles `kCMIOHardwarePropertyAllowScreenCaptureDevices` (doc 02 §2.1). [I] That property is process-global CoreMediaIO state, so the reset drops **every** phone's stream, not only the active one.

### 1.6 OCR and JPEG run on the main thread [C]
- `ToolRunner` is MainActor-isolated: `ZeptapMCP/ToolRunner.c` has 54 `MainActor.shared` references and no `Task.detached` or `swift_task_create`. Its entry is `ToolRunner__helper_1002851b4`.
- **OCR is synchronous.** It runs through `ToolRunner__helper_10028c0d8` (called from `find_text`/`tap_text`/`ocr` continuations, `ToolRunner.c` lines 3282, 3761, 7525, 7702) into `ZeptapScreen/_shared.c` `shared__fn_1002721b4`. That function calls `-[VNImageRequestHandler performRequests:error:]`, which is synchronous, at `.accurate` on the **full-resolution** frame.
- **JPEG encoding is synchronous too:** `ScreenStream__fn_1002706d0` uses `CGImageDestination*`.
- The cost of `.accurate` OCR is not measured here. Apple's 2019 figure was about 2.0 s per image for accurate against 0.25 s for fast, on unspecified hardware [S] (WWDC19 session 234 slides: https://devstreaming-cdn.apple.com/videos/wwdc/2019/234rye7511ohnx5dmvl/234/234_text_recognition_in_vision_framework.pdf?dl=1). [I] On M-series with a ~1170×2532 frame, expect a few hundred ms.

### 1.7 What actually happens when two agents tap two phones at the same moment
1. **Lanes.** The two MCP calls take different lanes, so neither waits for the other [C §1.4].
2. **Engines.** Each resolves its own `InputEngine` via `inputs[addr]` [C §1.2].
3. **Interleaving.** Each tap is `send(hover) → sleep 250 ms → send(down) → sleep 120 ms → send(up) → sleep 50 ms`. The sleeps are `Task.sleep` on the MainActor, so the two taps interleave report by report on the main thread [C doc 01 §5.3, §1.3].
4. **Sockets.** Each report goes to its own peer's interrupt socket. There is no cross-phone lock, so the reports are independent at the app level [C].
5. **Radio.** bluetoothd and the controller put both phones' ACL packets on one radio [I]. A tap has 3 reports over ~420 ms, so two taps cost a few slots in total and nothing visible happens.
6. **Where it goes wrong: anything that blocks the main thread** [C mechanism, I magnitude]. Examples:
   - phone B's agent runs `find_text` or `tap_text`, which does synchronous `.accurate` OCR;
   - a JPEG encode;
   - an `EAGAIN` back-off of up to 500 ms on any peer.

   Then phone A's next report is late by that long. Effects by gesture:
   - **Taps** just stretch (press 120 ms → longer). Above ~500 ms, iOS can read that as a long press.
   - **Drags** (8 ms steps) freeze mid-gesture. The content still ends at the right place, but timing-sensitive scrolls change.
   - **Flicks** (11 steps over ~90 ms, then immediate release to get momentum) lose their velocity. The result is a slow drag with no fling, or a stalled scroll.
7. **Lock and unlock** on two phones at once: the second gets "busy with another iPhone" [C §1.4].

### 1.8 Licence-side phone counts (commercial, not technical) [C strings / S]
- **Strings [C].**
  - `"iPhones per license"` (`Zeptap/LicensePage.c` `LicensePage__helper_1001b638c`) and `"Macs per license"` (`LicensePage__helper_1001b893c`) are row labels with SF Symbols `iphone` / `laptopcomputer` (`LicensePage.c` ~4979, ~6976).
  - The iPhone count comes from the licence server: `Zeptap.PhoneState { limit: Int, removals_left: Int, phones: [Phone] }` (swift-types). `"license: iPhone limit reached"` is in `License__helper_10010afc8`.
  - The Mac cap appears only as server text: `"This key is already active on 3 Macs…"` (`strings_xrefs.tsv` `0x100416310`).
  - `Billing.Addon.extraPhone` exists.
- **Pricing [S]** (https://zeptap.com/pricing): Monthly and Lifetime cover "1 iPhone, up to 3 Macs". Lifetime Plus covers "up to 5 iPhones at the same time, up to 3 Macs".
- **What this means for us.** The count is enforced by the licence server, not by any technical cap in the HID or capture code [C, by absence]. Our white-label build doesn't inherit it.

---

## 2. Bluetooth limits

### 2.1 Link count
- **Spec and Apple [S].** Apple: "the maximum number of Bluetooth devices that can be connected to your Mac at one time is seven", and "three to four devices is a practical limit, depending on the types of devices being used". Source: Apple Support 101205, https://support.apple.com/en-ie/101205 (archived article).
- **Why seven.** A piconet master addresses at most 7 active slaves with the 3-bit AM_ADDR. This is standard Bluetooth baseband; it appeared in patent text surfaced by search, but no specific source was fetched, so treat it as [I/background].
- **Zeptap's own figure [S].** "has run reliably with up to five iPhones at once … Results vary with the Mac, the iPhones, their OS versions and other connected accessories". Zeptap also tells users to disconnect AirPods, speakers, game controllers and spare keyboards because they "share the Mac's Bluetooth radio". Source: https://zeptap.com/docs/reference/troubleshooting.
- **The limit counts the whole Mac [I].** Every other BT accessory on the node (Magic Keyboard, AirPods) uses one of the slots. Fleet nodes should run with **no other BT accessories**.

### 2.2 Role: the "7" only holds if the Mac is master of every link [I]
- **Who should be master.** The Mac opens the ACL itself (`openConnection`, doc 01 §4.3), so it starts as master. A phone that reconnects on its own (`HIDReconnectInitiate = true`) is master of that link.
- **Role switches.** iOS may request a role switch, since an iPhone often already masters a piconet for AirPods or a Watch.
- **Scatternet cost.** Wherever the Mac is a **slave**, it sits in several piconets at once. It then has to time-share its radio between masters' schedules. Controller support for being a slave in several piconets is chipset-specific and often lower than 7.
- **Zeptap doesn't manage this [C].**
  - No sniff, link-policy or role-switch selectors appear in `_meta/objc_selectors.txt` / `externals.tsv`. A bare `role` selector name exists, but it is not among the `objc_msgSend` stubs, so ZeptapHID does not call it.
  - The `connect` event's `role` property is built at `ZeptapHID/ClassicHIDDevice.c` ~5840 with the values `"active"` or `"other"`. That is the app's active-phone flag, **not** the baseband role.
  - Zeptap leaves both role and sniff to bluetoothd and iOS.
- **No public source** gives the role or sniff behaviour of the Apple-silicon controller against iOS HID hosts.
- **Measurement.** Capture HCI with PacketLogger on the node while connecting 1→7 phones, then count `Role Change` and `Mode Change` (sniff) events per link.

### 2.3 Airtime at our report rates [I, arithmetic from sourced packet sizes]
- **Report size.** A pointer report is 11 bytes (`A1 02` + 9). With the 4-byte L2CAP header that is a 15-byte ACL payload; a keyboard report is 14 bytes.
- **One slot each.** Both fit a single-slot packet: DM1 carries ≤17 user bytes and DH1 ≤27; 2-DH1 is 0–54 B. One slot is 625 µs, so the radio has 1,600 slots per second.
  - Sources: https://www.silextechnology.com/unwired/basics-of-asynchronous-connection-less-acl-bluetooth-communication-protocol, https://ece.uwaterloo.ca/~snaik/750/bt.pdf, https://www.mathworks.com/help/bluetooth/ref/bluetoothpacketduration.html (its DH1 row looks wrong; use the others).
- **Cost per report.** Each report is a master→slave packet plus a return slot, so ≈ **2 slots = 1.25 ms of airtime**.
- **Bandwidth is not the constraint.** A 125 Hz drag is 125 × 11 B ≈ 1.4 kB/s ≈ 11 kbit/s per phone, which is negligible. **Slots and scheduling are the constraint.**
- **Drags.** One phone dragging at 125 Hz uses 250 slots/s, about **16% of the radio**. N phones dragging *simultaneously* use about 16% × N. The table below assumes the **Mac is master of one piconet** holding all the phones. That is the best case, and §2.2 says it is unknown.

  **If the Mac is a slave** in some phones' piconets, it can only transmit when each master polls it. It also loses slots switching between piconets. Saturation then comes earlier than the table shows, and per-phone throughput is bounded by the phone's poll and sniff schedule. The node "radio budget" in §5.3 (2–3 concurrent drags) depends on which case holds, so measure it (§6).

  | Phones dragging at the same time | Airtime used | Notes |
  |---|---|---|
  | 3 | ~47% | |
  | 5 | ~78% | before retransmissions and Wi-Fi coexistence |
  | 6–7 | saturated | Socket fills → `EAGAIN` → Zeptap's 2 ms back-off on the main thread (§1.3) → every phone stalls |

- **Taps** (3 reports over ~420 ms) and **typing** (~2 reports per 100 ms per character at 50 ms gaps) are light: ≈7 reports/s ≈ 1% airtime per phone.
- **Agent duty cycle.** An LLM-driven phone spends most of its time waiting for the model (seconds per step), so *average* load is small. **The risk is coincident drags and flicks**, which a node-level gesture budget can prevent (§5).

### 2.4 Latency from interleaving and sniff [I, sniff values S]
- **Interleaving cost.** At most ~1.25 ms per other phone with a packet queued in the same scheduling window. Even with 6 others, that is under ~8 ms, about one drag step. This is acceptable.
- **Sniff mode is the bigger factor.**
  - HID hosts commonly put idle links into sniff, at intervals reported around 12.5–50 ms. These figures came from patent text in search summaries and were not fetched or tied to a specific patent, so treat them as [I]. iOS's actual sniff parameters are unknown.
  - In sniff, the first report after idle waits up to one sniff interval, and a 125 Hz stream can't be carried at all until the link leaves sniff.
  - [I] A tap's first report is the 250 ms hover, which hides that wake-up. Drags start after hover + `holdFirstMs`, so they are also mostly covered.
  - **Flick** is the most exposed gesture: 30 ms hold, then 90 ms of steps.
- **2.4 GHz coexistence.** Bluetooth shares the 2.4 GHz band with Wi-Fi [S] (Apple 101205 above). [I] Fleet nodes should use **Ethernet with 2.4 GHz Wi-Fi off**, or 5/6 GHz Wi-Fi only.

### 2.5 Does the private CBClassicPeer path hold up with several peers? [C structure / I behaviour]
- **Structurally yes.** The swizzle of `-[CBClassicPeer handleL2CAPChannelOpened:]` is installed once, and Zeptap's callbacks are set **per peer object**. The callback finds the phone with `peers[normalize(channel.peer.addressString)]`. Each channel's raw `socketFD` is `dup`'d per peer (doc 01 §3.1–3.2). Nothing in the path assumes a single peer.
- **Known weak spots:**
  - unknown-phone channels are dropped (`"channel open from an unknown phone"`);
  - Bluetooth power-cycle recovery drops **all** peers and re-hooks them (`__fn_10024b6d0`), so one BT reset costs every phone its link;
  - discoverable and pairing mode (180 s CoD change, discoverable keep-alive) is Mac-wide. Pairing a new phone while others run changes the Mac's Class of Device for everyone [I: harmless for bonded phones].
- **Not known.** No public data exists on bluetoothd's behaviour with 5–7 sockets handed out through this private path.
- **Zeptap's field figure.** "Reliable up to five" [S, Zeptap troubleshooting] is the best available evidence that it works to 5 on their test Macs.

---

## 3. USB and screen-capture limits

### 3.1 What crosses the cable [S]
- **The phone encodes the video.** Screen mirroring over USB uses a hidden USB configuration (subclass `0x2A`, four bulk endpoints). The phone sends **H.264**: "CMSampleBuffer with h264 Video Data", with SPS/PPS in NALUs. Source: quicktime_video_hack technical docs, https://github.com/danielpaulus/quicktime_video_hack/blob/main/doc/technical_documentation.md.
- **Parallel devices work.** The same project reports "16 hours straight on parallel devices" (https://github.com/danielpaulus/quicktime_video_hack).
- [I] The stream is **phone-encoded H.264 at a few Mbit/s**, not raw pixels. Even Lightning iPhones (USB 2.0, 480 Mbit/s) have plenty of headroom, and a USB 2 hub's shared 480 Mbit/s carries several phones.
- **Real-world reports [S] show flakiness, not a hard cap.** An OBS user got 2 iOS screens on M1 and Intel MacBook Airs, but they were "flaky" and feeds swapped after disconnects; "If either device is connected by itself, everything works great!" Hubs and cables made no difference. Source: https://obsproject.com/forum/threads/2-ios-screens-in-obs-at-same-time-not-as-webcams.126428/post-470617.
- **Mac USB topology [S, from search summary, not fetched].** Apple-silicon Macs have one bus per Thunderbolt port (https://eclecticlight.co/2023/02/28/getting-best-performance-from-thunderbolt-on-apple-silicon-macs-a-practical-guide/).
- [I] The practical limits are power per port and port count, not the USB 127-device ceiling.

### 3.2 Mac-side cost per stream [I]
- **Decode.** CoreMediaIO decodes the H.264 to the **32BGRA** frames Zeptap asks for. Zeptap sets **no preset, format or frame rate** [C doc 02 §2.4], so it gets the device default, roughly native resolution at 30–60 fps.
- **Memory traffic.** One 1170×2532 BGRA frame is ≈ 11.9 MB. At 60 fps that is ≈ **710 MB/s per phone** of decoded frames; 10 phones are ~7 GB/s. M-series unified memory copes, but it is real load and power for frames that are almost all discarded.
- **Decoder throughput.** The media engine handles many concurrent H.264 decodes; not measured here.
- **Signature cost.** The 2,048-sample signature per frame is cheap and runs on per-phone queues [C §1.5].
- **CPU hotspots are per request, not per frame:**
  - `.accurate` OCR on full-res frames (hundreds of ms each, on the main thread in Zeptap);
  - JPEG encodes at 1280 px.
  - With 10 agents each calling OCR every few seconds, that is several cores of Vision work. Move it off the main thread, use a ROI or a downscaled frame, and cap concurrent OCR per node.
- **Power and heat.**
  - Each phone keeps its screen on and streaming, so it needs ≥1.5–2 A of charge. Use powered hubs with per-port power, not bus-powered hubs.
  - [I] Batteries held at 100% with the screen always on degrade quickly. Use iOS's 80% charge limit where the model supports it.

### 3.3 Limits in Zeptap's code [C, §1.5]
- **Streams are not limited to the active phone.** Every USB phone streams in the background.
- **Recovery is limited to the active phone.** Background phones only get a 45 s no-picture restart and a 15 s start-retry. There is no USB reset for them, and the USB-reset throttle is global.
- **The capture-device reset is shared.** It drops every stream (§1.5).
- **Upshot.** In a fleet, a background phone that stalls stays blind for ≥45 s, and its agent sees "no screen frame". Our build needs **per-phone supervision**.

---

## 4. Can a second Bluetooth controller help on macOS?

- **Not as a second controller for the OS stack [S].** macOS picks **one** host controller. The `nvram bluetoothHostControllerSwitchBehavior` setting decides whether a USB dongle *replaces* the built-in one:
  - `always`: Hideez guide, https://dongle.hideez.com/how-to-use-hideez-bluetooth-dongle-on-macos/manual-set-up-dongle-via-command-in-the-terminal/sonoma. Its fallback text describes switching back to the internal adapter, not using both.
  - `never`: Bumble macOS page, https://google.github.io/bumble/platforms/macos.html.
  - Vendor support on Apple silicon is spotty (https://community.startech.com/t/av53c1-usb-bluetooth-external-antenna-100-m-class-1-on-a-macos-15-5-macbook-m2/1727).

  [I] A dongle therefore doesn't add capacity to the IOBluetooth/CBClassicPeer path. At best it swaps in a better radio.
- **User-space stacks over libusb: possible, but unproven for this use [S/I].**
  - Bumble can claim dongles over libusb on macOS once macOS is told not to use them (`…SwitchBehavior=never`). It can address several dongles by index, VID:PID#n or serial (https://google.github.io/bumble/transports/usb.html). macOS USB HCI support is labelled **experimental**.
  - Burble (Rust) detaches the OS driver automatically but is LE-only in scope (https://github.com/mxk/burble).
  - [I] N dongles × Bumble with a Classic HID-device profile per dongle would give N independent piconets per Mac. However, Classic HID-device support in Bumble is unverified, it is a full rewrite of doc 01's layer, and it is a research project.
- **BLE HID (HOGP) from the Mac: unverified.** It is commonly reported that CoreBluetooth peripherals can't publish the HID service 0x1812, but this wasn't researched here. A BLE dongle under Bumble could in principle do HOGP.
- **Recommended alternative: one ESP32 per phone as the HID device [S/I].**
  - The **original ESP32** supports BR/EDR. The S3, C3, C6 and H2 do not (Espressif docs, https://docs.espressif.com/projects/esp-idf/en/latest/esp32/api-guides/classic-bt/overview.html; summary of the BR/EDR table at https://docs.espressif.com/projects/esp-idf/en/stable/esp32/api-guides/bt-architecture/overview.html).
  - Espressif publishes a Classic BT HID mouse-device example, in which an ESP32 is the Bluetooth controller. That example is the ESP-Hosted variant, with an ESP32-P4 host and an ESP32 co-processor (https://components.espressif.com/components/espressif/esp_hosted/versions/2.12.8/examples/host_bluedroid_bt_hid_mouse_device). [I] A standalone ESP-IDF Bluedroid HID-device build on a single ESP32 should work too, but that wasn't fetched.
  - [I] Load it with doc 01's 124-byte descriptor (absolute pointer + keyboard) and SDP attributes. Drive it from the Mac over USB-serial with a tiny "send report bytes" protocol. Keep InputEngine timing on the Mac, or better, move gesture timing onto the ESP32 so host jitter can't stretch flicks.
  - **What it gains:**
    - each phone gets its own radio and piconet, so the 7-link, role and airtime limits of §2 disappear;
    - no private CoreBluetooth APIs, swizzles or discoverable hacks;
    - pairing becomes a per-board operation;
    - cost is about $5–10 per phone.
  - **What it costs:**
    - one more USB device per phone (the hub/port budget doubles);
    - firmware to maintain;
    - many 2.4 GHz radios in one rack; adaptive frequency hopping copes, but density should be tested.

---

## 5. Recommendation and fleet design

### 5.1 Phones per Mac
1. **Built-in radio (our rebuild of doc 01's path): plan for 4 phones per Mac.** Allow 5 once the soak test in §6 passes on the target Mac and iOS versions. Never plan for more than 6.
   - **Why:** 7 is the spec ceiling [S]; Apple says 3–4 is practical [S]; Zeptap reports 5 as reliable in its own setup [S]; 4 leaves airtime headroom for coincident drags (§2.3) and one slot spare for role and scatternet surprises (§2.2).
   - **Node hygiene:** no other BT accessories on the node, 2.4 GHz Wi-Fi off (Ethernet), Mac mini class hardware, powered USB hub.
2. **ESP32 HID bridges: aim for ~10–12 phones per Mac** [I]. The limit then becomes USB ports and powered-hub capacity (2 devices per phone), H.264 decode and BGRA memory traffic, and OCR CPU.
   - Cut capture cost: set `activeVideoMinFrameDuration` to ~10–15 fps; ask for a 420 YpCbCr format or downscale early; run OCR off-main with a concurrency cap.
   - Validate with the same soak test before going above 8.
3. **Beyond that, add Macs.** A base Mac mini is cheap compared with engineering the radio limits away, and every node is an independent failure domain.

### 5.2 Zeptap artefacts our build must remove (they lower N, not physics)
| Zeptap behaviour | Fix in our build |
|---|---|
| HID send + `usleep` back-off on the main thread (§1.3) | One serial queue or actor **per phone** for HID I/O. Never sleep on a shared executor. |
| OCR and JPEG synchronous on MainActor (§1.6) | Detached tasks or a bounded OCR worker pool. Use a ROI or downscaled frame. |
| Two InputEngines can drive the active phone (§1.2) | Exactly one engine per phone. Mirror, maintenance (AT-menu hider) and agents all go through that phone's lane. |
| Global lock/unlock task and active-phone switching (§1.4) | Per-phone lock/unlock state machine. No "active phone" in the server. |
| Active-only screen supervision; global USB-reset throttle; global capture reset (§1.5) | Per-phone supervisor, per-phone USB-reset throttle. Use the global CMIO toggle only as a node-level last resort, and announce it. |
| Default capture format (native res, max fps, BGRA) | Fixed lower fps and a cheaper pixel format. |
| BT power-cycle recovery drops every phone (§2.5) | Keep it, but surface it as a node event so the scheduler re-queues work. |

### 5.3 Fleet sketch: central scheduler + Mac nodes

```
                 ┌──────────────────────────── Central (Go backend on the VM) ───────────────────────────┐
                 │ Scheduler: cron/recurring jobs → runs; per-phone leases; retries; quotas              │
                 │ Registry: nodes, phones (udid, bt_addr, accounts), capability + health                 │
                 │ Store: ClickHouse (jobs, runs, steps, node/phone health events, gesture budget stats)  │
                 │ API: Go HTTP endpoints (no Supabase RPCs)                                              │
                 └───────────────▲───────────────────────────────▲──────────────────────────────────────┘
                   heartbeat + phone state (5 s)        lease/assign, cancel, results
                 ┌───────────────┴──────────┐        ┌──────────┴───────────────┐
                 │ Mac node A (≤4–5 phones)  │  ...  │ Mac node K               │
                 │ node-agent (Swift daemon) │       │                          │
                 │  ├ per-phone actor: HID   │       │                          │
                 │  │   lane + capture + OCR │       │                          │
                 │  ├ MCP server, ?phone= pin│       │                          │
                 │  ├ radio budget (tokens)  │       │                          │
                 │  └ agent runner pool      │       │                          │
                 └──────────────────────────┘        └──────────────────────────┘
```

- **Phones are pinned to nodes.** A phone is physically on one Mac's USB and paired with that Mac's radio, or with its ESP32. The scheduler never moves a job to another node; it can only wait for the phone. The registry records `phone → node`.
- **Pull model.** Each node-agent polls `GET /fleet/assignments?node=…` (or holds a long-poll) and pushes heartbeats with each phone's state: `usb`, `bt_ready`, `screen` (streaming, off, stuck), `locked`, `lane_busy`, `queue_depth`. Nodes behind NAT need no inbound ports.
- **Leases.** The scheduler grants a **per-phone lease** with a TTL (for example 2× the job's max duration), and the node renews it while the run is alive. A missed heartbeat expires the lease, and the run becomes `lost` → retry policy. This is the cross-node equivalent of Zeptap's per-phone lane.
- **Recurring jobs.** Job definitions hold `{cron, phone or phone-selector, account, task/skill, max_duration, retry}`. The scheduler expands them into runs with **jittered start times**, so 5 phones on one node don't all start a scroll-heavy warm-up in the same second.
- **Node radio budget** (built-in-radio nodes only). The node-agent holds a token bucket of "concurrent high-rate gestures", for example 2–3 drags or flicks in flight per radio. Taps and typing don't need tokens. The scheduler also caps *concurrent runs* per node at the phone count, with an optional lower cap per job type.
- **Agent execution.** The node runs the agent loop (CLI runtime, as in doc 04) against its local MCP endpoint pinned with `?phone=`. Each run streams step events and screenshot references back. Results and step logs go to ClickHouse through the Go API.
- **Failure handling.** Node events such as `bt_power_cycle`, `capture_reset` and `phone_forgot` mark the affected phones unhealthy. The scheduler pauses their leases and re-queues after recovery. Bond-broken phones need a human, so raise an alert.
- **Maintenance windows.** A node-level drain flag stops new leases, for OS updates, re-pairing and battery checks.

---

## 6. Measurement plan to turn [I] into numbers (not run)

Run on one dedicated node (Mac mini, no other BT accessories, Ethernet), not on the owner's Mac.

1. **Link soak.** Pair 1→7 phones. For each N, run a 2-hour script per phone: taps, typing, and drags/flicks at random 5–30 s gaps. Record:
   - links dropped per hour (`link_down` reasons);
   - `EAGAIN` count and total back-off time;
   - HCI `Role Change` and `Mode Change` events (PacketLogger).
2. **Worst case.** At each N, fire synchronised 800 ms drags on all phones. Record the measured gesture duration (first to last report send time) and the on-screen scroll distance against a single-phone baseline.
3. **Latency.** Send a pointer move and timestamp the first frame where the cursor moves, using the capture signature. Run idle (sniff wake) and busy.
4. **Capture.** Stream N = 4, 8, 12 phones and record CPU, memory bandwidth (powermetrics), dropped frames and stall restarts per hour. Repeat at native fps and at 10 fps.
5. **OCR.** Time `.accurate` OCR at full resolution against 1280 px on the target chip, warm, with 1 and 4 in parallel.

The pass criterion for "N is safe": no link drops beyond the single-phone baseline, drag duration within +10%, and no stall restarts over 2 hours.

---

## Sources
- Apple Support 101205, Bluetooth mouse/keyboard/trackpad with your Mac: https://support.apple.com/en-ie/101205
- Zeptap pricing: https://zeptap.com/pricing
- Zeptap troubleshooting: https://zeptap.com/docs/reference/troubleshooting
- ACL packet types: https://www.silextechnology.com/unwired/basics-of-asynchronous-connection-less-acl-bluetooth-communication-protocol ; https://ece.uwaterloo.ca/~snaik/750/bt.pdf ; https://www.mathworks.com/help/bluetooth/ref/bluetoothpacketduration.html
- quicktime_video_hack: https://github.com/danielpaulus/quicktime_video_hack and its doc/technical_documentation.md
- OBS forum, two iOS screens: https://obsproject.com/forum/threads/2-ios-screens-in-obs-at-same-time-not-as-webcams.126428/post-470617
- Thunderbolt buses on Apple silicon: https://eclecticlight.co/2023/02/28/getting-best-performance-from-thunderbolt-on-apple-silicon-macs-a-practical-guide/
- Dongle switching: https://dongle.hideez.com/how-to-use-hideez-bluetooth-dongle-on-macos/manual-set-up-dongle-via-command-in-the-terminal/sonoma ; https://google.github.io/bumble/platforms/macos.html ; https://google.github.io/bumble/transports/usb.html ; https://github.com/mxk/burble ; https://community.startech.com/t/av53c1-usb-bluetooth-external-antenna-100-m-class-1-on-a-macos-15-5-macbook-m2/1727
- ESP32 Classic BT: https://docs.espressif.com/projects/esp-idf/en/latest/esp32/api-guides/classic-bt/overview.html ; https://components.espressif.com/components/espressif/esp_hosted/versions/2.12.8/examples/host_bluedroid_bt_hid_mouse_device
- Vision OCR speed (WWDC19 session 234): https://devstreaming-cdn.apple.com/videos/wwdc/2019/234rye7511ohnx5dmvl/234/234_text_recognition_in_vision_framework.pdf?dl=1
