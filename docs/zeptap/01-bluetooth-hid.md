# 01 — Bluetooth HID input (Zeptap 0.6.0)

How the Mac becomes a Classic Bluetooth HID keyboard + pointer that an iPhone pairs with, and how taps, swipes and typing become HID reports.

**Labels.** **[C]** = confirmed: seen in decompiled code, a string, or bytes read from the binary. **[I]** = inferred from context or naming.

**Sources.** Paths are relative to `scratchpad/zeptap-decomp/`. Static data was read straight from `/Applications/Zeptap.app/Contents/MacOS/Zeptap` (arm64 slice) by VM address.

**Function names.** Names in the decomp are reconstructed. The real Swift method names below come from the binary's export trie (`__LINKEDIT` strings such as `tap__5countySd_SdSitYaF` and `flick4from2toySd_Sdt_Sd_SdttYaF`). Each name is confirmed to exist. Which decompiled address implements which name is inferred, unless a constant pins it (for example home = Cmd+H).

---

## 1. Architecture

```
MCP ToolRunner / DebugConsole / PhoneCanvas (mirror)
        │  fractions (x,y) in 0..1  (ToolRunner: px / screenshotWidth, py / screenshotHeight)  [C ToolRunner__helper_10028b3d8]
        ▼
ZeptapHID.InputEngine  (MainActor, async; timing + gesture shaping)            ZeptapHID/InputEngine.c
        │  HIDReportSink protocol: isReady, sendPointer(PointerReport), sendKeyboard(mods, keys)
        ▼
ClassicHIDDevice.PhoneSink(address)  ──►  ClassicHIDDevice (one per app, many Peers)   ZeptapHID/ClassicHIDDevice.c
        │  per-peer: L2CAP control (PSM 0x11) + interrupt (PSM 0x13) as raw socket fds
        │  write: sendmsg(fd, [0xA1, reportID, payload…], MSG_DONTWAIT)
        ▼
bluetoothd (via private CoreBluetooth classes CBClassicPeer / IOBluetoothCoreBluetoothCoordinator / CBPairingAgent)
        ▼
iPhone (HID host; AssistiveTouch must be ON for the pointer)
```

Main types (field layouts from Swift metadata, `_meta/swift-types.txt`) [C]:

- **`ClassicHIDDevice: NSObject, ObservableObject`**
  - Published state: `log`, `isPublished`, `isReady`, `peerName`, `peerSuspended`, `readyAddresses`, `zeptapAddresses`.
  - Other fields: `record: IOBluetoothSDPServiceRecord?`, `peers: [String: Peer]`, `traceWrites`, `targetAddress`, `connects: [String: Task<ConnectResult,Never>]`, `aclWaiters`, `onEvent`, `lazy pairing: BluetoothPairing`, `onPhoneForgot`, `onPhoneAppeared`, `onLinkDown`, `connectNote: IOBluetoothUserNotification?`.
- **`ClassicHIDDevice.Peer`**: `address`, `device: IOBluetoothDevice`, `hooked: NSObject?` (the CBClassicPeer), `channels: [UInt16: NSObject]`, `fds: [UInt16: Int32]`, `readers: [UInt16: DispatchSourceRead]`, `isReady`, `suspended`, `protocolMode: UInt8`, `lastPointer`, `lastKeyboard`, `disconnectNote`, `deadChecks`, `bondBroken`, `channelRefused`, `forgetHint: Date?`, `readySince: Date?`, `failure: (stage, code?)?`, `writeFailureReported`.
- **`ClassicHIDDevice.PhoneSink`**: `weak link`, `address`. This is the `HIDReportSink` bound to one phone. `sink(for:)` is in the export trie.
- **`ClassicHIDDevice.ConnectResult`**: `ready | unreachable | refused | noPeer | apiMissing`.
- **`InputEngine`**: `sink: HIDReportSink`, `glideMs`, `pressMs`, `dragHz`, `reportGapMs`, `liveGapMs`, `livePending: [(x,y,down)]`, `liveDraining`, `liveButtonDown`, `lastLiveSend`, `keyPending: [(usage, modifiers)]`, `keyDraining`.
- **`BluetoothPairing: NSObject`**: `weak link`, `discoverableBy: DiscoverableResult?`, `keepDiscoverable: Task?`, `pairer: IOBluetoothDevicePair?`, `pairDelegate`.
  - `DiscoverableResult` = `alreadyOn | classicManager | coordinator | preference | failed`
  - `MacPairingResult` = `ready | pairedWithoutKeyboard | unreachable | failed`
- **`PairDelegate`** (private): `NSLock` plus `done: Int32?`. Implements `devicePairingUserConfirmationRequest:numericValue:` and `devicePairingFinished:error:`.
- **`HIDDescriptor`** (enum namespace): `pointerReportID: UInt8`, `keyboardReportID: UInt8`, `bytes: [UInt8]` [C export trie].
- **`PointerReport { buttons: UInt32; x: UInt16; y: UInt16; wheel: Int8 }`**, plus `static maxCoordinate: UInt16` and `payload: [UInt8]` [C].
- **`KeyboardReport { modifiers: UInt8; keys: [UInt8] }`**, plus `payload` [C].
- **`Modifier`** = `control | shift | alternate | command`. `USKeymap` provides `key(named:)`, `usage(for: Character) -> (UInt8, Bool)?` and `namedKeys` [C export trie].

---

## 2. SDP service record (recovered verbatim)

### 2.1 Publishing [C]

**Where.** `ZeptapHID/_shared.c` `shared__fn_10023d02c` (publish).

**Flow.**
1. The record dictionary is built by `BluetoothPairing__fn_10026af68(descriptorBytes, "BTHIDSpike Keyboard/Pointer")`.
2. Keys are converted to `AnyHashable` (`ClassicHIDDevice__fn_10023d30c`) and the dictionary is bridged to an `NSDictionary`.
3. `+[IOBluetoothSDPServiceRecord publishedServiceRecordWithDictionary:]` publishes it.
4. `getServiceRecordHandle:` is read for the log line `SDP HID record published, handle 0x%08X`.
5. On nil: log `SDP publish FAILED (publishedServiceRecord returned nil)` and raise event `sdp_publish_failed`.
6. On success: `isPublished = true`. The record is kept in `ClassicHIDDevice.record` and removed with `removeServiceRecord` (log `SDP record removed`, `ClassicHIDDevice__fn_10023e32c`).

**Who publishes.** On app start, pairing steps, `pairFromMac`, and Bluetooth power-cycle recovery (callers listed in the function header).

### 2.2 Dictionary encoding [C]

The format is the IOBluetooth plist format:

- **Keys** are strings of the form `"XXXX - Name"`. IOBluetooth parses the leading 4 hex digits as the attribute ID.
- **UUIDs** are `Data` of 2 bytes.
- **Typed integers** are dictionaries:
  - `uint16(v)` = `{DataElementType: 1, DataElementSize: 2, DataElementValue: Data([hi, lo])}` (`BluetoothPairing__fn_10026ac94`)
  - `uint8(v)` = `{DataElementType: 1, DataElementSize: 1, DataElementValue: Data([v])}` (`BluetoothPairing__fn_10026ae04`)
- **Strings** are Swift `String`.
- **Booleans** are `Bool` (bridged to an `NSNumber` bool).
- **Sequences** are arrays.

The static UUID byte arrays were read from the binary:

| Static object | Bytes | Meaning |
|---|---|---|
| `0x10048ca28` | `00 11` | HIDP |
| `0x10048ca58` | `01 00` | L2CAP |
| `0x10048ca90` | `11 24` | HID |
| `0x10048cae0` | `10 02` | PublicBrowseGroup |
| `0x10048cb18` | `11 24` | HID |

### 2.3 Attributes [C]

All from `BluetoothPairing__fn_10026af68`.

| Attr | Key string | Value |
|---|---|---|
| 0x0001 | `0001 - ServiceClassIDList` | `[UUID16 0x1124]` (HID) |
| 0x0004 | `0004 - ProtocolDescriptorList` | `[[UUID 0x0100 (L2CAP), uint16 0x0011], [UUID 0x0011 (HIDP)]]` |
| 0x0005 | `0005 - BrowseGroupList` | `[UUID 0x1002]` |
| 0x0006 | `0006 - LanguageBaseAttributeIDList` | `[uint16 0x656E ('en'), uint16 0x006A (UTF-8), uint16 0x0100]` |
| 0x0009 | `0009 - BluetoothProfileDescriptorList` | `[[UUID 0x1124, uint16 0x0101]]` (HID 1.1) |
| 0x000D | `000D - AdditionalProtocolDescriptorLists` | `[[[UUID 0x0100, uint16 0x0013], [UUID 0x0011]]]` |
| 0x0100 | `0100 - ServiceName` | `"BTHIDSpike Keyboard/Pointer"` (a leftover of the prototype "BTHIDSpike") |
| 0x0101 | `0101 - ServiceDescription` | `"Keyboard"` |
| 0x0102 | `0102 - ProviderName` | `"Zeptap"` |
| 0x0200 | `0200 - HIDDeviceReleaseNumber` | uint16 `0x0111` |
| 0x0201 | `0201 - HIDParserVersion` | uint16 `0x0111` |
| 0x0202 | `0202 - HIDDeviceSubclass` | uint8 `0xC0` (combo keyboard + pointing) |
| 0x0203 | `0203 - HIDCountryCode` | uint8 `0x00` |
| 0x0204 | `0204 - HIDVirtualCable` | `true` |
| 0x0205 | `0205 - HIDReconnectInitiate` | `true` |
| 0x0206 | `0206 - HIDDescriptorList` | `[[uint8 0x22 (Report), {DataElementType: 4 (text string), DataElementValue: Data(descriptor)}]]` |
| 0x0207 | `0207 - HIDLANGIDBaseList` | `[[uint16 0x0409, uint16 0x0100]]` |
| 0x0208 | `0208 - HIDSDPDisable` | `false` |
| 0x0209 | `0209 - HIDBatteryPower` | `false` |
| 0x020A | `020A - HIDRemoteWake` | `true` |
| 0x020B | `020B - HIDProfileVersion` | uint16 `0x0101` |
| 0x020C | `020C - HIDSupervisionTimeout` | uint16 `0x0C80` (3200 slots × 0.625 ms = 2 s) |
| 0x020D | `020D - HIDNormallyConnectable` | `true` |
| 0x020E | `020E - HIDBootDevice` | `true` |

### 2.4 HID report descriptor (124 bytes) [C]

**Source.** A hex string literal in `ClassicHIDDevice__fn_100256b48`, decoded to bytes by `Modifier__fn_100258094` (a hex→`[UInt8]` helper) into global `DAT_1004a6378` with `swift_once`.

```
05010906a1018501050719e029e71500250175019508810295017508810395057501050819012905910295017503910395067508150025650507190029658100c0
05010902a10185020901a10005091901292015002501952075018102050109300931150026ff7f75109502810209381581257f750895018106c0c0
```

Decoded:

```
05 01        Usage Page (Generic Desktop)
09 06        Usage (Keyboard)
a1 01        Collection (Application)
85 01          Report ID (1)                       ← keyboard
05 07          Usage Page (Keyboard/Keypad)
19 e0 29 e7    Usage Min/Max (LeftCtrl..RightGUI)
15 00 25 01    Logical 0..1
75 01 95 08    Size 1, Count 8
81 02          Input (Data,Var,Abs)                ← modifier byte
95 01 75 08
81 03          Input (Const)                       ← reserved byte
95 05 75 01
05 08 19 01 29 05
91 02          Output (Data,Var,Abs)               ← 5 LEDs
95 01 75 03
91 03          Output (Const)                      ← LED padding
95 06 75 08 15 00 25 65
05 07 19 00 29 65
81 00          Input (Data,Array)                  ← 6 key slots
c0           End Collection
05 01        Usage Page (Generic Desktop)
09 02        Usage (Mouse)
a1 01        Collection (Application)
85 02          Report ID (2)                       ← pointer
09 01          Usage (Pointer)
a1 00          Collection (Physical)
05 09 19 01 29 20   Buttons 1..32
15 00 25 01 95 20 75 01
81 02            Input (Data,Var,Abs)              ← 32 button bits (UInt32)
05 01 09 30 09 31   X, Y
15 00 26 ff 7f      Logical 0..32767
75 10 95 02
81 02            Input (Data,Var,Abs)              ← ABSOLUTE 16-bit X, Y
09 38            Usage (Wheel)
15 81 25 7f 75 08 95 01
81 06            Input (Data,Var,Rel)              ← relative wheel Int8
c0
c0
```

**Key fact [C].** The pointer is a Generic-Desktop Mouse with **absolute X/Y over 0..0x7FFF**, not a relative mouse and not a digitizer. This is why there is **no acceleration compensation, no homing or corner-reset, and no per-model calibration** anywhere in InputEngine. Every report carries an absolute position (§5).

### 2.5 Class of Device [C]

**Where.** `_shared.c` `shared__fn_10024c2b8`.

**What it does.**
1. Read `IOBluetoothHostController.defaultController.classOfDevice`.
2. Call `setClassOfDevice:0x002540 forTimeInterval:seconds`.
3. Log `CoD 0x%06X -> 0x002540 for %.0fs, result %d`.

**Duration.** Every caller passes `0x4066800000000000` = **180.0 s** (PairingSteps, AppModel, ZeptapApp, DevStatusView, `pairFromMac`).

**Decoding 0x002540.**
- Major class = 0x05 (Peripheral).
- Minor class = 0x40 (keyboard only; this is not combo, unlike SDP subclass 0xC0).
- Service bit 13 = Limited Discoverable.

**Failure events.** `advertise_failed` with stage `host_controller` or `class_of_device`. `advertiseAs…(seconds:)` is in the export trie.

**Why [I].** A Mac normally advertises as a computer. Temporarily advertising as a keyboard makes the iPhone's Bluetooth settings show "this Mac" as an input device and accept it as a HID peripheral.

---

## 3. How it uses IOBluetooth and the private CoreBluetooth layer

### 3.1 Public IOBluetooth used [C]

The import list (`_meta/externals.tsv`) is small:
- `IOBluetoothHostController`: `defaultController`, `powerState`, `classOfDevice`, `setClassOfDevice:forTimeInterval:`
- `IOBluetoothSDPServiceRecord`: `publishedServiceRecordWithDictionary:`, `getServiceRecordHandle:`, `removeServiceRecord`
- `IOBluetoothDevice`:
  - `deviceWithAddressString:`, `pairedDevices`, `nameAsString`, `addressString`
  - `isConnected`, `openConnection:` (async, target gets `connectionComplete:status:`), `closeConnection`
  - `registerForConnectNotifications:selector:`, `registerForDisconnectNotification:selector:`
