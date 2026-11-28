import Foundation
import IOBluetooth
import ObjectiveC

func log(_ s: String) {
    let ts = ISO8601DateFormatter().string(from: Date())
    FileHandle.standardError.write("\(ts) \(s)\n".data(using: .utf8)!)
}

func normAddr(_ s: String) -> String {
    s.lowercased().replacingOccurrences(of: ":", with: "-")
}

func sleepMs(_ ms: Int) async {
    try? await Task.sleep(nanoseconds: UInt64(max(0, ms)) * 1_000_000)
}

// MARK: - Descriptor + SDP record (doc 01 §2)

enum HIDDescriptor {
    static let pointerReportID: UInt8 = 2
    static let keyboardReportID: UInt8 = 1
    static let hex =
        "05010906a1018501050719e029e71500250175019508810295017508810395057501050819012905910295017503910395067508150025650507190029658100c0"
        + "05010902a10185020901a10005091901292015002501952075018102050109300931150026ff7f75109502810209381581257f750895018106c0c0"
    static let bytes: [UInt8] = {
        var out: [UInt8] = []
        var it = hex.makeIterator()
        while let a = it.next(), let b = it.next() { out.append(UInt8(String([a, b]), radix: 16)!) }
        return out
    }()
}

enum SDPRecord {
    static func uuid(_ v: UInt16) -> Data { Data([UInt8(v >> 8), UInt8(v & 0xFF)]) }
    static func u16(_ v: UInt16) -> [String: Any] {
        ["DataElementType": 1, "DataElementSize": 2, "DataElementValue": Data([UInt8(v >> 8), UInt8(v & 0xFF)])]
    }
    static func u8(_ v: UInt8) -> [String: Any] {
        ["DataElementType": 1, "DataElementSize": 1, "DataElementValue": Data([v])]
    }

    static func dictionary() -> [String: Any] {
        let l2cap = uuid(0x0100), hidp = uuid(0x0011), hid = uuid(0x1124)
        return [
            "0001 - ServiceClassIDList": [hid],
            "0004 - ProtocolDescriptorList": [[l2cap, u16(0x0011)], [hidp]],
            "0005 - BrowseGroupList": [uuid(0x1002)],
            "0006 - LanguageBaseAttributeIDList": [u16(0x656E), u16(0x006A), u16(0x0100)],
            "0009 - BluetoothProfileDescriptorList": [[hid, u16(0x0101)]],
            "000D - AdditionalProtocolDescriptorLists": [[[l2cap, u16(0x0013)], [hidp]]],
            "0100 - ServiceName": "phoned Keyboard/Pointer",
            "0101 - ServiceDescription": "Keyboard",
            "0102 - ProviderName": "phoned",
            "0200 - HIDDeviceReleaseNumber": u16(0x0111),
            "0201 - HIDParserVersion": u16(0x0111),
            "0202 - HIDDeviceSubclass": u8(0xC0),
            "0203 - HIDCountryCode": u8(0x00),
            "0204 - HIDVirtualCable": true,
            "0205 - HIDReconnectInitiate": true,
            "0206 - HIDDescriptorList": [[u8(0x22), ["DataElementType": 4, "DataElementValue": Data(HIDDescriptor.bytes)]]],
            "0207 - HIDLANGIDBaseList": [[u16(0x0409), u16(0x0100)]],
            "0208 - HIDSDPDisable": false,
            "0209 - HIDBatteryPower": false,
            "020A - HIDRemoteWake": true,
            "020B - HIDProfileVersion": u16(0x0101),
            "020C - HIDSupervisionTimeout": u16(0x0C80),
            "020D - HIDNormallyConnectable": true,
            "020E - HIDBootDevice": true,
        ]
    }
}

// MARK: - Reports (doc 01 §3.4, §5.2)

struct PointerReport {
    var buttons: UInt32
    var x: UInt16
    var y: UInt16
    var wheel: Int8 = 0

