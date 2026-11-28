import Foundation

// MobileDevice.framework (lockdown) via dlopen (doc 02 §6). All of this is private API; every
// entry point is resolved at runtime and a missing symbol just disables lockdown features.

struct USBPhone {
    let udid: String
    var trusted = false
    var name: String?
    var productType: String?
    var osVersion: String?
    var bluetoothAddress: String?
    var assistiveTouchOn: Bool?
}

private typealias AMRef = UnsafeMutableRawPointer
private typealias NotifyCB = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> Void

private struct AMSyms {
    let subscribe: @convention(c) (NotifyCB, UInt32, UInt32, UnsafeMutableRawPointer?, UnsafeMutablePointer<UnsafeMutableRawPointer?>) -> Int32
    let retain: @convention(c) (AMRef) -> Void
    let release: @convention(c) (AMRef) -> Void
    let connect: @convention(c) (AMRef) -> Int32
    let disconnect: @convention(c) (AMRef) -> Int32
    let isPaired: @convention(c) (AMRef) -> Int32
    let validatePairing: @convention(c) (AMRef) -> Int32
    let startSession: @convention(c) (AMRef) -> Int32
    let stopSession: @convention(c) (AMRef) -> Int32
    let interfaceType: @convention(c) (AMRef) -> Int32
    let copyID: @convention(c) (AMRef) -> Unmanaged<CFString>?
    let copyValue: @convention(c) (AMRef, CFString?, CFString?) -> Unmanaged<CFTypeRef>?
    let setValue: @convention(c) (AMRef, CFString?, CFString?, CFTypeRef) -> Int32
}

private let amCallback: NotifyCB = { info, _ in
    guard let info else { return }
    let dev = info.load(fromByteOffset: 0, as: UnsafeMutableRawPointer?.self)
    let msg = info.load(fromByteOffset: 8, as: UInt32.self)
    guard let dev else { return }
    Lockdown.shared.onNotification(dev, msg)
}

final class Lockdown {
    static let shared = Lockdown()
    static let path = "/Library/Apple/System/Library/PrivateFrameworks/MobileDevice.framework/MobileDevice"

    private var syms: AMSyms?
    private(set) var loadError: String?
    private var notification: UnsafeMutableRawPointer?
    private let queue = DispatchQueue(label: "phoned.lockdown")
    private let lock = NSLock()
    private var handles: [String: AMRef] = [:]
    private var phones: [String: USBPhone] = [:]

    var loaded: Bool { syms != nil }
    var subscribed: Bool { notification != nil }
    var devices: [USBPhone] { lock.lock(); defer { lock.unlock() }; return phones.values.sorted { $0.udid < $1.udid } }

    func load() -> Bool {
        if syms != nil { return true }
        guard let h = dlopen(Self.path, RTLD_NOW) else {
            loadError = "dlopen failed: \(String(cString: dlerror()))"; log("lockdown: MobileDevice.framework unavailable"); return false
        }
        func s<T>(_ n: String, _: T.Type) -> T? { dlsym(h, n).map { unsafeBitCast($0, to: T.self) } }
        guard let a = s("AMDeviceNotificationSubscribe", (@convention(c) (NotifyCB, UInt32, UInt32, UnsafeMutableRawPointer?, UnsafeMutablePointer<UnsafeMutableRawPointer?>) -> Int32).self),
              let b = s("AMDeviceRetain", (@convention(c) (AMRef) -> Void).self),
              let c = s("AMDeviceRelease", (@convention(c) (AMRef) -> Void).self),
              let d = s("AMDeviceConnect", (@convention(c) (AMRef) -> Int32).self),
              let e = s("AMDeviceDisconnect", (@convention(c) (AMRef) -> Int32).self),
              let f = s("AMDeviceIsPaired", (@convention(c) (AMRef) -> Int32).self),
              let g = s("AMDeviceValidatePairing", (@convention(c) (AMRef) -> Int32).self),
              let i = s("AMDeviceStartSession", (@convention(c) (AMRef) -> Int32).self),
              let j = s("AMDeviceStopSession", (@convention(c) (AMRef) -> Int32).self),
              let k = s("AMDeviceGetInterfaceType", (@convention(c) (AMRef) -> Int32).self),
              let l = s("AMDeviceCopyDeviceIdentifier", (@convention(c) (AMRef) -> Unmanaged<CFString>?).self),
              let m = s("AMDeviceCopyValue", (@convention(c) (AMRef, CFString?, CFString?) -> Unmanaged<CFTypeRef>?).self),
              let n = s("AMDeviceSetValue", (@convention(c) (AMRef, CFString?, CFString?, CFTypeRef) -> Int32).self)
        else { loadError = "missing MobileDevice symbols"; return false }
        syms = AMSyms(subscribe: a, retain: b, release: c, connect: d, disconnect: e, isPaired: f, validatePairing: g,
                      startSession: i, stopSession: j, interfaceType: k, copyID: l, copyValue: m, setValue: n)
        return true
    }