- `IOBluetoothDevicePair`: `pairWithDevice:`, `setDelegate:`, `start`, `replyUserConfirmation:`

**What is not used [C].** It never calls the public `openL2CAPChannelSync/Async:withPSM:`, `IOBluetoothL2CAPChannel` writes, or `registerForL2CAPChannelOpenNotifications`. None of these selectors appear in the binary.

**L2CAP is done through private CoreBluetooth classes, reached by name at runtime:**

| Class / selector | Use | Where |
|---|---|---|
| `NSClassFromString("CBClassicPeer")` | per-iPhone classic peer object in bluetoothd's client lib | `ClassicHIDDevice__fn_100243eb4` |
| swizzle `-[CBClassicPeer handleL2CAPChannelOpened:]` | the new IMP first calls `setConnectL2CAPCallback:` / `setDisconnectL2CAPCallback:` with Zeptap's global blocks on that peer, then calls the original IMP. Every incoming channel then reaches Zeptap. Log `swizzled -[CBClassicPeer handleL2CAPChannelOpened:]` | `__fn_100243eb4`, block → `__fn_100255524` → `__fn_1002558f8` |
| `-[IOBluetoothDevice classicPeer]` (via `performSelector:`) | gets the CBClassicPeer for a device | `ClassicHIDDevice__fn_100244324` (hookPeer), `__fn_100254e14` (also reads `pairingState`) |
| `-[CBClassicPeer setConnectL2CAPCallback:]`, `setDisconnectL2CAPCallback:` | block `(channel, NSInteger error)`, dispatched to the main queue | `__fn_100244324`, `__fn_1002447a8` |
| `-[CBClassicPeer openL2CAPChannel:]` with PSM `0x11` then `0x13` | Mac-initiated (re)connection of the HID channels; IMP fetched with `methodForSelector:` | `__fn_100246e74`, `__fn_1002473dc`, `__fn_1002476a0`, `__fn_100247ae4` |
| KVC on the channel object: `valueForKey:"PSM"` (NSNumber→UInt16), `valueForKey:"socketFD"` (NSNumber→Int32), `peer.addressString` | gets a raw socket fd per channel | `ClassicHIDDevice__fn_10024218c`, `__fn_1002555f0` |
| `IOBluetoothCoreBluetoothCoordinator.sharedInstance` and `.classicManager` | discoverability (§4.1), pairing-request hook (§4.2), `unpairPeer:` | `BluetoothPairing.c` |
| `CBPairingAgent respondToPairingRequest:type:accept:data:` | swizzled, for logging only (`pairing response: type … accept= …`) | `BluetoothPairing__helper_1002698d4`, `__fn_1002679c0` |
| `dlopen(".../IOBluetooth.framework/IOBluetooth")` + `dlsym IOBluetoothPreferenceSetDiscoverableState`, `IOBluetoothPreferenceSetBluetoothPrefPaneOpen`, `IOBluetoothPreferenceGetDiscoverableState` | discoverable fallback | `BluetoothPairing__helper_10026a088` |

**OS gate [C].** `ClassicHIDDevice__fn_1002484e0` (openACL) checks `isOSVersionAtLeast(15,0,0)` / variant `(18,0,0)`, then picks a code path.

### 3.2 Channel open → raw socket [C]

**Where.** `ClassicHIDDevice__fn_10024218c`, the connect callback.

```
onL2CAPConnect(channel, error):
  if channel == nil:
      log "connect callback with nil channel, error <e>"
      if exactly one connect is pending: peer.channelRefused = true
          peer.failure = (control has fd ? "interrupt_refused" : "control_refused", "<e>")
      return
  psm = channel.valueForKey("PSM").unsignedShortValue
  fd  = channel.valueForKey("socketFD").intValue  (or -1)
  peer = peers[normalize(channel.peer.addressString)]
  if peer == nil: log "channel open from an unknown phone, psm <psm>"; return
  log "CB channel OPEN psm=0x%02X fd=%d error=%ld peer=%@"
  if error != 0: peer.failure = (psm==0x11 ? "control_error" : "interrupt_error", "<e>"); return
  if peer.fds[psm] exists: cancel old reader, close(old fd)
  peer.channels[psm] = channel
  dfd = dup(fd)
  getsockopt(dfd, SOL_SOCKET, SO_TYPE)            // logged: STREAM=1 DGRAM=2 RAW=3 SEQPACKET=5
  setsockopt(dfd, SOL_SOCKET, SO_NOSIGPIPE(0x1022), 1)
  log "psm=0x%02X socket type=%d (%@) dupFD=%d"
  peer.fds[psm] = dfd
  reader = DispatchSource.makeReadSource(fd: dfd, queue: .main) → onReadable(psm)
  peer.readers[psm] = reader; reader.resume()
  if peer.fds has 0x11 and 0x13:
      peer.isReady = true; peer.suspended = false
      peer.readySince = now; peer.writeFailureReported = false
      log "HID link READY via CBClassicPeer: <name>"
      zeptapAddresses += address            // persisted in UserDefaults "zeptapPhones"
      registerForDisconnectNotification(basebandDisconnected:device:)
      recompute readyAddresses / isReady
```

### 3.3 Reading (host → device) [C]

**Where.** `ClassicHIDDevice__helper_1002494ac` and `__helper_100249aac`.

**Read path.**
- `read(fd, buf, 1024)`.
- If `n <= 0`: log `: read ended psm=0x.. n= errno=`, cancel the reader and remove it.
- Data on the interrupt channel is only logged (`intr <- …`). This covers LED output reports.
- On the control channel (PSM 0x11), the first byte's high nibble is the HIDP transaction type and the low nibble is its parameter.

**Control-channel replies** (static reply arrays read from the binary):

| HIDP type (hdr>>4) | Name | Zeptap reply / action |
|---|---|---|
| 0x0 | HANDSHAKE | (default) `03` (ERR_UNSUPPORTED_REQUEST) |
| 0x1 | HID_CONTROL | param 3 SUSPEND → `peer.suspended=true`; 4 EXIT_SUSPEND → `false`; 5 VIRTUAL_CABLE_UNPLUG → drop link, reason `virtual_cable_unplug`. No reply. |
| 0x4 | GET_REPORT | if type (hdr&3)==1 (Input): id 1 → `A1 01` + last keyboard report; id 2 → `A1 02` + last pointer report; other id → `02` (ERR_INVALID_REPORT_ID). Non-input type → `03`. |
| 0x5 | SET_REPORT | if the whole message == `53 41` (Feature, id 0x41), set `peer.forgetHint = now`. Always reply `00` (SUCCESSFUL). |
| 0x6 | GET_PROTOCOL | `A0 <protocolMode>` |
| 0x7 | SET_PROTOCOL | `protocolMode = hdr&1` (0 boot, 1 report); log `SET_PROTOCOL boot|report`; reply `00` |
| 0x8 | GET_IDLE | `A0 00` |
| 0x9 | SET_IDLE | `00` |
| 0xA | DATA | ignored |
| others | – | `03` |

Static reply arrays [C]:

| Address | Bytes |
|---|---|
| `0x10048c150` | `03` |
| `0x10048c180` | `00` |
| `0x10048c1b0` | `A0 00` |
| `0x10048c1e0` | `00` |
| `0x10048c210` | `53 41` (compare value) |
| `0x10048c240` | `00` |
| `0x10048c270` | `03` |
| `0x10048c2a0` | `02` |

`53 41` is iOS's "forget this device" hint [I]. §6 explains why.

### 3.4 Writing (device → host) [C]

**Where.** `ClassicHIDDevice__helper_10024b988`.

**Report bytes** (all on the **interrupt PSM 0x13**):
- **Pointer** = `A1 02 | buttons u32 LE | x u16 LE | y u16 LE | wheel i8`. That is 11 bytes. Built by `__helper_1002567b4` with the static header `A1 02`. Callers: `__fn_10024194c`, `__fn_100241b44`, `__helper_10024ddec`.
- **Keyboard** = `A1 01 | modifiers | 00 | k1..k6` (padded with 0, at most 6 keys). That is 10 bytes. Built by `__helper_100256854` with the header `A1 01`. Caller: `__helper_10024dfe8`.
- Before sending, the peer's `lastPointer` / `lastKeyboard` are updated. GET_REPORT answers from them.

**Send algorithm:**

```
send(peer, psm, bytes):
  fd = peer.fds[psm] else return
  deadline = now + 0.5 s
  loop:
    n = sendmsg(fd, {iov=[bytes]}, MSG_DONTWAIT(0x80))
    if n == len: if traceWrites log "tx psm=0x.. <hex>"; return
    if n < 0 and errno == EAGAIN(35) and now < deadline: usleep(2000); continue
    break
  log ": sendmsg failed psm=0x.. n= errno="
  if errno in {EPIPE 32, ENOTCONN 57, ECONNRESET 54}:   // static 0x10048c310: 20 00 00 00 39 00 00 00 36 00 00 00
      dropLink(peer, reason "write_failed", {errno, psm})
  else if !peer.writeFailureReported: event "write_failed" {errno, psm, short}; writeFailureReported = true
```

### 3.5 Link teardown [C]

**Where.** `ClassicHIDDevice__fn_1002480dc` (dropLink).

**Steps.**
1. Cancel every reader and `close` every fd.
2. Clear `channels` and `fds`.
3. Unregister the disconnect notification.
4. Set `isReady = false` and recompute readiness.
5. If the peer was ready, emit `link_down` with `reason` and `up_seconds` (`__helper_10024a328`).
6. Call `onLinkDown(address)`.

**Drop reasons seen [C].**
- `virtual_cable_unplug`
- `write_failed`
- `half_open`
- `baseband_down` ("baseband link went down")
- `baseband_gone` ("baseband link gone")
- `power_off` ("Bluetooth was switched off")
- `removed` ("removed from this Mac")
- `channel_closed` (`CB channel CLOSED psm=0x%02X error=%ld peer=%@`, `__fn_100243754`)

---

## 4. Pairing, discoverability and reconnection

### 4.1 Making the Mac discoverable [C]

**Where.** `BluetoothPairing.c` `__fn_100262e9c` / `__fn_100263c6c` / `__fn_1002648f0` (makeDiscoverable), helper `__helper_10026a088`.

**Strategy order.** The static byte array at `0x10048c758` is `01 03 02`. The strategies are tried in that order:

1. **classicManager** (1): `IOBluetoothCoreBluetoothCoordinator.sharedInstance.classicManager` gets `setBTDiscoverable:YES`, then `setBTConnectable:YES`. To turn off: `setBTDiscoverable:NO`, then the coordinator's `updateDiscoverableState:NO`.
2. **preference** (3): `dlsym IOBluetoothPreferenceSetBluetoothPrefPaneOpen(1)`, then `IOBluetoothPreferenceSetDiscoverableState(1)`. This is the old trick: macOS stays discoverable while the Bluetooth pane is "open".
3. **coordinator** (2): `sharedInstance.updateDiscoverableState:YES`, falling back to `setIsDiscoverable:YES`.

**Checking it worked.** After each attempt it polls up to 6 times, every **500 ms**. The read uses two sources: `isDiscoverable` KVC (`__fn_100262a14`) and `system_profiler SPBluetoothDataType -json` → `controller_properties.controller_discoverable == "attrib_on"` (`__fn_100261b04`). Result `alreadyOn` if it was already discoverable. If every strategy fails: `couldn't make this Mac discoverable` / `failed`.

**Keep-alive.** The `keepDiscoverable` task wakes every **5 s**. If macOS turned discoverable off, it re-applies the same strategy and logs `pairing: macOS switched discoverable off, applying again` (`__fn_1002658c8`). `endDiscoverable()` cancels it and logs `discoverable off`.

**Report.** `discoverableReport()` returns e.g. `controller=… (preference=… coordinator=…, flags only) heldBy=…` (`__fn_100262738`).

### 4.2 Pairing flows

**Phone-initiated pairing** (the normal path) [C strings / I flow]:
1. App publishes SDP, sets CoD 0x002540 for 180 s and makes the Mac discoverable.
2. It tells the user "on the iPhone open Settings > Bluetooth and tap this Mac". This exact text is a DebugConsole literal.
3. `expect(from: address, seconds:)` records the expected iPhone address with a deadline (`__fn_100265c84`; DebugConsole logs `…'s pairing request for 180 s`). `stopExpecting()` clears it (`__fn_100266080`).
4. The iPhone's address is known from USB lockdown: `MDDevice` reads the lockdown key `BluetoothAddress` (`MDDevice__fn_100296b3c`) [C string].
5. macOS bluetoothd handles SSP (numeric comparison). Zeptap never generates link keys itself.

**Pairing-request hook** [C]: `BluetoothPairing__helper_100260f08`.
- It swizzles `-[IOBluetoothCoreBluetoothCoordinator pairingAgent:peerDidRequestPairing:type:passkey:]` and logs `pairing: answering pairing requests for Zeptap's phones`.
- Its replacement (`__fn_1002661bc` → decision `__helper_10026a518`):
  - **In `connectingSet`:** if the peer's address is in the "currently connecting" set (`DAT_10048ca08`, filled by `connect()`), it calls `respondToPairingRequest:peer type:t accept:NO data:` directly. The address is added to `bondBrokenSet` (`DAT_10048ca18`), `peer.bondBroken = true` (offset 0x78), event `pairing_request {decision: refused_broken_bond, type}`, log `<name>: asked to pair again while connecting, its pairing with this Mac is broken`.
  - **Otherwise:** decision = 2, and the original macOS handler runs (normal pairing UI / auto-accept).
- **Meaning [I].** If Zeptap tries to reconnect HID and the phone answers with a fresh pairing request, the phone has lost the bond. Zeptap refuses rather than silently re-pairing in the background, and reports `bond_broken` so the UI asks the user to re-pair.
- **Fallbacks.** If the coordinator class is missing: `no coordinator, pairing requests stay with macOS`, event `hook_failed {missing}`.