    static func axis(_ f: Double) -> UInt16 { f > 0 ? UInt16(Int(min(f, 1.0) * 32767.0)) : 0 }
    init(x: Double, y: Double, buttons: UInt32) {
        self.buttons = buttons; self.x = Self.axis(x); self.y = Self.axis(y)
    }
    var payload: [UInt8] {
        [UInt8(buttons & 0xFF), UInt8((buttons >> 8) & 0xFF), UInt8((buttons >> 16) & 0xFF), UInt8(buttons >> 24),
         UInt8(x & 0xFF), UInt8(x >> 8), UInt8(y & 0xFF), UInt8(y >> 8), UInt8(bitPattern: wheel)]
    }
}

func keyboardPayload(_ mods: UInt8, _ keys: [UInt8]) -> [UInt8] {
    var k = Array(keys.prefix(6)); while k.count < 6 { k.append(0) }
    return [mods, 0] + k
}

// MARK: - ObjC runtime helpers for private API

func objcClass(_ name: String) -> AnyClass? { NSClassFromString(name) }

func callBool(_ obj: AnyObject, _ selName: String, _ v: Bool) -> Bool {
    let sel = NSSelectorFromString(selName)
    guard obj.responds(to: sel), let imp = (obj as? NSObject)?.method(for: sel) else { return false }
    typealias Fn = @convention(c) (AnyObject, Selector, Bool) -> Void
    unsafeBitCast(imp, to: Fn.self)(obj, sel, v)
    return true
}

func callObj(_ obj: AnyObject, _ selName: String) -> AnyObject? {
    let sel = NSSelectorFromString(selName)
    guard obj.responds(to: sel) else { return nil }
    return (obj as? NSObject)?.perform(sel)?.takeUnretainedValue()
}

func coordinator() -> NSObject? {
    guard let c = objcClass("IOBluetoothCoreBluetoothCoordinator") else { return nil }
    return callObj(c, "sharedInstance") as? NSObject
}

// Global blocks handed to every CBClassicPeer. The error arg is declared Int: it is NSInteger per the
// spec, and if it is actually an NSError pointer, "nonzero means error" still holds.
let l2capConnectBlock: @convention(block) (AnyObject?, Int) -> Void = { ch, err in
    DispatchQueue.main.async { MainActor.assumeIsolated { ClassicHIDDevice.shared.onChannelOpen(ch, err) } }
}
let l2capDisconnectBlock: @convention(block) (AnyObject?, Int) -> Void = { ch, err in
    DispatchQueue.main.async { MainActor.assumeIsolated { ClassicHIDDevice.shared.onChannelClosed(ch, err) } }
}

func installPeerCallbacks(_ peer: AnyObject) {
    guard let p = peer as? NSObject else { return }
    let s1 = NSSelectorFromString("setConnectL2CAPCallback:"), s2 = NSSelectorFromString("setDisconnectL2CAPCallback:")
    if p.responds(to: s1) { p.perform(s1, with: unsafeBitCast(l2capConnectBlock, to: AnyObject.self)) }
    if p.responds(to: s2) { p.perform(s2, with: unsafeBitCast(l2capDisconnectBlock, to: AnyObject.self)) }
}

// MARK: - Classic HID device (one per Mac, many peers)

@MainActor
final class Peer {
    let address: String
    var device: IOBluetoothDevice?
    var hooked: NSObject?
    var channels: [UInt16: NSObject] = [:]
    var fds: [UInt16: Int32] = [:]
    var readers: [UInt16: DispatchSourceRead] = [:]
    var isReady = false
    var suspended = false
    var protocolMode: UInt8 = 1
    var lastPointer: [UInt8] = PointerReport(x: 0, y: 0, buttons: 0).payload
    var lastKeyboard: [UInt8] = keyboardPayload(0, [])
    var readySince: Date?
    var failure: String?
    var writeFailureReported = false
    var forgetHint: Date?
    var disconnectNote: IOBluetoothUserNotification?
    init(address: String) { self.address = address }
}

@MainActor
final class ClassicHIDDevice: NSObject {
    static let shared = ClassicHIDDevice()
    static let knownKey = "phonedPhones"

    var record: IOBluetoothSDPServiceRecord?
    var recordHandle: UInt32 = 0
    var peers: [String: Peer] = [:]
    var swizzled = false
    var connecting: Set<String> = []
    var connectNote: IOBluetoothUserNotification?

