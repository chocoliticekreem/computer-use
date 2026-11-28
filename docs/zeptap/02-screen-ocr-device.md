# Zeptap 0.6.0: screen capture, OCR and device modelling (ZeptapScreen and ZeptapDevice)

This doc is analysis only. It is based on the Ghidra pseudo-C in `zeptap-decomp/`, `_meta/`, `/Applications/Zeptap.app/Contents/Resources/DeviceAssets`, the bundle's entitlements and Info.plist, the macOS SDK headers, and `otool` disassembly used to resolve the thunks.

Labels used throughout:
- **[C]** confirmed: read directly from a framework call, a constant or a string in the cited function.
- **[I]** inferred: the evidence points this way, but some of it is indirect.

Each function is cited as `file : address`. The function names are reconstructed and the binary is stripped, so the address is the stable reference.

---

## 0. Summary

| Question | Answer |
|---|---|
| How the screen reaches the Mac | Set the CoreMediaIO property `kCMIOHardwarePropertyAllowScreenCaptureDevices` (`'yes '`) to 1. The USB iPhone then appears as an `AVCaptureDevice` of type `.external` with media type **muxed**. Zeptap opens it with a plain `AVCaptureSession` and an `AVCaptureVideoDataOutput` producing **32BGRA**. It does not set a session preset, format or frame rate. **[C]** |
| Which frame is used | Only the newest `CVPixelBuffer`, held under an `NSLock`. Screenshots are built from it on demand. **[C]** |
| Change detection | Each frame gets a 2,048-byte luma signature (a 32×64 grid). A frame counts as changed when more than 3 cells differ by more than 12. That updates `lastChange`. "Settled" means no change for `quietMs`. **[C]** |
| Image sent to the model | The latest frame downscaled so its longest side is at most **1280 px**, encoded as **JPEG at quality 0.8**, base64 in an MCP `image` block (`image/jpeg`). It carries **no annotation**: no grid, marks or boxes. **[C]** |
| OCR | `VNRecognizeTextRequest` at level `.accurate` (0), `usesLanguageCorrection = false`. Languages, ROI, revision and minimum text height are not set. It runs on the **full-resolution** frame and keeps top-1 candidates. **[C]** |
| tap_text matching | Fold case and diacritics, change `’` to `'`, trim whitespace, then test **equality** (default for `tap_text`) or **substring** (default for `find_text`). Results are sorted top to bottom, `index` picks one (default 0, the topmost), and the tap lands at the box centre as a fraction. There is **no fuzzy matching**. **[C]** |
| Coordinate mapping | Screenshot pixel ÷ last screenshot size gives a 0–1 fraction. The fraction × **32767** is sent as the HID absolute pointer. No per-device geometry is involved. **[C]** |
| DeviceAssets | UI artwork only: frame PNG, rear PNGs and screen-mask PNG, plus `manifest.json` (ProductType → slug, colours and a screen rect within the frame). They are **not** used for tap mapping. A second UI path loads the macOS system device icon via `UTType(tag: productType, tagClass: "com.apple.device-model-code")`. **[C]** for the data; **[I]** that nothing else uses them. |
| Device model detection | Through MobileDevice.framework (lockdown), loaded with `dlopen`: `AMDeviceCopyValue` reads `ProductType`, `DeviceEnclosureColor`, `DeviceName`, `ProductVersion`, `BluetoothAddress` and `PasswordProtected`. The camera's `modelID` is only logged. **[C]** |
| IOUSBHost | Used **only to reset the iPhone's USB connection** (`IOUSBHostDevice` with the Seize option, then `resetWithError:`) when the picture won't come back. USB detection and trust pairing go through MobileDevice, not IOUSBHost. **[C]** |

---

## 1. Architecture

```
            ┌──────────── Mac ─────────────────────────────────────────────┐
 iPhone ─USB─► CoreMediaIO DAL "screen capture device" (needs 'yes '=1)      │
            │      │                                                       │
            │      ▼ AVCaptureDevice (.external, AVMediaTypeMuxed)          │
            │  ZeptapScreen.ScreenStream  (one per phone, keyed by camera ID)│
            │   ├ AVCaptureSession ─ AVCaptureDeviceInput                   │
            │   │   ├ AVCaptureVideoDataOutput (32BGRA, drop late) ──► delegate on
            │   │   │      queue "com.afterlume.zeptap.screen"              │
            │   │   │      → signature(32×64 luma) → lastChange             │
            │   │   │      → latest = CVPixelBuffer, frameCount++           │
            │   │   │      → onFrame(pixelBuffer) (UI / recorder)           │
            │   │   ├ AVCaptureAudioPreviewOutput (Mac speakers)           │
            │   │   └ AVCaptureAudioDataOutput (recorder audio)            │
            │   ├ AVCaptureVideoPreviewLayer (live mirror in UI)            │
            │   ├ jpeg(maxSide:quality:) / png(path) / cgImage(full res)    │
            │   └ waitForSettle(minMs:quietMs:maxMs:)                       │
            │  ZeptapScreen.TextRecognizer (static) → [TextHit]             │
            │  ZeptapDevice.DeviceMonitor + MDDevice (MobileDevice.framework)│
            │   ├ attach/detach notifications (USB interface only)          │
            │   ├ LockdownDevice {udid, isTrusted, name, productType, …}    │
            │   ├ lock state poll every 1.5 s ("PasswordProtected")         │
            │   ├ lockScreen = diagnostics_relay {Request: Sleep}           │
            │   ├ setAssistiveTouch (com.apple.Accessibility domain)        │
            │   └ pair request (AMDevicePair → "Trust This Computer?")      │
            │  USB reset (IOUSBHostDevice.reset) – picture recovery         │
            │  Supervisor (Zeptap module): 2 s tick + 0.3 s frame tick +    │
            │   AVCaptureDeviceWasConnected/Disconnected + NSWorkspaceDidWake│
            └──────────────────────────────────────────────────────────────┘
```

Type layouts come from `_meta/swift-types.txt`. **[C]**