**Mac-initiated pairing** `pairFromMac(address:timeout:)` [C]: `BluetoothPairing_MacPairingResult__fn_100267e58` / `__fn_10026836c` / `__fn_1002688fc`, `PairDelegate.c`.
1. `IOBluetoothDevice(addressString:)`, publish SDP, CoD 0x002540 for 180 s.
2. `IOBluetoothDevicePair(device)`, set `delegate = PairDelegate`, `start`.
3. `devicePairingUserConfirmationRequest:` → `replyUserConfirmation:YES` (auto-accept the numeric comparison).
4. A timeout uses `asyncAfter` → `kIOReturnTimeout`.
5. `devicePairingFinished:error:` resumes the continuation. Log `pairing with %@ finished: 0x%08X`.
6. Result:
   - status 4 or `kIOReturnTimeout` → `unreachable`
   - other non-zero status → `failed`
   - status 0 → wait up to **8.0 s** for the HID link to be ready (`shared__fn_100244e84(8.0, …)`):
     - ready → `ready`
     - not ready → `ClassicHIDDevice__fn_10024cef0` (**unpairs the phone again**) → `pairedWithoutKeyboard` (event value `paired_without_keyboard`)
   - event `mac_pairing {result, code}`
   - [C] `MacPairingResult__fn_10026836c` / `__fn_1002688fc`

**Unpairing** [C]: `ClassicHIDDevice__fn_10024cef0`, `BluetoothPairing__fn_100260ca8`.
- `IOBluetoothCoreBluetoothCoordinator.sharedInstance.unpairPeer:(device.classicPeer)`, logging `removed from this Mac`.
- If unavailable: `unpair: no way to remove the pairing on this macOS`.

### 4.3 Connect / reconnect (Mac opens the L2CAP channels) [C]

**Where.** `ClassicHIDDevice.connect(address:timeout:) async -> ConnectResult` (`__fn_10024543c`) and `openViaPeer` (`__fn_100246e74` etc.).

```
connect(address, timeout):
  connectingSet += address
  r = openViaPeer(address)                    // see below
  poll every 100 ms until peer.isReady or deadline (__fn_100245f18 / __fn_100246434):
     if bondBrokenSet ∋ address → refused (failure "bond_broken")
     if channelRefused → refused
  on timeout: failure "control_timeout" or "interrupt_timeout" → unreachable
  log ": connect -> <result> at <stage> <code>", event "connect" {result, role, stage, code}

openViaPeer(address):
  peer.channelRefused = false; peer.failure = nil
  hookPeer(address)       // device.classicPeer; setConnect/DisconnectL2CAPCallback
  if no classicPeer → failure "classic_peer" → noPeer
  if peer.fds not empty (half-open) → dropLink("half_open"); device.closeConnection(); sleep 1 s; retry
  if !device.isConnected → openACL(timeout 15 s): device.openConnection(target) → connectionComplete:status:
        log "openConnection %@ -> 0x%08X"; status != 0 → unreachable
  classicPeer.openL2CAPChannel(0x11)          // methodForSelector; missing → failure "open_channel_api" → apiMissing
  log ": peer openL2CAPChannel:0x11 sent"
  wait up to 1.5 s, polling every 40 ms, for fds[0x11]
  if still missing log ": control channel not open yet, asking for interrupt anyway"
  classicPeer.openL2CAPChannel(0x13); log ": peer openL2CAPChannel:0x13 sent"
```

**Reconnection triggers [C].**
- `watchConnections()` registers `+[IOBluetoothDevice registerForConnectNotifications:selector:basebandConnected:device:]` (`__fn_10024ac00`; failure event `watch_failed`).
- On **basebandConnected** for an address in `zeptapAddresses`, when HID is not ready and no connect is running: log `: baseband link up, HID link down`, event `phone_appeared`, call `onPhoneAppeared(address)`. The app then calls `connect` (`__helper_10024ad54`).
- On **basebandDisconnected**: dropLink `baseband_down` (`__helper_10024b2c8`).
- `checkLinks()` and `deadChecks` exist. Exact thresholds were not recovered [I: a periodic liveness probe].
- `HIDReconnectInitiate = true` in SDP lets the iPhone initiate too [I].

**Bluetooth power cycle [C].** `__fn_10024b6d0` (`resetAfterPowerCycle`):
1. dropLink every peer with `power_off`.
2. Clear `peer.hooked`.
3. Re-publish SDP and re-hook peers.

**Phone forgot this Mac [C].** In `__helper_10024a328` on link-down: if `forgetHint` (the SET_REPORT `53 41` above) is under **3.0 s** old, reason = `phone_forgot`, log `<name> seems to have forgotten this Mac`, call `onPhoneForgot(address)`.

### 4.4 AssistiveTouch (app layer, not ZeptapHID) [C strings, partly I]

- **The pointer only works with AssistiveTouch on** (iOS rule). Strings: `Required for the pointer Zeptap taps with`, `supervisor: AssistiveTouch is off on …`.
- **Zeptap turns AssistiveTouch on over USB via lockdown.**
  - `MDDevice.setAssistiveTouch(_:udid:)` writes the domain `com.apple.Accessibility`, key `AssistiveTouchEnabledByiTunes` = true (`MDDevice__fn_100295f04`, `__fn_1002962dc` log `lockdown: AssistiveTouch -> …`, `__fn_100296ad4`/`__fn_100296b08`).
  - The app tracks `assistiveTouchTurnedOnByZeptap: Set<String>` so it can turn it back off [I].
- **Pointer verification** (`AppModel__fn_100198488`, "pointer test") [C coordinates]:
  - `move(0.5, 0.4)` = point A, then `move(0.5, 0.6)` = point B. These are InputEngine `move` calls (`AppModel__helper_100198118`, `__fn_100198304`).
  - It compares changed pixels in the captured screen at A, B and a control point (0.5, 0.15).
  - Log `pointer test: changed px at A= … B= … control=`.
  - UI strings: `Zeptap can move the pointer on your iPhone` / `Couldn't see the pointer. Check AssistiveTouch is on and the iPhone is unlocked.`
- **Hiding the floating AssistiveTouch button** (`_hidingAssistiveTouchMenu`, `@AppStorage autoHideAssistiveTouchMenu` / `_autoHideMenu`, `menuHideAttempts`, `nextMenuHide`, `assistiveTouchMenuHidden`).
  - Setting text: "Hide the AssistiveTouch button automatically — When the iPhone is idle, Zeptap opens Settings on it and turns off Always Show Menu."
  - It is a scripted UI automation run through InputEngine + OCR (`ZeptapApp__fn_100194f08`, `__fn_10019519c`, `ActivityItem__fn_1001992a8…__fn_100199b68`):
    1. `spotlight()` (Cmd+Space)
    2. type `Always Show Menu`
    3. tap the Settings result ("assistivetouch: opening the setting from Spotlight")
    4. OCR-find the "Always Show Menu" row and its switch state ("Always Show Menu is …")
    5. tap to turn it off
    6. go home
  - Failure strings: `Spotlight didn't open`, `no Settings result in Spotlight`, `Always Show Menu row not found`, `couldn't be turned off`.
  - Scheduler [C] (`Supervisor` fields; `ZeptapApp__fn_10020bdfc`): it runs only when all of these hold:
    - `UserDefaults autoHideAssistiveTouchMenu` is true
    - the phone has been idle for **> 15 s**
    - `now >= nextMenuHide`
    - `menuHideAttempts[phone] <= 2` (at most 3 tries per phone)
  - Each run increments the attempt count and sets `nextMenuHide = now + 120 s`.
  - With Always Show Menu off, AssistiveTouch stays enabled (so the pointer works) but the floating button only appears when a pointer device is not connected [I, iOS behaviour].
  - DebugConsole command: `hidemenu (turn off AssistiveTouch Always Show Menu)`.