    var knownAddresses: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: Self.knownKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue).sorted(), forKey: Self.knownKey) }
    }

    static var classicPeerAPIPresent: Bool {
        guard let c = objcClass("CBClassicPeer") else { return false }
        return class_getInstanceMethod(c, NSSelectorFromString("openL2CAPChannel:")) != nil
            && class_getInstanceMethod(c, NSSelectorFromString("setConnectL2CAPCallback:")) != nil
    }

    func peer(_ addr: String) -> Peer {
        let a = normAddr(addr)
        if let p = peers[a] { return p }
        let p = Peer(address: a); peers[a] = p; return p
    }

    // SDP (§2.1)
    @discardableResult
    func publish() -> Bool {
        if record != nil { return true }
        guard let r = IOBluetoothSDPServiceRecord.publishedServiceRecord(with: SDPRecord.dictionary()) else {
            log("SDP publish FAILED (publishedServiceRecord returned nil)"); return false
        }
        var h: BluetoothSDPServiceRecordHandle = 0
        _ = r.getHandle(&h)
        record = r; recordHandle = h
        log(String(format: "SDP HID record published, handle 0x%08X", h))
        return true
    }

    func unpublish() {
        guard let r = record else { return }
        r.remove(); record = nil; recordHandle = 0
        log("SDP record removed")
    }

    // Class of Device (§2.5)
    @discardableResult
    func advertise(seconds: Double = 180) -> Int32 {
        guard let hc = IOBluetoothHostController.default() else { log("advertise_failed host_controller"); return -1 }
        let old = hc.classOfDevice()
        let rc = hc.setClassOfDevice(0x002540, forTimeInterval: seconds)
        log(String(format: "CoD 0x%06X -> 0x002540 for %.0fs, result %d", old, seconds, rc))
        return rc
    }

    // Swizzle -[CBClassicPeer handleL2CAPChannelOpened:] so every incoming channel reaches us (§3.1).
    func installSwizzle() {
        guard !swizzled, let cls = objcClass("CBClassicPeer") else { return }
        let sel = NSSelectorFromString("handleL2CAPChannelOpened:")
        guard let m = class_getInstanceMethod(cls, sel) else { log("hook_failed missing handleL2CAPChannelOpened:"); return }
        typealias Fn = @convention(c) (AnyObject, Selector, AnyObject?) -> Void
        let orig = unsafeBitCast(method_getImplementation(m), to: Fn.self)
        let block: @convention(block) (AnyObject, AnyObject?) -> Void = { obj, ch in
            installPeerCallbacks(obj)
            orig(obj, sel, ch)
        }
        method_setImplementation(m, imp_implementationWithBlock(block))
        swizzled = true
        log("swizzled -[CBClassicPeer handleL2CAPChannelOpened:]")
    }

    @discardableResult
    func hook(_ p: Peer) -> NSObject? {
        if p.device == nil { p.device = IOBluetoothDevice(addressString: p.address) }
        guard let dev = p.device, let cp = callObj(dev, "classicPeer") as? NSObject else { return nil }
        installPeerCallbacks(cp)
        p.hooked = cp
        return cp
    }

    // §3.2
    func onChannelOpen(_ channel: AnyObject?, _ err: Int) {
        guard let ch = channel as? NSObject else {
            log("connect callback with nil channel, error \(err)")
            if connecting.count == 1, let a = connecting.first, let p = peers[a] {
                p.failure = p.fds[0x11] != nil ? "interrupt_refused" : "control_refused"
            }
            return
        }
        let psm = (ch.value(forKey: "PSM") as? NSNumber)?.uint16Value ?? 0
        let fd = (ch.value(forKey: "socketFD") as? NSNumber)?.int32Value ?? -1
        let peerObj = ch.value(forKey: "peer") as? NSObject
        guard let addrStr = peerObj?.value(forKey: "addressString") as? String else {
            log("channel open with no peer address, psm \(psm)"); return
        }
        let p = peer(addrStr)
        if p.hooked == nil { p.hooked = peerObj }
        log(String(format: "CB channel OPEN psm=0x%02X fd=%d error=%ld peer=%@", psm, fd, err, addrStr))
        if err != 0 { p.failure = psm == 0x11 ? "control_error" : "interrupt_error"; return }
        guard psm == 0x11 || psm == 0x13, fd >= 0 else { return }
        closeChannel(p, psm)
        p.channels[psm] = ch
        let dfd = dup(fd)
        var on: Int32 = 1
        setsockopt(dfd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        p.fds[psm] = dfd
        let r = DispatchSource.makeReadSource(fileDescriptor: dfd, queue: .main)
        r.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.onReadable(p, psm) } }
        p.readers[psm] = r
        r.resume()
        if p.fds[0x11] != nil && p.fds[0x13] != nil {
            p.isReady = true; p.suspended = false; p.readySince = Date(); p.writeFailureReported = false
            if p.device == nil { p.device = IOBluetoothDevice(addressString: p.address) }
            log("HID link READY via CBClassicPeer: \(p.device?.nameOrAddress ?? p.address)")
            knownAddresses.insert(p.address)
            if p.disconnectNote == nil, let d = p.device {
                p.disconnectNote = d.register(forDisconnectNotification: self, selector: #selector(basebandDisconnected(_:device:)))
            }
        }
    }

    func onChannelClosed(_ channel: AnyObject?, _ err: Int) {
        guard let ch = channel as? NSObject else { return }
        let psm = (ch.value(forKey: "PSM") as? NSNumber)?.uint16Value ?? 0
        let addr = ((ch.value(forKey: "peer") as? NSObject)?.value(forKey: "addressString") as? String).map(normAddr) ?? ""
        log(String(format: "CB channel CLOSED psm=0x%02X error=%ld peer=%@", psm, err, addr))
        if let p = peers[addr] { dropLink(p, reason: "channel_closed") }
    }

    func closeChannel(_ p: Peer, _ psm: UInt16) {
        if let r = p.readers.removeValue(forKey: psm) { r.cancel() }
        if let fd = p.fds.removeValue(forKey: psm) { close(fd) }
        p.channels.removeValue(forKey: psm)
    }

    // §3.3
    func onReadable(_ p: Peer, _ psm: UInt16) {
        guard let fd = p.fds[psm] else { return }
        var buf = [UInt8](repeating: 0, count: 1024)
        let n = read(fd, &buf, 1024)
        if n <= 0 {
            log("\(p.address): read ended psm=0x\(String(psm, radix: 16)) n=\(n) errno=\(errno)")
            p.readers.removeValue(forKey: psm)?.cancel()
            return
        }
        let msg = Array(buf[0..<n])
        if psm == 0x13 { return }
        handleControl(p, msg)
    }

    func handleControl(_ p: Peer, _ msg: [UInt8]) {
        let hdr = msg[0], type = hdr >> 4, param = hdr & 0x0F
        var reply: [UInt8]?
        switch type {
        case 0x1:
            if param == 3 { p.suspended = true }
            if param == 4 { p.suspended = false }
            if param == 5 { dropLink(p, reason: "virtual_cable_unplug") }
        case 0x4:
            if hdr & 3 == 1 {
                let id = msg.count > 1 ? msg[1] : 0
                if id == 1 { reply = [0xA1, 0x01] + p.lastKeyboard }
                else if id == 2 { reply = [0xA1, 0x02] + p.lastPointer }
                else { reply = [0x02] }
            } else { reply = [0x03] }
        case 0x5:
            if msg == [0x53, 0x41] { p.forgetHint = Date() }
            reply = [0x00]
        case 0x6: reply = [0xA0, p.protocolMode]
        case 0x7:
            p.protocolMode = hdr & 1
            log("SET_PROTOCOL \(p.protocolMode == 0 ? "boot" : "report")")
            reply = [0x00]
        case 0x8: reply = [0xA0, 0x00]
        case 0x9: reply = [0x00]
        case 0xA: break
        default: reply = [0x03]
        }
        if let r = reply { send(p, 0x11, r) }
    }

    // §3.4
    func send(_ p: Peer, _ psm: UInt16, _ bytes: [UInt8]) {
        guard let fd = p.fds[psm] else { return }
        let deadline = Date().addingTimeInterval(0.5)
        var n = 0
        var e: Int32 = 0
        var data = bytes
        while true {
            n = data.withUnsafeMutableBytes { raw -> Int in
                var iov = iovec(iov_base: raw.baseAddress, iov_len: raw.count)
                return withUnsafeMutablePointer(to: &iov) { iovp -> Int in
                    var m = msghdr(); m.msg_iov = iovp; m.msg_iovlen = 1
                    return sendmsg(fd, &m, MSG_DONTWAIT)
                }
            }
            e = errno
            if n == bytes.count { return }
            if n < 0 && e == EAGAIN && Date() < deadline { usleep(2000); continue }
            break
        }
        log("\(p.address): sendmsg failed psm=0x\(String(psm, radix: 16)) n=\(n) errno=\(e)")
        if [EPIPE, ENOTCONN, ECONNRESET].contains(e) { dropLink(p, reason: "write_failed") }
        else if !p.writeFailureReported { p.writeFailureReported = true }
    }

    func sendPointer(_ addr: String, _ r: PointerReport) {
        guard let p = peers[normAddr(addr)], p.isReady else { return }
        p.lastPointer = r.payload
        send(p, 0x13, [0xA1, HIDDescriptor.pointerReportID] + r.payload)
    }

    func sendKeyboard(_ addr: String, _ mods: UInt8, _ keys: [UInt8]) {
        guard let p = peers[normAddr(addr)], p.isReady else { return }
        p.lastKeyboard = keyboardPayload(mods, keys)
        send(p, 0x13, [0xA1, HIDDescriptor.keyboardReportID] + p.lastKeyboard)
    }

    // §3.5
    func dropLink(_ p: Peer, reason: String) {
        let wasReady = p.isReady
        for psm in Array(p.fds.keys) { closeChannel(p, psm) }
        p.channels.removeAll()
        p.disconnectNote?.unregister(); p.disconnectNote = nil
        p.isReady = false
        if wasReady {
            let up = Int(Date().timeIntervalSince(p.readySince ?? Date()))
            let forgot = p.forgetHint.map { Date().timeIntervalSince($0) < 3.0 } ?? false
            log("link_down \(p.address) reason=\(forgot ? "phone_forgot" : reason) up_seconds=\(up)")
        }
    }

    @objc func basebandDisconnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        guard let a = device.addressString.map(normAddr), let p = peers[a] else { return }
        dropLink(p, reason: "baseband_down")
    }

    // §4.3 reconnection trigger
    func watchConnections() {
        guard connectNote == nil else { return }
        connectNote = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(basebandConnected(_:device:)))
    }

    @objc func basebandConnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        guard let a = device.addressString.map(normAddr), knownAddresses.contains(a) else { return }
        if peers[a]?.isReady == true || connecting.contains(a) { return }
        log("\(a): baseband link up, HID link down")
        Task { _ = await self.connect(a) }
    }

    // §4.3 connect: ACL, then control 0x11, then interrupt 0x13.
    func connect(_ address: String, timeout: Double = 10) async -> String {
        let a = normAddr(address)
        let p = peer(a)
        if p.isReady { return "ready" }
        guard Self.classicPeerAPIPresent else { return "apiMissing" }
        connecting.insert(a); defer { connecting.remove(a) }
        p.failure = nil
        guard let cp = hook(p), let dev = p.device else { p.failure = "classic_peer"; return "noPeer" }
        if !p.fds.isEmpty {
            dropLink(p, reason: "half_open"); dev.closeConnection(); await sleepMs(1000)
        }
        if !dev.isConnected() {
            let waiter = ACLWaiter()
            let rc = dev.openConnection(waiter)
            if rc != kIOReturnSuccess { log("openConnection \(a) -> \(rc)"); return "unreachable" }
            let t0 = Date()
            while waiter.status == nil && Date().timeIntervalSince(t0) < 15 { await sleepMs(100) }
            log(String(format: "openConnection %@ -> 0x%08X", a, waiter.status ?? -1))
            guard waiter.status == kIOReturnSuccess else { p.failure = "acl"; return "unreachable" }
        }
        let sel = NSSelectorFromString("openL2CAPChannel:")
        guard cp.responds(to: sel) else { p.failure = "open_channel_api"; return "apiMissing" }
        typealias OpenFn = @convention(c) (AnyObject, Selector, UInt16) -> Void
        let open = unsafeBitCast(cp.method(for: sel), to: OpenFn.self)
        open(cp, sel, 0x11)
        log("\(a): peer openL2CAPChannel:0x11 sent")
        for _ in 0..<38 where p.fds[0x11] == nil { await sleepMs(40) }
        if p.fds[0x11] == nil { log("\(a): control channel not open yet, asking for interrupt anyway") }
        open(cp, sel, 0x13)
        log("\(a): peer openL2CAPChannel:0x13 sent")
        let t0 = Date()
        while !p.isReady && Date().timeIntervalSince(t0) < timeout {
            if p.failure != nil { break }
            await sleepMs(100)
        }
        let result = p.isReady ? "ready" : (p.failure != nil ? "refused" : "unreachable")
        log("\(a): connect -> \(result) \(p.failure ?? "")")
        return result
    }
}