```swift
class ScreenStream: NSObject {          // AVCapture{Video,Audio}DataOutputSampleBufferDelegate
  let session: AVCaptureSession
  let queue: DispatchQueue              // "com.afterlume.zeptap.screen"
  let lock: NSLock
  let ciContext: CIContext
  var latest: CVPixelBuffer?
  var frameCount: Int
  var lastSignature: [UInt8]
  var lastChange: Double                // CACurrentMediaTime()
  var deviceName: String?; var deviceID: String?
  let audioPreview: AVCaptureAudioPreviewOutput
  let audioOutput: AVCaptureAudioDataOutput
  var audioFormat: CMFormatDescription?
  var recorder: ScreenRecorder?
  var onFrame: ((CVPixelBuffer) -> Void)?
  var device: AVCaptureDevice?
  let previewLayer: AVCaptureVideoPreviewLayer
  enum StartError { case configuration(String), cameraPermissionDenied, noDevice }
}
struct TextHit { let text: String; let box: CGRect /* normalized, top-left origin */; let confidence: Float }
enum TextRecognizer {}                  // static funcs only
struct LockdownDevice { let udid: String; var isTrusted: Bool; var name, productType, osVersion,
  bluetoothAddress: String?; var assistiveTouchOn: Bool?; var enclosureColor: String?; var isLocked: Bool? }
class DeviceMonitor: ObservableObject { @Published var devices: [LockdownDevice]
  @Published var assistiveTouchTurnedOnByZeptap: Set<String>; var handles: [String: MDDevice]
  var notification: UnsafeMutableRawPointer?; let queue /* "zeptap.lockdown" */; var lockPoll: Task<Void,Never>? }
class MDDevice { let raw: UnsafeMutableRawPointer }   // AMDeviceRef
enum USBReset {}   // the file named USBReset.c is mostly mis-attributed PostHog code; the real reset is in MDDevice.c
```

`ZeptapScreen/TextRecognizer.c` is mostly **mis-attributed MCP HTTP parsing code**, such as `Content-Length` handling. The real Vision code is `ZeptapScreen/_shared.c : 0x1002721b4`. The OCR post-processing (`find`) is `ZeptapScreen/ScreenStream.c : 0x10027270c`. **[C]**

`AppModel` holds `streams: [String: ScreenStream]` (keyed by camera uniqueID), `activeStreamID`, `streamIDs: [String: String]` (UDID ↔ camera), `noScreen` (a dummy stream), `screenCaptureAllowed`, `backgroundStreamRetry`, `backgroundFrames`, `recoveringScreen`, `framesAtStreamStart` and `screenAspect`. So the app supports **several phones at once, each with its own `AVCaptureSession`**. **[C]** for the fields; **[I]** for their exact roles.

---

## 2. Getting the iPhone screen onto the Mac

### 2.1 CoreMediaIO opt-in **[C]**

`ScreenStream.c : 0x10027166c` (the first step of `start`), `0x10026ddf8` (`setAllowScreenCapture(Bool)`), and `0x10026ded0` / `0x10026e020` (the reset toggle).

The stack literal `" seybolg"` is the little-endian `CMIOObjectPropertyAddress{ mSelector = 'yes ' (0x79657320), mScope = 'glob', mElement = 0 }`, and it is set on object 1 (`kCMIOObjectSystemObject`). The SDK header `CMIOHardwareSystem.h:122` confirms that `'yes '` is `kCMIOHardwarePropertyAllowScreenCaptureDevices`.

```c
UInt32 allow = 1;
CMIOObjectSetPropertyData(kCMIOObjectSystemObject, &{'yes ','glob',0}, 0, NULL, 4, &allow);
log("screen: allow screen capture devices -> \(status)");
```

The UI (`PhoneCanvas.c : 18587–18591`) calls `setAllowScreenCapture(true)` once when `AppModel.screenCaptureAllowed` is false.

**Reset toggle**: `0x10026ded0`, then `0x10026e020`. It sets the property to **0**, sleeps **1.5 s** (1500000000 ns), sets it to **1**, and sleeps **1.5 s** again. The Supervisor uses this when a start fails and no capture devices are visible (§2.6).

### 2.2 Camera permission **[C]**

`0x10027166c` calls `AVCaptureDevice.requestAccess(for: .video)` and awaits the result. If access is denied it throws `StartError.cameraPermissionDenied`, with the message "Camera permission denied (the iPhone screen is exposed to the Mac as a camera)." (`0x10026e148`).

The bundle has the entitlement `com.apple.security.device.camera` and `NSCameraUsageDescription` = "Your iPhone's screen is shared with this Mac as a camera, so Zeptap needs camera access to see it." The app is not sandboxed (`app-sandbox` = false).

### 2.3 Discovery and filtering **[C]**

`ScreenStream.c : 0x1002714e0`:

```swift
AVCaptureDevice.DiscoverySession(deviceTypes: [.external], mediaType: .muxed, position: .unspecified).devices
```

There is **no filter on `modelID` or name**. `modelID` is only written to the log line `"screen: device <localizedName> id=<uniqueID> model=<modelID>"`. The only "filter" is the muxed media type: iOS screen-capture devices are muxed (audio + video), while ordinary webcams are video. **[C]** for the code; **[I]** for why it works.

The start loop (`0x10026e260` → `0x10026e394`, then the retry continuation `0x10026ecf4`) works like this:

```
attempts = max(1, Int(timeoutSeconds * 4))        // 0x10026e394: dVar18 = timeout*4.0
loop i in 0..<attempts:
   for dev in devices():
       if wantedID == nil || dev.uniqueID == wantedID: configure(dev); return
   sleep 250 ms                                     // 250000000 ns
throw StartError.noDevice   // "No iPhone screen found. Connect it with a USB cable, unlock it, and trust this Mac."
```

`timeoutSeconds` is **4.0** for the active phone (`ZeptapApp.c : 10075, 10499`, arg `0x4010000000000000`) and **1.0** for background phones (`PhoneCanvas.c : 19371, 19730, 20037`, arg `0x3ff0000000000000`). **[C]**

**Mapping a camera to a phone** (`Zeptap/_shared.c : 0x1001a15f0`, log "screen: streams by phone"): strip `-` from `camera.uniqueID` and lowercase it, do the same to the lockdown `udid`, and compare. On a USB-attached iPhone, the screen camera's `uniqueID` is the device UDID. **[C]** for the comparison; **[I]** for the uniqueID==UDID property, which the code relies on.

### 2.4 Session configuration **[C]** (`0x10026e394` / `0x10026ecf4`)