---

## 5. InputEngine: fractions → HID reports

### 5.1 Defaults [C]

Set in `InputEngine__init_258b38` / `__helper_100258bd8`:

| field | offset | default |
|---|---|---|
| glideMs | 0x20 | **250** |
| pressMs | 0x28 | **120** |
| dragHz | 0x30 | **125.0** |
| reportGapMs | 0x38 | **50** |
| liveGapMs | 0x40 | **20** |

DebugConsole can change them: `set glide|press|gap <ms>`.

### 5.2 Coordinate mapping [C]

`Modifier__fn_100258290` (this is `PointerReport(x:y:buttons:)`):

```
toAxis(f) = f > 0 ? UInt16(Int(min(f, 1.0) * 32767.0)) : 0     // truncation, clamp 0..1
PointerReport(x,y,buttons) = {buttons, x: toAxis(x), y: toAxis(y), wheel: 0}
```

- Input fractions come from ToolRunner as `px / screenshotWidth`, `py / screenshotHeight` (`ToolRunner__helper_10028b3d8`).
- The iPhone maps 0..32767 linearly onto its screen. No per-model table is involved.
- `DeviceAssets/manifest.json` holds only frame art, colours, swatches and a `screen` rect locating the screen inside the bezel image. These are used for drawing. No ZeptapHID function references DeviceAssets.

**Not present (confirmed absent).**
- No relative deltas, acceleration curve, corner homing or "slam to 0,0" trick. The absolute descriptor makes them unnecessary.
- The wheel is always sent as 0 by every InputEngine path (the sendPointer second arg is literal 0). No caller builds a non-zero wheel. Scrolling is done only with `drag`/`flick`.
- Mac trackpad scroll and pinch over the mirror canvas go to `CanvasEvents.CatcherView.onScroll` / `onZoom` (`_CanvasEvents_in_…c`). Cmd+scroll and magnify are zoom. Where `onScroll` ends up was not traced, but it does not reach a wheel report [I].

### 5.3 Gestures (pseudocode) [C timings]

`send(x,y,b)` = `sink.sendPointer(PointerReport(x,y,b))`. All waits are `Task.sleep`.

```swift
func move(_ p: (x,y)) async {                    // 0x100258ca4
  send(p, 0); sleep(reportGapMs) }

func tap(_ x, _ y, count: Int) async {           // 0x100258f60/0x100258fd8…0x100259b98; tool tap→count 1, double_tap→2
  send(x,y,0); sleep(glideMs)                    // hover first so iOS registers the pointer position
  for i in 0..<count {
    send(x,y,1); sleep(pressMs)
    send(x,y,0)
    if i < count-1 { sleep(90 ms) }              // inter-tap gap for double tap
  }
  sleep(reportGapMs) }

func longPress(_ x, _ y, ms: Int) async {        // 0x100259bc8 (tool long_press: duration_ms)
  send(x,y,0); sleep(glideMs)
  send(x,y,1); sleep(ms)
  send(x,y,0); sleep(reportGapMs) }

func drag(from a, to b, durationMs d, holdFirstMs h, settleMs s) async {   // 0x10025a1a8 → 0x10025a228…0x10025ae38
  send(a,0); sleep(glideMs)
  send(a,1); sleep(h)
  steps = max(2, Int(Double(d)/1000 * dragHz))   // literally: if steps < 3 { steps = 2 }
  for i in 1...steps {
    t = Double(i)/Double(steps)
    e = t < 0.5 ? 2*t*t : 1 - pow(2 - 2*t, 2)/2  // easeInOutQuad
    send(a + (b-a)*e, 1); sleep(UInt64(1000/dragHz) ms)   // 8 ms at 125 Hz
  }
  sleep(s)                                        // hold still at the end → kills momentum
  send(b,0); sleep(reportGapMs) }

func flick(from a, to b) async {                 // shared__fn_10025ae68 → 0x10025aee4…0x10025bb3c
  send(a,0); sleep(glideMs)
  send(a,1); sleep(30 ms)
  steps = max(2, Int(dragHz * 0.09))             // ≈11 steps ≈ 90 ms total
  for i in 1...steps { e = easeInOutQuad(i/steps); send(a+(b-a)*e, 1); sleep(1000/dragHz ms) }
  sleep(0)                                        // yield; release immediately → momentum
  send(b,0); sleep(reportGapMs) }

func back() async { await flick(from: (0.005, 0.5), to: (0.45, 0.5)) }   // 0x10025bb6c; tool "back" passes the same constants
```

- **MCP `flick`** (ToolRunner): `to = from ± 0.3` on the axis of `direction` (`up` → y−0.3, `down` → y+0.3, `left` → x−0.3, else x+0.3), clamped to 0..1.
- **MCP `drag`**: the default 800 ms "has no momentum (content moves ~0.85× the drag)" (tool description).
- **Possible park move** [C constants, I purpose]: one continuation chain (`0x10025bcd4…0x10025bfe4`) does `sleep(reportGapMs); send(0.0, 0.55, 0); sleep(reportGapMs)`. Its entry point was not pinned. It is probably used after a gesture or the passcode flow to move the pointer to the left edge, out of the way.

### 5.4 Live (mirror) input queues [C]

These are used when a human drives the phone from the Mac mirror view. Export names: `livePointer(_:_:down:)`, `liveKey(_:modifiers:)`.

```
livePointer(x,y,down): livePending.append((x,y,down)); if !liveDraining { liveDraining = true; Task { drain() } }
drainPointer():                                   // 0x10025c3c0…0x10025d04c
  while let (x,y,down) = livePending.popFirst():
    if down != liveButtonDown:                    // button edge: never closer than reportGapMs to the previous report
        wait = reportGapMs - ms(now - lastLiveSend); if wait > 0 sleep(wait)
    send(x,y,down); lastLiveSend = now; liveButtonDown = down
    sleep(liveGapMs)                              // 20 ms pacing ⇒ ≤50 reports/s
  liveDraining = false

liveKey(usage, mods): keyPending.append; same drain pattern (0x10025d5b0…0x10025e2bc):
  if usage == 0 || mods == 0: sendKeyboard(mods, [usage]) else { sendKeyboard(mods, []); sleep(reportGapMs); sendKeyboard(mods,[usage]) }
  sleep(reportGapMs) … finally sendKeyboard(0, []) when the queue is empty
```

A related app string: `mirror: mouse-up never arrived, releasing the pointer`. This is a watchdog in the mirror view [C string].

### 5.5 Keys, typing and hotkeys [C]

**`key(_ usage: UInt8, modifiers: UInt8) async`** (`shared__fn_10025e300` → `InputEngine__fn_10025e37c…__fn_10025eb84`):

```
if mods != 0 { sendKeyboard(mods, []); sleep(reportGapMs) }   // press modifiers first
sendKeyboard(mods, [usage]); sleep(reportGapMs)
sendKeyboard(mods, []);      sleep(reportGapMs)
if mods != 0 { sendKeyboard(0, []); sleep(reportGapMs) }
```

**Modifier bits.** `0x8040201 >> (m*8)`: control `0x01`, shift `0x02`, alternate `0x04`, command `0x08`. These are left-hand modifiers (`KeyboardReport__fn_100256f3c`). Name parsing (`KeyboardReport__fn_100256cd8`): `ctrl|control`, `shift`, `alt|option|alternate`, `cmd|command`.