    /// Subscribes to attach/detach. Notifications arrive on the main run loop.
    func start() {
        guard load(), notification == nil, let s = syms else { return }
        var n: UnsafeMutableRawPointer?
        let rc = s.subscribe(amCallback, 0, 0, nil, &n)
        notification = n
        log("lockdown: subscribed (\(rc))")
    }

    fileprivate func onNotification(_ dev: AMRef, _ msg: UInt32) {
        guard let s = syms, s.interfaceType(dev) == 1, let udid = s.copyID(dev)?.takeRetainedValue() as String? else { return }
        if msg == 1 {
            s.retain(dev)
            lock.lock(); handles[udid] = dev; phones[udid] = phones[udid] ?? USBPhone(udid: udid); lock.unlock()
            log("lockdown: attached \(udid)")
            queue.async { self.refresh(udid) }
        } else if msg == 2 {
            lock.lock(); let h = handles.removeValue(forKey: udid); phones.removeValue(forKey: udid); lock.unlock()
            if let h { s.release(h) }
            log("lockdown: detached \(udid)")
        }
    }

    private func withSession<T>(_ udid: String, _ body: (AMSyms, AMRef) -> T) -> Result<T, PhonedError> {
        lock.lock(); let dev = handles[udid]; lock.unlock()
        guard let s = syms, let dev else { return .failure(PhonedError("no USB device \(udid)")) }
        guard s.connect(dev) == 0 else { return .failure(PhonedError("AMDeviceConnect failed")) }
        defer { _ = s.disconnect(dev) }
        guard s.isPaired(dev) != 0, s.validatePairing(dev) == 0 else {
            return .failure(PhonedError("not trusted: tap Trust on the iPhone"))
        }
        guard s.startSession(dev) == 0 else { return .failure(PhonedError("AMDeviceStartSession failed")) }
        defer { _ = s.stopSession(dev) }
        return .success(body(s, dev))
    }

    private func refresh(_ udid: String) {
        let r = withSession(udid) { s, dev -> USBPhone in
            func str(_ k: String, _ domain: String? = nil) -> String? {
                s.copyValue(dev, domain as CFString?, k as CFString)?.takeRetainedValue() as? String
            }
            var p = USBPhone(udid: udid, trusted: true)
            p.name = str("DeviceName"); p.productType = str("ProductType"); p.osVersion = str("ProductVersion")
            p.bluetoothAddress = str("BluetoothAddress").map(normAddr)
            p.assistiveTouchOn = s.copyValue(dev, "com.apple.Accessibility" as CFString,
                                             "AssistiveTouchEnabledByiTunes" as CFString)?.takeRetainedValue() as? Bool
            return p
        }
        lock.lock()
        switch r {
        case .success(let p): phones[udid] = p
        case .failure(let e): phones[udid]?.trusted = false; log("lockdown: \(udid) read failed: \(e)")
        }
        lock.unlock()
    }

    func refreshAll() { for p in devices { queue.sync { refresh(p.udid) } } }

    func setAssistiveTouch(_ udid: String, _ on: Bool) -> String {
        let r = queue.sync {
            withSession(udid) { s, dev in
                s.setValue(dev, "com.apple.Accessibility" as CFString, "AssistiveTouchEnabledByiTunes" as CFString,
                           (on ? kCFBooleanTrue : kCFBooleanFalse)!)
            }
        }
        switch r {
        case .success(let rc):
            log("lockdown: AssistiveTouch -> \(on) (\(rc))")
            if rc == 0 { lock.lock(); phones[udid]?.assistiveTouchOn = on; lock.unlock() }
            return rc == 0 ? "ok" : "AMDeviceSetValue rc=\(rc)"
        case .failure(let e): return e.description
        }
    }
}