```swift
session.beginConfiguration()
let input = try AVCaptureDeviceInput(device: dev)          // error → StartError.configuration
guard session.canAddInput(input) else { throw .configuration("cannot add input") }
session.addInput(input)
let out = AVCaptureVideoDataOutput()
out.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA] // 0x42475241 'BGRA'
out.alwaysDiscardsLateVideoFrames = true
out.setSampleBufferDelegate(self, queue: queue)            // serial "com.afterlume.zeptap.screen"
guard session.canAddOutput(out) else { throw .configuration("cannot add output") }
session.addOutput(out)
if session.canAddOutput(audioPreview) { session.addOutput(audioPreview) }   // phone audio to Mac speakers
audioOutput.setSampleBufferDelegate(self, queue: queue)
if session.canAddOutput(audioOutput) { session.addOutput(audioOutput) }
session.commitConfiguration()
session.startRunning()
```

The pixel format FourCC is stored as `0x42475241`. Ghidra's `"ARGB"` comment is the byte-reversed reading; the value is `'BGRA'` = `kCVPixelFormatType_32BGRA`. **[C]**

**Frame format and frame rate**: the selectors `setSessionPreset:`, `activeFormat`, `setActiveVideoMinFrameDuration:` and similar are **absent** from `_meta/objc_selectors.txt`. Zeptap accepts the device default, which is native panel resolution at about 30–60 fps depending on the device. **[C]** that nothing is set; **[I]** for the default values.

`isRunning` (`_shared.c : 0x10026dc78`) returns `session.isRunning && (device == nil || device.isConnected)`. `stop` (`_shared.c : 0x10026f574`) calls `stopRunning()` and removes every input and output. **[C]**

### 2.5 Frame delivery and handing out frames **[C]**

The delegate is `captureOutput:didOutputSampleBuffer:fromConnection:` → `ScreenStream.c : 0x100271bd8`:

```swift
if output === audioOutput { audioFormat = CMSampleBufferGetFormatDescription(sb); recorder?.appendAudio(sb); return }
recorder?.appendVideo(sb)
guard let pb = CMSampleBufferGetImageBuffer(sb) else { return }
let sig = signature(pb)                         // §4.1
lock.lock()
if diffCount(sig, lastSignature) > 3 { lastChange = CACurrentMediaTime() }
lastSignature = sig; latest = pb; frameCount += 1
lock.unlock()
onFrame?(pb)
```

Accessors, all under `lock`:
- `latestPixelBuffer` `0x10026dd68`
- `frameSize` `0x10026dccc` (`CVPixelBufferGetWidth/Height` of `latest`, or `(0,0)`)
- `frameCount` `_shared.c : 0x10026ddb4`
- `signature` `0x10026f7e8`
- `previewLayer` `0x10026dcbc`

Image producers:
- **Full-res CGImage** (`_shared.c : 0x100270624`): `CIImage(cvPixelBuffer: latest)` → `ciContext.createCGImage(img, from: img.extent)`. OCR uses this.
- **Scaled CGImage** (`0x100270910`, `cgImage(maxSide:)`): `scale = maxSide / max(w, h)`. If `scale < 1`, it applies `CGAffineTransform(scaleX: scale, y: scale)` and never upscales.
- **JPEG** (`0x1002706d0`, `jpeg(maxSide:quality:)`): `CGImageDestinationCreateWithData(data, "public.jpeg", 1, nil)` with `[kCGImageDestinationLossyCompressionQuality: quality]`. It returns `(Data, w, h)`. Every MCP call uses `(1280.0, 0.8)` (raw hex `0x4094000000000000`, `0x3fe999999999999a`; `ToolRunner.c : 3274, 5732`).
- **PNG to file** (`0x100270bcc`, `savePNG(maxSide:path:)`): `"public.png"`. It returns `"ok: <path> <w>x<h> frames=<n>"` or `"error: no frame"` / `"error: write failed"`. It is used by the app's "save screenshot".

### 2.6 Reconnect, hotplug and stall recovery

The Supervisor is set up in `ZeptapApp.c : 0x100205198`. **[C]**
- `NSTimer` every **2.0 s**, which runs the main tick (`0x1002098b0`).
- `NSTimer` every **0.3 s**, which runs the frame tick (`0x100205dbc`).
- Observers on `AVCaptureDeviceWasConnectedNotification`, `AVCaptureDeviceWasDisconnectedNotification` and `NSWorkspaceDidWakeNotification`, all on the main queue.
  - **Connect** (`0x10020637c`) sets `nextScreenAttempt = .distantPast` and runs a tick at once. **[C]**
  - **Wake** (`0x100206968`) logs "supervisor: Mac woke from sleep", sets `nextScreenAttempt = .distantPast` and runs a tick. **[C]**
  - **Disconnect** (`0x1002067ac`) spawns a MainActor task, presumably a refresh tick. **[I]**

**Frame tick, every 0.3 s** (`ZeptapApp.c : 0x100205dbc`) **[C]**:

```
if !stream.isRunning: return
n = stream.frameCount
if n != lastFrames: lastFrames = n; lastFrameChange = now; restartsWhileAwake = 0; state = .streaming(deviceName ?? "iPhone")
elif now - lastFrameChange > 3.0 s: state = .screenOff; log "supervisor: no frames for 3 s (screen off or locked)"
```

An iPhone that is locked or has its display off **stops sending frames**. Zeptap treats "no new frames for more than 3 s" as screen off. The UI message is "The iPhone's screen is off or locked. Unlock it and keep it connected so Zeptap can see its screen." There is a related branch: if a lock task is active, it logs "supervisor: iPhone display turned off".

**Main tick: start failure** (`0x10020a74c`) **[C]**:

```
startFailures += 1; log "supervisor: screen start failed (<n> in a row)"
if startFailures == 1 && ScreenStream.devices().isEmpty:
    log "supervisor: resetting screen-capture devices"
    await toggleAllowScreenCapture()      // 0 → 1.5 s → 1 → 1.5 s
    nextScreenAttempt = .distantPast
else:
    nextScreenAttempt = now + (startFailures < 4 ? 3.0 : 15.0) s
state = startFailures > 3 ? .stuck : .screenOff  // shared__fn_100047e4c(3 or 2, 0, 2) — [I] decoding below
```

How the ScreenState arguments decode **[I]**: Swift lays out multi-payload enums as two payload cases (`streaming` and `failed`, each a String), followed by the empty cases encoded as tag 2 plus an index (`starting`=0, `noPhone`=1, `screenOff`=2, `stuck`=3). So `(2,0,2)` is `.screenOff` and `(3,0,2)` is `.stuck`.