**Fixed hotkeys** (`InputEngine__fn_1002600ac…__fn_1002602c8`, each `key(usage, mods)`):

| API | usage | mods | meaning on iOS |
|---|---|---|---|
| `home()` | 0x0B (h) | 0x08 | **Cmd+H → Home Screen** (also closes Spotlight, Control Center, overlays) |
| `spotlight()` | 0x2C (space) | 0x08 | **Cmd+Space → Spotlight** |
| `escape()` | 0x29 | 0 | Esc. Tool `dismiss` sends Escape (description says "twice") |
| `selectAll()` | 0x04 (a) | 0x08 | Cmd+A |
| `enter()` | 0x28 | 0 | Return |
| `backspace()` | 0x2A | 0 | Delete |

- **App switcher: absent.** There is no app-switcher hotkey, tool or string in this version [C by absence].
- **`open_app`** is Spotlight + type name + tap the OCR'd result. That is ToolRunner logic.
- **`lock`/`unlock`** need USB (lockdown) plus a passcode typed over HID ("Not connected to the iPhone over Bluetooth, so Zeptap can't type the passcode").

**Named keys** (`Modifier__fn_100257418`; table read from `0x10048c468`, 15 entries):

| Names | Usage |
|---|---|
| `enter`, `return` | 0x28 |
| `escape`, `esc` | 0x29 |
| `backspace` | 0x2A |
| `tab` | 0x2B |
| `space` | 0x2C |
| `right`, `arrow_right` | 0x4F |
| `left`, `arrow_left` | 0x50 |
| `down`, `arrow_down` | 0x51 |
| `up`, `arrow_up` | 0x52 |

`key(named:)` (`Modifier__fn_1002575c4`) checks that table first. Otherwise it accepts one character via `usage(for:)`.

**`usage(for: Character) -> (usage, shift)?`** (`Modifier__fn_1002583a4`). Only single-scalar ASCII is accepted:

```
'a'…'z' → c - 0x5D (0x04…0x1D)          'A'…'Z' → c - 0x3D, shift
'1'…'9' → c - 0x13 (0x1E…0x26)          '0' → 0x27
table (Modifier__fn_10025706c, value = usage | shift<<8):
  '\n'→28 (first entry; char inferred)  '\t'→2B (inferred)  ' '→2C
  '-'→2D '_'→2D+S  '='→2E '+'→2E+S  '['→2F '{'→2F+S  ']'→30 '}'→30+S  '\\'→31 '|'→31+S
  ';'→33 ':'→33+S  '\''→34 '"'→34+S  '`'→35 '~'→35+S  ','→36 '<'→36+S  '.'→37 '>'→37+S
  '/'→38 '?'→38+S  '!'→1E+S '@'→1F+S '#'→20+S '$'→21+S '%'→22+S '^'→23+S '&'→24+S '*'→25+S '('→26+S ')'→27+S
else → nil (0x200 sentinel)
```

**`type(_ text) async -> String`** (unsupported chars, or "") (`InputEngine__fn_10025ebb4` → `__fn_10025ec30…`; also `typeDeliberately(_:holdMs:gapMs:)`):

```
bad = text.filter { usage(for:$0) == nil }       // ClassicHIDDevice__fn_10026096c
if !bad.isEmpty { return bad }                   // ToolRunner: "Nothing typed: unsupported characters … Only US-keyboard ASCII can be typed."
sendKeyboard(0, [])
for ch in text:
   (u, shift) = usage(for: ch)
   if shift && previous was shift: sendKeyboard(0x02, [u])
   else if shift: sendKeyboard(0x02, []); sleep(gap); sendKeyboard(0x02, [u])   // stage Shift first
   else: sendKeyboard(0, [u])
   sleep(gap); sendKeyboard(shift ? 0x02 : 0, []); sleep(gap)                   // release key (keep shift if next needs it)