final class ACLWaiter: NSObject {
    var status: IOReturn?
    @objc func connectionComplete(_ device: IOBluetoothDevice, status: IOReturn) { self.status = status }
}

// MARK: - Discoverability (§4.1)

@MainActor
final class Discoverability {
    static let shared = Discoverability()
    var strategy: String?
    var until: Date?
    var keepAlive: Task<Void, Never>?

    func isDiscoverable() -> Bool {
        guard let c = coordinator() else { return false }
        if let m = callObj(c, "classicManager") as? NSObject, m.responds(to: NSSelectorFromString("discoverable")),
           (m.value(forKey: "discoverable") as? Bool) == true { return true }
        return c.responds(to: NSSelectorFromString("isDiscoverable")) && (c.value(forKey: "isDiscoverable") as? Bool) == true
    }

    nonisolated static func profilerDiscoverable() -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        p.arguments = ["SPBluetoothDataType", "-json"]
        let pipe = Pipe(); p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return false }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let arr = j["SPBluetoothDataType"] as? [[String: Any]],
              let cp = arr.first?["controller_properties"] as? [String: Any] else { return false }
        return (cp["controller_discoverable"] as? String) == "attrib_on"
    }

    func apply(_ s: String, _ on: Bool) -> Bool {
        switch s {
        case "classicManager":
            guard let c = coordinator(), let m = callObj(c, "classicManager") else { return false }
            if on { return callBool(m, "setBTDiscoverable:", true) && callBool(m, "setBTConnectable:", true) }
            _ = callBool(m, "setBTDiscoverable:", false)
            return callBool(c, "updateDiscoverableState:", false)
        case "preference":
            guard let h = dlopen("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth", RTLD_NOW) else { return false }
            typealias Fn = @convention(c) (Int32) -> Void
            guard let set = dlsym(h, "IOBluetoothPreferenceSetDiscoverableState") else { return false }
            if let pane = dlsym(h, "IOBluetoothPreferenceSetBluetoothPrefPaneOpen") { unsafeBitCast(pane, to: Fn.self)(on ? 1 : 0) }
            unsafeBitCast(set, to: Fn.self)(on ? 1 : 0)
            return true
        case "coordinator":
            guard let c = coordinator() else { return false }
            return callBool(c, "updateDiscoverableState:", on) || callBool(c, "setIsDiscoverable:", on)
        default: return false
        }
    }

    func start(seconds: Double = 180) async -> String {
        until = Date().addingTimeInterval(seconds)
        if isDiscoverable() { strategy = strategy ?? "alreadyOn" } else {
            strategy = nil
            for s in ["classicManager", "preference", "coordinator"] {
                guard apply(s, true) else { continue }
                var ok = false
                for _ in 0..<6 { await sleepMs(500); if isDiscoverable() { ok = true; break } }
                if !ok { ok = await Task.detached { Self.profilerDiscoverable() }.value }
                if ok { strategy = s; break }
            }
        }
        guard let s = strategy else { log("couldn't make this Mac discoverable"); return "failed" }
        log("discoverable via \(s) for \(Int(seconds))s")
        keepAlive?.cancel()
        keepAlive = Task { [weak self] in
            while let self, let u = self.until, Date() < u, !Task.isCancelled {
                await sleepMs(5000)
                if !self.isDiscoverable(), let s = self.strategy, s != "alreadyOn" {
                    log("pairing: macOS switched discoverable off, applying again")
                    _ = self.apply(s, true)
                }
            }
            self?.end()
        }
        return s
    }

    func end() {
        keepAlive?.cancel(); keepAlive = nil
        if let s = strategy, s != "alreadyOn" { _ = apply(s, false) }
        strategy = nil; until = nil
        log("discoverable off")
    }
}