**Main tick: no picture or stall** (`0x1002098b0`, around lines 36390–36570) **[C]**. It only applies when `frameCount == lastFrames`.

```
guard !lockTaskActive                                   // AppModel_LockTask__fn_1001880d8 — [I] meaning
stalled = now - lastFrameChange
if phoneKnownUnlocked && stalled > 6 s:                 // AppModel_LockTask__fn_10018725c — [I] meaning
    if restartsWhileAwake == 0:
        log "supervisor: no picture for N s from the unlocked iPhone, restarting the stream"
        restartsWhileAwake = 1; stream.stop(); nextScreenAttempt = .distantPast; return
    if restartsWhileAwake == 1 && now - lastUSBReset > 60 s:
        log "supervisor: still no picture from the unlocked iPhone"
        restartsWhileAwake = 2; lastUSBReset = now
        recoverScreen(forceUSBReset: true); return       // AppModel 0x100188270(1)
    // otherwise fall through
if stalled <= 45 s:
    if state == .screenOff && phoneKnownUnlocked { state = .stuck }   // (3,0,2) — [I]
    return
log "supervisor: stream stalled for N s, restarting"; stream.stop(); nextScreenAttempt = .distantPast
```

The >45 s restart is a **fall-through**, not an `else`. It also fires for an unlocked phone when the USB reset is throttled or has already been tried (`restartsWhileAwake == 2`). **[C]** for the control flow.

**recoverScreen** (`AppModel.c : 0x100188270` → `0x10018835c` / `0x1001885c8`) **[C]**:

```
guard !recoveringScreen; recoveringScreen = true
if !lockedByZeptap && !force:
    log "screen: no picture, restarting the stream"
    ok = await restartStreamAndWaitForFrames(timeout: 2.5 s)      // LockScreenState 0x100190114(2.5)
    if ok { log "screen: back after restarting the stream"; done }
log "screen: no picture, resetting the iPhone's USB connection"
usbReset(udid: activeUDID ?? lockedUDID)                          // §6.3
```

If Zeptap locked the phone itself (diagnostics_relay Sleep), the capture stream does not recover by itself after the user unlocks. Zeptap goes straight to a USB reset, and there is a log line for this case: "supervisor: phone awake with no picture since Zeptap locked it" (`0x10020b748`). **[C]** for the strings and branch; **[I]** for the underlying cause.

The ScreenState values are `streaming(name)`, `failed(msg)`, `starting`, `noPhone`, `screenOff` and `stuck` **[C]**. `stuck` presumably maps to the UI text "Stuck: replug the USB cable" **[I]**.

### 2.7 Recording, in brief **[C]**

`ScreenRecorder` (writer code mis-attributed to `BluetoothPairing.c : 0x10026bbf4`, `0x10026b9ec`, `0x10026c4e8`) uses an `AVAssetWriter` writing `.mov` (`AVFileTypeQuickTimeMovie`). Video is **HEVC** at the frame's width and height with `ResizeAspect`, and `expectsMediaDataInRealTime = true`. Audio is AAC (`'aac '`) at **128 kbps** (`0x1f400`). `CMTime(5.0, 600)` is passed, which is probably `movieFragmentInterval` **[I]**. This is UI-only and not exposed to the model. **[I]**

---

## 3. Device model, DeviceAssets and coordinate mapping

### 3.1 Model detection **[C]**

`ZeptapDevice/MDDevice.c : 0x100296b3c` reads lockdown values via `AMDeviceCopyValue(dev, domain, key)`:

| Key | Domain | Field |
|---|---|---|
| `BluetoothAddress` | nil | `bluetoothAddress` (lowercased, separators normalised; used to pair the BT HID with the right phone) |
| `AssistiveTouchEnabledByiTunes` | global `DAT_10048e588`, presumably `com.apple.Accessibility` **[I]** | `assistiveTouchOn` |
| `DeviceEnclosureColor` | nil | `enclosureColor`; that it keys the manifest `colors` is **[I]**, based on the shape of the data |
| `DeviceName` | nil | `name` |
| `ProductType` | nil | `productType`, e.g. `iPhone14,2`, used as the key into the manifest |
| `ProductVersion` | nil | `osVersion` |
| `PasswordProtected` | nil | `isLocked` |

`MDDevice.c : 0x10029781c` holds a small built-in table of product names (`"iPhone12,1" → "iPhone 11"`, `"iPhone 11 Pro"`, and so on) for display. **[C]**

The camera's `modelID` is logged but never used. **[C]**

### 3.2 DeviceAssets contents **[C]**

`Resources/DeviceAssets/manifest.json` has 55 ProductType keys (iPhone6,1 through iPhone19,7). Each entry has these fields:

This is the real entry, verbatim (comments added):

```json
"iPhone14,2": {
  "colors": {"1": "graphite", "18": "alpine-green", "2": "silver", "3": "gold", "9": "sierra-blue"}, // enclosure-colour code → colour name [I]
  "defaultColor": "alpine-green",
  "frameSlug": "iphone-13-pro",
  "name": "iPhone 13 Pro",
  "screen": [0.07422, 0.02246, 0.85156, 0.91895],   // x, y, w, h of the screen inside the 512×1024 frame image (fractions)
  "slug": "iphone-13-pro",
  "swatches": {"alpine-green": "#455443", "gold": "#eedbc1", "graphite": "#514f4b", "sierra-blue": "#92a9c1", "silver": "#eaebe4"}
}
```

Some entries also have an optional `"frames"` field, for example `iPhone10,1`: `{"silver": "gold", "space-gray": "productred"}`. It names the colour whose frame PNG to reuse.

These fields match `Zeptap.DeviceArt.Entry` (slug, frameSlug, screen, colors, defaultColor, swatches?, frames?). Each `<slug>/` folder holds 4 PNGs per colour:
- `<slug>_<color>_frame.png`: 512×1024 bezel with a transparent screen
- `<slug>_<color>_screen-mask.png`: for example 436×941. This equals `screen.w × 512` by `screen.h × 1024`, so it is the rounded-corner and notch/island mask at the screen-rect size.
- `<slug>_<color>_rear.png`: 256×384
- `<slug>_<color>_rear-camera.png`