sendKeyboard(0, []); sleep(reportGapMs)
```

- `gap` = `reportGapMs` (50 ms), or the caller's `gapMs`/`holdMs` in `typeDeliberately`. That variant is used for passcodes [I].
- The exact shift-carry branch structure was simplified here. The decomp shows the "stage Shift before the shifted key" and "release with 0" pattern [C].
- **There is no Unicode path: no Alt codes and no pasteboard.** The tool tells the agent that only US ASCII is supported. The passcode sheet says "Zeptap can only type letters, digits and symbols from a US keyboard."

---

## 6. Error handling and the failure modes it guards against

| Failure mode | Guard | Where |
|---|---|---|
| macOS refuses to publish SDP | event `sdp_publish_failed`, `isPublished=false`; re-publish on power cycle | `shared__fn_10023d02c` |
| No host controller / CoD rejected | `advertise_failed {stage}` | `shared__fn_10024c2b8` |
| macOS keeps switching discoverable off | 3 strategies + system_profiler check + 5 s keep-alive re-apply | BluetoothPairing §4.1 |
| Private class or selector missing on a future macOS | `NSClassFromString`/`respondsToSelector`/`methodForSelector` checks; events `hook_failed {missing}`; `ConnectResult.apiMissing` / `noPeer` | everywhere |
| Phone lost its bond (it asks to pair again while Zeptap reconnects) | refuse the pairing request, `bondBroken`, result `refused`/`bond_broken` | §4.2 |
| Phone "Forget This Device" | SET_REPORT `53 41` hint + link-down within 3 s → `phone_forgot`, `onPhoneForgot` | `__helper_100249aac`, `__helper_10024a328` |
| Half-open HID (only one channel, or stale fds) | drop, `closeConnection`, wait 1 s, reopen | `__fn_100246e74` |
| Control channel slow | ask for interrupt anyway after 1.5 s | `__fn_100247ae4` |
| Channel refused / nil channel | `control_refused`/`interrupt_refused`, `channelRefused` | `__fn_10024218c` |
| ACL won't come up | `openConnection` with 15 s timeout → `unreachable` | `__fn_1002484e0`, `__fn_100248870` (`kIOReturnAborted` on cancel) |
| Socket full (EAGAIN) | retry every 2 ms for up to 0.5 s | `__helper_10024b988` |
| Dead link on write (EPIPE/ENOTCONN/ECONNRESET) | dropLink `write_failed`; other errnos are reported once per link | same |
| SIGPIPE on a closed socket | `SO_NOSIGPIPE` on the dup'd fd | `__fn_10024218c` |
| Host suspends the device | HID_CONTROL SUSPEND / EXIT_SUSPEND tracked as `peerSuspended` (published) | `__helper_100249aac` |
| Host asks for current state | GET_REPORT answered from last sent reports; GET/SET_PROTOCOL/IDLE answered | same |
| Virtual cable unplug | dropLink `virtual_cable_unplug` | same |
| Bluetooth power-cycled | drop all, clear hooks, re-publish, re-hook | `__fn_10024b6d0` |
| Baseband up but HID down (phone came back in range) | `phone_appeared` → app reconnects | `__helper_10024ad54` |
| Channel opened by an unknown phone | ignored and logged | `__fn_10024218c` |
| Pairing request type logging and diagnosis | `pairing_request {decision,type}`; swizzled `respondToPairingRequest` logs the reply | §4.2 |
| Unpair unsupported | `unpair: no way to remove the pairing on this macOS` | `__fn_10024cef0` |
| Text with unsupported characters | nothing typed; error lists the characters | `type()` |
| Pointer not visible (AssistiveTouch off, phone locked) | pixel-diff pointer test; supervisor checks `assistiveTouchOn` | AppModel / ZeptapApp |

**Telemetry events** (`onEvent(name, address, props)`): `sdp_publish_failed`, `advertise_failed`, `hook_failed`, `connect`, `link_down`, `phone_appeared`, `write_failed`, `pairing_request`, `mac_pairing`, `watch_failed` [C]. Each has a `stage`/`code`/`reason`, so failures can be diagnosed from logs.

---

## 7. CoreBluetooth (BLE) and IOUSBHost use

- **CoreBluetooth** [C]: only `-[CBCentralManager initWithDelegate:queue:options:]` (with `CBCentralManagerOptionShowPowerAlertKey`) and `CBManager.authorization`, in `PermissionRows__helper_100171484`.
  - This triggers or reads the macOS Bluetooth TCC permission. The deep links are `x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth` and `…com.apple.BluetoothSettings` (`Permissions__fn_100171bf8/d54`).
  - **No BLE / HOGP advertising is done.** All HID is Classic BR/EDR.
  - The private `CBClassicPeer`/`CBPairingAgent` classes live in CoreBluetooth.framework but are reached by name. They are not linked imports.
- **IOUSBHost** [C]: `IOUSBHostDevice initWithIOService:options:queue:error:interestHandler:`, `resetWithError:`, `destroy`, in `ZeptapDevice/USBReset.c`. It does a USB port reset of the iPhone (used for camera/screen-capture recovery). This is not part of HID input; agent for the USB area.

---

## 8. Rebuild plan

### 8.1 Swift components

1. **`HIDDescriptor`**: the 124-byte descriptor (§2.4) verbatim. Keep report IDs 1 (keyboard) and 2 (absolute mouse).
2. **`SDPRecord`**: builds the dictionary in §2.3 exactly. Use a neutral ServiceName (e.g. "<Product> Keyboard/Pointer"). Publish with `IOBluetoothSDPServiceRecord.publishedServiceRecord(with:)` and keep the handle. Re-publish on power-on.
3. **`Advertiser`**: `IOBluetoothHostController.default().setClassOfDevice(0x002540, forTimeInterval: 180)`.
4. **`Discoverability`**: try classicManager `setBTDiscoverable:`/`setBTConnectable:` → `IOBluetoothPreferenceSetDiscoverableState` (dlsym) → coordinator `updateDiscoverableState:`/`setIsDiscoverable:`. Verify with `system_profiler SPBluetoothDataType -json`. Run a 5 s keep-alive task.
5. **`PeerHooker`**: swizzle `CBClassicPeer.handleL2CAPChannelOpened:` once. Per device, call `classicPeer` and `setConnectL2CAPCallback:`/`setDisconnectL2CAPCallback:`. In the callback, KVC `PSM`/`socketFD`, `dup`, `SO_NOSIGPIPE`, and add a `DispatchSourceRead`.
6. **`HIDLink`** (per peer): control-channel HIDP responder (§3.3 table), interrupt writer (`sendmsg` MSG_DONTWAIT with the §3.4 EAGAIN/error policy), and `lastPointer`/`lastKeyboard` caches.
7. **`Connector`**: `openConnection` (15 s), `classicPeer.openL2CAPChannel(0x11)`, wait up to 1.5 s, then `openL2CAPChannel(0x13)`. Poll readiness every 100 ms. Handle half-open, refused and bond-broken cases. Use baseband connect/disconnect notifications for auto-reconnect.
8. **`PairingAgent`**:
   - swizzle `IOBluetoothCoreBluetoothCoordinator.pairingAgent:peerDidRequestPairing:type:passkey:` to refuse requests from phones being reconnected (broken bond) and pass the rest through
   - `IOBluetoothDevicePair` with auto `replyUserConfirmation(true)` for Mac-initiated pairing
   - `unpairPeer:` for removal
9. **`InputEngine`**: a MainActor async API with the defaults, gestures, easing and queues in §5. Keep the `HIDReportSink` protocol so a single-phone sink, a multi-phone router or a test recorder can be swapped in.
10. **`USKeymap`**: the tables in §5.5, plus named keys and modifiers.
11. **`PhoneIdentity`** (USB side, other doc): lockdown `BluetoothAddress` maps the USB UDID to a BT address, and `AssistiveTouchEnabledByiTunes`.
12. **`PointerCheck`**: move to (0.5, 0.4) and (0.5, 0.6), pixel-diff against control (0.5, 0.15).

### 8.2 Risks

- **Private API fragility (highest).**
  - `CBClassicPeer`, `handleL2CAPChannelOpened:`, `setConnectL2CAPCallback:`, `openL2CAPChannel:`, `socketFD`/`PSM` KVC, `IOBluetoothCoreBluetoothCoordinator`, `classicManager`, `CBPairingAgent` and the `IOBluetoothPreference*` symbols are all undocumented. Each macOS release can rename them.
  - Zeptap's heavy `respondsToSelector` probing and the 15/18 version gate show it has already been bitten.
  - Mitigation: feature-detect everything, keep a public-API fallback path (`IOBluetoothL2CAPChannel` incoming notifications on PSM 0x11/0x13, which worked on older macOS), and keep a per-macOS-version test matrix.
- **The SDP PSM claim.** On recent macOS the system HID stack may own PSM 0x11/0x13, which is why the public L2CAP APIs fail. The private hook route depends on bluetoothd handing the sockets over.
- **iOS behaviour.**
  - AssistiveTouch is required for the pointer.
  - The absolute-mouse mapping is assumed to be linear over the full screen in every orientation. Rotation and Stage-Manager-like cases are untested [I].
  - Typing needs the iPhone's hardware-keyboard layout to be US. A non-US layout breaks symbols.
- **Bonding.** If the iPhone forgets the Mac, reconnects fail until re-pair. The app needs a clear re-pair flow.
- **One Mac radio for many phones.** Zeptap supports multiple peers. Throughput at 125 Hz drag × N phones over one controller is unmeasured.
- **Licensing.** This is a white-label rebuild. Rename the service and drop "BTHIDSpike"/"Zeptap" strings.

### 8.3 macOS permissions and entitlements (from the bundle) [C]

- **Entitlements:** `com.apple.security.app-sandbox = false` (required: swizzling, dlopen, raw sockets, system_profiler), `com.apple.security.device.bluetooth = true`, `com.apple.security.device.camera = true` (screen-as-camera).
- **Info.plist:** `NSBluetoothAlwaysUsageDescription`, `NSCameraUsageDescription`, `LSMinimumSystemVersion 14.0`.
- **TCC:**
  - Bluetooth permission (CBCentralManager prompt).
  - Camera permission.
  - No Accessibility or Input Monitoring is needed for HID output. Mirror input comes from NSEvents in the app's own window.
- Developer ID signing + notarization. Hardened runtime is compatible with `method_setImplementation` on system classes, since that is in-process. Run unsandboxed.

---

## 9. Open items (not resolved in this pass)

- The exact `checkLinks`/`deadChecks` thresholds.
- The entry point of the (0.0, 0.55) pointer park chain.
- Where the mirror canvas `onScroll` deltas end up.