**The assets contain no point resolution, safe-area insets or corner radii as numbers.** Corner radii and cut-outs exist only implicitly, as the alpha of `screen-mask.png`. The data only drives `Zeptap.PhoneArt {rear, rearCamera, frame, screenMask, screen: CGRect, frameAspect}`, which is a SwiftUI and `MirrorNSView` presentation layer. `MirrorNSView` has `maskLayer` and `maskImage`, so the mask is applied as a `CALayer` mask over the `AVCaptureVideoPreviewLayer`. **[C]** for the types; **[I]** for the exact compositing.

How a file is looked up **[I]**: the folder names agree with the file names, and the code reads the `frameSlug` and `frames` fields.
- `color = colors[DeviceEnclosureColor] ?? defaultColor`
- rear images come from `<slug>/<slug>_<color>_rear*.png`
- frame and mask come from `<frameSlug>/<frameSlug>_<frames[color] ?? color>_{frame,screen-mask}.png`. For example, iPhone 14 Plus has only rear PNGs in its folder and reuses the `iphone-14` frame.

**Second artwork path: a system device icon.** **[C]** `ZeptapMCP/_shared.c : 0x10028fc80` sits at the very end of the MCP range, directly before the `ZeptapDevice.DeviceArtwork` accessor at `0x100291788`, so it is probably the real `DeviceArtwork`. **[I]** It calls `UTType.types(tag: <productType>, tagClass: "com.apple.device-model-code", conformingTo: …)`; the literal `com.apple.device-model-code` is in the binary. It picks a type, using `String.hasSuffix` on the identifier, which is probably a colour or variant suffix **[I]**. It then calls `NSWorkspace.shared.icon(for: UTType)` and trims the transparent margins at 512 px (`ToolRunner.c : 0x1002911dc` with argument `0x200`: an RGBA bitmap scanned for alpha > 8, then a crop). Its callers are PhonePicker, ChatPhonePeek and one shared UI helper. This is the macOS built-in device-icon mechanism, so it works for any model without bundled art.

There are 33 bundled folders. The 14 older slugs (iPhone 5s through XS Max and XR) have manifest entries but no bundled art. `DeviceArt.c : 0x1000f23fc` builds `https://zeptap.com/device-assets` and logs "device art: downloaded N of M images for …". The art is presumably fetched and cached on demand. **[C]** for the URL; **[I]** for the trigger and cache.

### 3.3 Coordinate mapping, screenshot to HID **[C]**

There is **no per-model geometry**. The HID pointer is absolute and normalised:

1. **MCP tool args** (`ToolRunner.c : 0x10028b3d8`) give `fx = x / imageSize.w` and `fy = y / imageSize.h`. `imageSize` is the `(w,h)` of the **last JPEG returned to the model**. It is stored by `ToolRunner__helper_10028b600` and the OCR path, and persisted per phone in `MCPServer.imageSizes[phoneID]`. Before any screenshot exists, the default is **(591, 1280)** (`0x24f`, `0x500`; `ToolRunner.c : 166–167, 364–365`), which is a 1170×2532 panel scaled to 1280.
2. **OCR boxes** are already normalised (§5), so `tap_text` passes `(box.midX, box.midY)` straight through.
3. **Mirror clicks** (`MirrorNSView.c : 0x1001919f4`) give `fx = clamp(point.x / bounds.w, 0, 1)` and `fy = point.y / bounds.h`. The view is flipped (`isFlipped`), so this is top-left origin, and it is laid out over the screen rect.
4. **HID** (`ZeptapHID/Modifier.c : 0x100258290`) computes `X = fx <= 0 ? 0 : Int(min(fx,1) * 32767)`, and the same for Y. They are packed as two 16-bit fields into the pointer report. The iPhone's AssistiveTouch pointer maps the absolute range 0…32767 onto the full display, so it doesn't need to know the resolution. **[C]** for the maths; **[I]** for the iOS behaviour (see the HID agent's doc).

Other fraction constants seen: the home fallback swipe goes from (0.5, 0.998) to (0.5, 0.5) over 250 ms (`ToolRunner.c : 0x10028c76c`), and a fixed tap lands at (0.5, 0.3) (`AppModel.c : 6647`). **[C]**

---

## 4. Change and stability detection

### 4.1 Frame signature **[C]** (`ScreenStream.c : 0x100271984`)

```swift
func signature(_ pb: CVPixelBuffer) -> [UInt8] {      // 32 columns × 64 rows = 2048 bytes
  CVPixelBufferLockBaseAddress(pb, .readOnly); defer { unlock }
  guard let base = CVPixelBufferGetBaseAddress(pb) else { return [] }
  let w = width, h = height, bpr = bytesPerRow
  var out = [UInt8](); out.reserveCapacity(2048)
  for r in 0..<64 {
    let y = (r * h + h/2) / 64                         // centre of row band
    for c in 0..<32 {
      let x = (c * w + w/2) / 32                       // centre of column band
      let p = base + y*bpr + x*4                       // BGRA
      out.append(UInt8((Int(p[0]) + 2*Int(p[1]) + Int(p[2])) >> 2))   // (B + 2G + R)/4
    }
  }
  return out
}
```

### 4.2 Signature diff **[C]** (`0x100271b78`, also reached via the thunk `0x10026f758`, which `otool` shows as `b 0x100271b78`)

```swift
func diffCount(_ a: [UInt8], _ b: [UInt8]) -> Int {
  guard !a.isEmpty, a.count == b.count else { return .max }
  return zip(a, b).filter { abs(Int($0) - Int($1)) > 12 }.count
}
```

A frame **changes** the screen when `diffCount > 3` cells. Uses of `diffCount` outside the delegate:
- Home: if fewer than **40** cells changed after Esc+Esc+Cmd-H, Zeptap falls back to the swipe-up gesture (`ToolRunner.c : 0x10028c76c`).
- `ActivityItem.c : 0x1001992a8` uses it in the same way to check that an action changed the screen. **[I]**

### 4.3 waitForSettle **[C]**

`_shared.c : 0x10026f834` → `ScreenStream.c : 0x10026f850`, `0x10026f930` and `0x10026faf0`. The mangled-name remnant `waitForSettle5minMs05quietH003maxH0Si2ms_Sb7settledtSi_S2itYaF` gives the real signature, `waitForSettle(minMs:quietMs:maxMs:) async -> (ms: Int, settled: Bool)`.

```swift
func waitForSettle(minMs: Int, quietMs: Int, maxMs: Int) async -> (ms: Int, settled: Bool) {
  let t0 = CACurrentMediaTime()
  try? await Task.sleep(nanoseconds: UInt64(minMs) * 1_000_000)
  while true {
    let elapsed = Int((CACurrentMediaTime() - t0) * 1000)
    let quiet = (CACurrentMediaTime() - lock{ lastChange }) * 1000
    if Double(quietMs) <= quiet || maxMs <= elapsed { return (elapsed, Double(quietMs) <= quiet) }
    try? await Task.sleep(nanoseconds: 50_000_000)       // poll every 50 ms
  }
}
```

Call sites:

| Caller | minMs | quietMs | maxMs |
|---|---|---|---|
| MCP tools (`ToolRunner.c : 0x10028bbd0`) | 250 | 400 | `settle_ms` |
| ActivityItem / ZeptapApp UI actions | 250 | 400 | 2000 |
| AppModel / MainWindow (lock and unlock flows) | 200 | 350 | 1500 |

`settle_ms` defaults to **3000** and is clamped to **[300, 5000]** (`ToolRunner.c : 0x1002851b4`, lines 2377–2405). The schema text reads: "Longest wait for the screen to settle before the screenshot, default 3000. In video feeds, where the screen never settles, pass ~800 to save time". Some internal paths pass fixed values: unlock waits up to 3000, home up to 1500 (`0x5dc`), and the "done" path calls `ToolRunner__fn_10028bb5c(3000)` for tool names outside a 6-item static list.

The result string (`0x10028be48`) is either `"settled in <ms> ms"` or `"screen still moving after <ms> ms (normal while a video plays; otherwise call wait)"`. **[C]**

When no screen stream exists (the phone isn't on USB), `ToolRunner__fn_10028bbd0` just sleeps **600 ms**. If the phone is "screen off" (a callback), it returns `"screen not visible"`. **[C]**

### 4.4 Local patch diff for the UI **[C]** (`ZeptapApp.c : 0x1001a06f0` / `0x1001a05c4`)

This crops a square of side `max(8, 0.08 × imageWidth)` centred on a fractional point in two same-size CGImages. Each crop is rendered to 8-bit grayscale (`CGColorSpaceCreateDeviceGray`), and the function counts pixels with `|Δ| > 40`. Its caller is `AppModel__fn_100198488`, and it is used around AssistiveTouch menu handling: the user default `assistiveTouchMenuHidden` is nearby. It checks whether a specific on-screen element changed. **[I]** for the purpose.

---

## 5. Vision OCR

### 5.1 Request **[C]** (`ZeptapScreen/_shared.c : 0x1002721b4`, `recognize(cgImage:fast:)`)

```swift
let req = VNRecognizeTextRequest()
req.recognitionLevel = fast ? .fast : .accurate       // param & 1; every caller passes 0 → .accurate
req.usesLanguageCorrection = false
let handler = VNImageRequestHandler(cgImage: cg, options: [:])
try handler.perform([req])                             // error → return []
var hits: [TextHit] = []
for obs in req.results ?? [] {
  guard let top = obs.topCandidates(1).first else { continue }
  let bb = obs.boundingBox                             // Vision: normalized, bottom-left origin
  hits.append(TextHit(text: top.string,
                      box: CGRect(x: bb.minX, y: 1 - bb.maxY, width: bb.width, height: bb.height), // → top-left origin
                      confidence: top.confidence))
}
return hits
```

- Callers: `ToolRunner__helper_10028c0d8` (`shared__fn_1002721b4(img, 0)`), `MainWindow.c : 8301, 10502` and `ActivityItem.c : 3041`. All pass `fast = 0`. **[C]**
- The input image is the **full-resolution** frame from `_shared.c : 0x100270624`, not the 1280-px JPEG. **[C]**
- **Not set:** `recognitionLanguages`, `automaticallyDetectsLanguage`, `customWords`, `minimumTextHeight`, `regionOfInterest` and `revision`. None of these selectors exist in the binary's selector list. As a positive control, `setRecognitionLevel:` is present in the same list. Vision therefore uses its defaults: en-US and the latest revision. **[C]** for the absence; **[I]** for the defaults.
- OCR is **skipped** when the phone has no stream (not on USB) or is screen-off. It then returns an empty list, and the tool reports "Zeptap can't see this iPhone's screen (it isn't plugged in over USB)…". **[C]** (`ToolRunner.c : 0x10028c0d8`, `0x100286df8`)

### 5.2 Matching **[C]** (`ScreenStream.c : 0x10027270c`, `find(hits:query:exact:)`)

```swift
func norm(_ s: String) -> String {
  s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)   // 0x81
   .replacingOccurrences(of: "\u{2019}", with: "'")                          // ’ → '
   .trimmingCharacters(in: .whitespacesAndNewlines)
}
func find(_ hits: [TextHit], _ query: String, exact: Bool) -> [TextHit] {
  let q = norm(query)
  return hits.filter { exact ? norm($0.text) == q : norm($0.text).contains(q) }
}
```

There is **no fuzzy, edit-distance or token matching**, and confidence is not used to filter. **[C]**

### 5.3 Choosing among matches and output **[C]**

- **Sort**: stable insertion sort by `box.minY` ascending, which puts the topmost first (`ToolRunner.c : 0x10028ce58` → `0x10028ebc4`). The merge path `0x10028e644` is used for long arrays and presumably uses the same comparator. **[I]** for the merge path.
- **find_text** (`0x100286df8`): `query` is optional. `exact` **defaults to false** (substring). With no query, all lines are returned. The screenshot JPEG is generated first (1280 / 0.8) so that `imageSize` is current. The output looks like this:

  ```
  screenshot <w>x<h>, <n> lines:
  "<text>" center=(cx,cy) box=(x,y,w,h)
  ```

  All values are integers in screenshot pixels: `Int(frac * imageSize)` (`0x10028cf58`, `0x10028b558`). With no match, the output is `"no matching text (screenshot WxH)"`.
- **tap_text** (`0x100287970`). It first waits for the screen to settle (`ToolRunner__fn_10028bb5c(settle_ms)`, continuation `0x10028791c`) and only then runs OCR on the fresh full-res frame. **[C]** The argument is `text`, and `exact` **defaults to true** (whole-line equality). This asymmetry with `find_text` comes from the code paths; the schema string only says "Find visible text via OCR and tap its center. Errors (no tap) if not found. Multiple matches: topmost unless index is given." `index` defaults to 0. If `index >= count`, the result is `text "<q>" not found on screen (<count> matches); nothing tapped` and no tap is sent. Otherwise it taps `(hit.box.midX, hit.box.midY)` as fractions via `InputEngine.tap(fx, fy, count: 1)` (`ZeptapHID/_shared.c : 0x100258f60`), then waits with `settle_ms` and returns `tapped "<text>" at (px,py) …` plus a screenshot.
- Fixed UI queries seen: `find(hits, "Accessibility", exact: false)`, `"Always Show Menu"` (exact), `"will be hidden"`, and `"Show the AssistiveTouch menu"`. These belong to the AssistiveTouch auto-setup flow (`ActivityItem.c : 1749–1750, 3313–3389`). **[C]**

---

## 6. ZeptapDevice: MobileDevice (lockdown) and IOUSBHost

### 6.1 MobileDevice loading **[C]** (`MDDevice.c : 0x10029757c`, run once via `0x10029752c`)

The loader calls `dlopen("/Library/Apple/System/Library/PrivateFrameworks/MobileDevice.framework/MobileDevice")`, then `dlsym`s the symbols below into a global table at `0x1004a63a8`. Offsets are confirmed by the call sites at +0x50, +0x58, +0x60 and +0x70–0x88.

| off | symbol | off | symbol |
|---|---|---|---|
| 0x00 | AMDeviceNotificationSubscribe | 0x48 | AMDeviceStopSession |
| 0x08 | AMDeviceRetain | 0x50 | AMDeviceGetInterfaceType |
| 0x10 | AMDeviceRelease | 0x58 | AMDeviceCopyDeviceIdentifier |
| 0x18 | AMDeviceConnect | 0x60 | AMDeviceCopyValue |
| 0x20 | AMDeviceDisconnect | 0x68 | AMDeviceSetValue |
| 0x28 | AMDeviceIsPaired | 0x70 | AMDeviceSecureStartService |
| 0x30 | AMDeviceValidatePairing | 0x78 | AMDServiceConnectionSendMessage |
| 0x38 | AMDevicePair | 0x80 | AMDServiceConnectionReceiveMessage |
| 0x40 | AMDeviceStartSession | 0x88 | AMDServiceConnectionInvalidate |

If loading fails, it logs "lockdown: MobileDevice.framework unavailable".

### 6.2 DeviceMonitor **[C]** (`DeviceMonitor.c : 0x100292110`; `MDDevice.c : 0x100292520`)

- `AMDeviceNotificationSubscribe(callback, 0, 0, ctx, &notification)` logs "lockdown: subscribed (rc)". The serial queue is `"zeptap.lockdown"`.
- In the callback, it first checks `AMDeviceGetInterfaceType(dev) == 1` (**USB only**; Wi-Fi devices are ignored), then reads the UDID via `AMDeviceCopyDeviceIdentifier`.
  - Message 1, attach: `handles[udid] = MDDevice`, then append or update a `LockdownDevice` and log "lockdown: attached <udid>".
  - Message 2, detach: remove it and log "lockdown: detached <udid>".
- Trust: `isTrusted` comes from `AMDeviceIsPaired && AMDeviceValidatePairing == 0`. **[I]** from the session sequence below.
- **Pair request** (`0x10029530c`): `AMDeviceConnect` → `AMDevicePair` → `AMDeviceDisconnect`, logged as "lockdown: pair request -> <rc>". This raises the "Trust This Computer?" prompt on the phone. The Supervisor throttles it per UDID via `trustRequested: [udid: Date]`. **[C]** for the calls; **[I]** for the interval.
- Session pattern for reads (`0x1002941f0` and others): `Connect → IsPaired → ValidatePairing → StartSession → CopyValue… → StopSession → Disconnect`.
- **Lock-state poll** every **1.5 s** (`MDDevice.c : 567, 703, 765`) reads `PasswordProtected` → `isLocked`, or "lock state unknown".
- **lockScreen** (`0x1002971a4`): `AMDeviceSecureStartService("com.apple.mobile.diagnostics_relay")`, then send the plist (format 100) `{Request: "Sleep"}`, receive, and check `Status == "Success"`. It then sends `{Request: "Goodbye"}` and invalidates the connection. The `"Sleep"` and `"Goodbye"` strings come from `strings`, sitting next to `Request` in `__data`. **[I]** for their exact pairing, **[C]** for everything else.
- **setAssistiveTouch** (`0x100295f04`, log "lockdown: AssistiveTouch -> …") **[C]**. The arguments are inferred from the nearby `com.apple.Accessibility` and `AssistiveTouchEnabledByiTunes` string builders (`0x100296ad4`, `0x100296b08`) and the SetValue slot: `AMDeviceSetValue(dev, "com.apple.Accessibility", "AssistiveTouchEnabledByiTunes", Bool)` **[I]**. The reason, that iOS shows the BT pointer only when AssistiveTouch is on, is also **[I]**; see the HID doc.

### 6.3 IOUSBHost: USB reset only **[C]** (`MDDevice.c : 0x10029958c`, `usbReset(udid:) -> Bool`)

```swift
let want = udid?.replacingOccurrences(of: "-", with: "").lowercased()
var cands: [(io_service_t, serial: String?)] = []
for svc in IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostDevice")) {
  guard IORegistryEntryCreateCFProperty(svc, "USB Product Name") as? String == "iPhone" else { continue }
  cands.append((svc, (IORegistryEntryCreateCFProperty(svc, "USB Serial Number") as? String)?.lowercased()))
}
let target = cands.first { want != nil && $0.serial == want } ?? (cands.count == 1 ? cands[0] : nil)
guard let t = target else { log("usb: no iPhone to reset (\(cands.count) found)"); return false }
let dev = try IOUSBHostDevice(ioService: t.0, options: [.deviceSeize] /* = 2 */, queue: nil, interestHandler: nil)
try dev.reset(); log("usb: reset the iPhone's USB connection"); dev.destroy(); return true
```

Option value 2 is `IOUSBHostObjectInitOptionsDeviceSeize` (`IOUSBHostDefinitions.h:156`). It does **not** use `DeviceCapture`, which would need `com.apple.vm.device-access`. The bundle's only entitlements are camera and bluetooth, with no sandbox. Callers are `recoverScreen` (§2.6) only.

---

## 7. Annotation

**Nothing is drawn on screenshots sent to models.** **[C]** The screenshot path is `CIImage → scale → CGImageDestination(JPEG)` with no `CGContext` drawing. The only bitmap-context code in the MCP module (`ToolRunner.c : 0x1002911dc`, called from `shared__fn_10028fc80`) trims the system **device icon** described in §3.2 for the UI phone picker and chat peek. It never touches screenshots. Coordinates are given to the model only as text: the find_text lines and "Screenshot WxH px.". The in-app OpenRouter agent sends `image/jpeg` as well (`OpenRouterRunner.c : 1756, 2348`). Its source is presumably the same JPEG; the agent-runtime doc covers it. **[I]**

The MCP screenshot content is `[{type:"text", text:"<msg>\nScreenshot <w>x<h> px."}, {type:"image", data:<base64>, mimeType:"image/jpeg"}]` with an `isError` flag (`ToolRunner.c : 0x10028b600`). **[C]**

---

## 8. Rebuild plan (Swift, macOS 14+)

### Components
1. **`ScreenCaptureEnabler`**: set `kCMIOHardwarePropertyAllowScreenCaptureDevices` = 1 at launch, and implement `reset()` (0, 1.5 s, 1, 1.5 s). Also request `AVCaptureDevice.requestAccess(for: .video)`.
2. **`PhoneScreenStream`**, one per phone:
   - discover with `.external` + `.muxed`, matching `uniqueID` (dashes stripped, lowercased) to the UDID
   - poll with `timeout*4` attempts every 250 ms
   - an `AVCaptureSession` with a 32BGRA `VideoDataOutput` and `alwaysDiscardsLateVideoFrames`, on a serial queue
   - keep `latest`, `frameCount`, `signature` and `lastChange` under a lock
   - optional audio preview output
   - expose `previewLayer` for the UI
3. **`FrameSignature`**: 32×64 luma samples; the diff threshold is 12; "changed" means more than 3 cells; Home verification uses 40 cells.
4. **`waitForSettle(minMs:quietMs:maxMs:)`**: poll every 50 ms. Defaults for MCP are (250, 400, clamp(settle_ms ?? 3000, 300…5000)).
5. **`ScreenshotEncoder`**: CIContext, longest side ≤ 1280 with no upscale, JPEG 0.8. Record `(w,h)` per phone as the coordinate space.
6. **`OCRService`**: as in §5.1, using the full-res CGImage, normalised top-left boxes, and the §5.2 normaliser. Consider making `recognitionLanguages` and `.fast` configurable; Zeptap doesn't.
7. **`TextLocator`**: filter, sort by minY, index, centre in fractions; `tap_text` defaults to exact=true, `find_text` to exact=false.
8. **`CoordinateMapper`**: `fx = px / imageW` and `fy = py / imageH`, then `UInt16(min(max(f,0),1) * 32767)` for the HID absolute pointer (see the HID doc).
9. **`LockdownClient`**: dlopen MobileDevice with the 18 symbols in §6.1, the notification subscription (USB only), value reads, pair requests, lock-state polling at 1.5 s, diagnostics_relay `Sleep`, and `AssistiveTouchEnabledByiTunes`. Alternative: use `libimobiledevice` (usbmuxd) to avoid private frameworks.
10. **`USBResetter`**: IOUSBHostDevice with `.deviceSeize`, then `reset()`, matched on the serial number.
11. **`ScreenSupervisor`**: a 0.3 s frame tick (no frames for more than 3 s means screenOff), and a 2 s tick that applies start backoff (3 s, or 15 s after 4 failures) and stall rules (6 s unlocked: restart; then USB reset at most once per 60 s; 45 s generic: restart). It also reacts to `AVCaptureDeviceWasConnected/Disconnected` and `NSWorkspaceDidWake`, which clear the backoff.
12. **`DeviceArt`** (optional UI): ship `manifest.json` and the PNGs. The art is cosmetic, so it can be dropped or replaced with a generic frame.

### Permissions and entitlements
- Camera TCC (`NSCameraUsageDescription` + `com.apple.security.device.camera`).
- Bluetooth (`NSBluetoothAlwaysUsageDescription` + `com.apple.security.device.bluetooth`) for the HID side.
- No sandbox. Private `MobileDevice.framework` and IOUSBHost seize are not workable from a sandboxed or App Store build.
- On the user's side: trust the Mac on the iPhone, keep it unlocked with the screen on (no frames otherwise), and enable AssistiveTouch (Zeptap can set it via lockdown).

### Risks
- **No frames while locked**: the design depends on the phone staying awake. Screen-off and stall heuristics are mandatory.
- **The CMIO screen-capture DAL is flaky**: devices sometimes don't appear and the stream stalls. You need the allow-toggle, stream restart and USB reset ladder. After a remote lock (diagnostics_relay Sleep), the stream doesn't come back without a USB reset.
- **Private API**: MobileDevice symbols and paths can change between macOS versions (`/Library/Apple/System/Library/PrivateFrameworks/…`). IOUSBHost `DeviceSeize` behaviour without root or entitlements may differ by OS. Test early on the target macOS.
- **imageSize state**: the pixel → fraction mapping uses the size of the *last returned* screenshot, with a default of 591×1280. If the model sends coordinates from an older or different-size screenshot, taps land in the wrong place. Store the size per phone, as Zeptap does, and consider echoing it in every result.
- **OCR quality**: `.accurate` with no language hints and language correction off is English-centric and slow on full-res frames, roughly 100–400 ms. **[I]** Matching is strict (exact by default for `tap_text`), so the model must quote OCR text exactly.
- **Multi-phone**: one `AVCaptureSession` per phone. USB bandwidth and DAL limits on concurrent screen devices are unknown. **[I]**
- **Landscape / rotation**: the tap path has no rotation step, and neither the binary nor the bundled Skills contain the strings "landscape" or "rotat". Fractions are taken from the captured frame as delivered, and HID absolute coordinates are presumably in the phone's native portrait space, so landscape apps could mis-map taps. Test this. **[I]**
- **Camera ↔ UDID** matching assumes the screen camera's `uniqueID` equals the UDID. Verify this on current iOS and macOS.

### Gaps not resolved here
- The exact `trustRequested` throttle interval and the Disconnect handler body (Supervisor; app-orchestration area).
- The exact background-stream policy (`backgroundStreamRetry`, `backgroundFrames`) in PhoneCanvas.
- The ScreenState mapping of `shared__fn_100047e4c(2|3, …)`, inferred as failed or stuck.
