import AVFoundation
import Foundation
import IOBluetooth
import Network

// MARK: - Phones: join USB lockdown, capture cameras and HID peers into one list

struct Phone {
    var id: String
    var name: String
    var model: String?
    var osVersion: String?
    var udid: String?
    var bt: String?
    var camera: AVCaptureDevice?
    @MainActor var hidReady: Bool { bt.flatMap { ClassicHIDDevice.shared.peers[$0]?.isReady } ?? false }
}

@MainActor
final class Lane {
    private var busy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    func acquire() async {
        if !busy { busy = true; return }
        await withCheckedContinuation { waiters.append($0) }
    }
    func release() { if waiters.isEmpty { busy = false } else { waiters.removeFirst().resume() } }
}

@MainActor
final class Registry {
    static let shared = Registry()
    var streams: [String: ScreenStream] = [:]
    var engines: [String: InputEngine] = [:]
    var imageSizes: [String: (w: Int, h: Int)] = [:]
    var lanes: [String: Lane] = [:]
    var cameraAccess: Bool?

    func phones() -> [Phone] {
        let hid = ClassicHIDDevice.shared
        var cams = ScreenCapture.devices()
        var bts = hid.knownAddresses.union(hid.peers.keys)
        var out: [Phone] = []
        let devices = Lockdown.shared.devices
        for u in devices {
            var cam = cams.first { ScreenCapture.normID($0.uniqueID) == ScreenCapture.normID(u.udid) }
            // Recent macOS gives the screen-capture device a random uniqueID, not the UDID.
            // Fall back to the device name, then to "the only camera left for the only USB phone".
            if cam == nil, let n = u.name {
                let named = cams.filter { $0.localizedName == n }
                if named.count == 1 { cam = named[0] }
            }
            if cam == nil, devices.count == 1, cams.count == 1 { cam = cams[0] }
            cams.removeAll { $0 === cam }
            if let b = u.bluetoothAddress { bts.remove(b) }
            out.append(Phone(id: u.udid, name: u.name ?? "iPhone", model: u.productType, osVersion: u.osVersion,
                             udid: u.udid, bt: u.bluetoothAddress, camera: cam))
        }
        for c in cams { out.append(Phone(id: c.uniqueID, name: c.localizedName, camera: c)) }
        for b in bts.sorted() {
            let name = IOBluetoothDevice(addressString: b)?.nameOrAddress ?? b
            out.append(Phone(id: b, name: name, bt: b))
        }
        // Without lockdown there is no BluetoothAddress to join on: pair a lone screen with a lone HID peer.
        let screenOnly = out.indices.filter { out[$0].camera != nil && out[$0].bt == nil }
        let btOnly = out.indices.filter { out[$0].camera == nil && out[$0].udid == nil && out[$0].bt != nil }
        if screenOnly.count == 1, btOnly.count == 1 {
            out[screenOnly[0]].bt = out[btOnly[0]].bt
            out.remove(at: btOnly[0])
        }
        return out
    }

    func resolve(_ sel: String?) -> Result<Phone, PhonedError> {
        let all = phones()
        let q = sel?.trimmingCharacters(in: .whitespaces) ?? ""
        if q.isEmpty {
            if let p = all.first(where: { $0.hidReady }) ?? all.first { return .success(p) }
            return .failure(PhonedError("No iPhones found. Plug one in over USB and pair it (POST /pair)."))
        }
        if let p = all.first(where: {
            $0.id == q || normAddr($0.id) == normAddr(q) || $0.name.caseInsensitiveCompare(q) == .orderedSame
        }) { return .success(p) }
        let names = all.map(\.name).joined(separator: ", ")
        return .failure(PhonedError("No iPhone matches \"\(q)\". Call list_phones; known phones: \(names.isEmpty ? "none" : names)"))
    }

    func stream(for p: Phone) async -> ScreenStream? {
        guard let cam = p.camera else { return nil }
        if let s = streams[cam.uniqueID], s.isRunning { return s }
        streams[cam.uniqueID]?.stop()
        if cameraAccess == nil { cameraAccess = await AVCaptureDevice.requestAccess(for: .video) }
        guard cameraAccess == true else { log("screen: camera permission denied"); return nil }
        do {
            let s = try ScreenStream(device: cam)
            streams[cam.uniqueID] = s
            for _ in 0..<40 where !s.hasFrame { await sleepMs(50) }
            return s
        } catch { log("screen: start failed \(error)"); return nil }
    }

    func engine(for p: Phone) async -> InputEngine? {
        guard let b = p.bt else { return nil }
        if !p.hidReady {
            log("connecting \(p.name) for a tool call")
            _ = await ClassicHIDDevice.shared.connect(b)
        }
        guard ClassicHIDDevice.shared.peers[b]?.isReady == true else { return nil }
        if let e = engines[b] { return e }
        let e = InputEngine(sink: PhoneSink(address: b)); engines[b] = e; return e
    }

    func lane(_ id: String) -> Lane {
        if let l = lanes[id] { return l }
        let l = Lane(); lanes[id] = l; return l
    }
}

// MARK: - Tools (doc 03 §3)

typealias JSON = [String: Any]

@MainActor
final class ToolContext {
    let phone: Phone
    let stream: ScreenStream?
    var engine: InputEngine?
    var size: (w: Int, h: Int)

    init(phone: Phone, stream: ScreenStream?, engine: InputEngine?) {
        self.phone = phone; self.stream = stream; self.engine = engine
        size = Registry.shared.imageSizes[phone.id] ?? (591, 1280)
    }

    func frac(_ x: Double, _ y: Double) -> Pt {
        (min(max(x / Double(size.w), 0), 1), min(max(y / Double(size.h), 0), 1))
    }

    func settle(_ maxMs: Int) async -> (String, Bool) {
        guard let s = stream else { await sleepMs(600); return ("screen not visible", false) }
        let r = await s.waitForSettle(minMs: 250, quietMs: 400, maxMs: maxMs)
        return r.settled ? ("settled in \(r.ms) ms", true)
            : ("screen still moving after \(r.ms) ms (normal while a video plays; otherwise call wait)", false)
    }

    func shot(_ summary: String, settled: Bool, isError: Bool = false) async -> JSON {
        var out: JSON = ["ok": !isError, "phone": phone.id, "settled": settled]
        var text = summary
        if let s = stream, let j = await Task.detached(operation: { s.jpeg() }).value {
            size = (j.w, j.h)
            Registry.shared.imageSizes[phone.id] = size
            out["width"] = j.w; out["height"] = j.h; out["jpeg_b64"] = j.data.base64EncodedString()
            text += "\nScreenshot \(j.w)x\(j.h) px."
        } else if stream == nil {
            text += "\nNo screenshot: phoned can't see this iPhone's screen (it isn't plugged in over USB). Plug it in to verify actions."
        } else {
            text += "\nNo screen frame available (is the iPhone connected by USB and unlocked?)"
            out["ok"] = false
        }
        out["text"] = "[\(phone.name)] " + text
        return out
    }

    func ocr() async -> [TextHit] {
        guard let s = stream else { return [] }
        return await Task.detached { s.fullImage().map(OCR.recognize) ?? [] }.value
    }

    /// Size the next screenshot will have, so OCR pixel coordinates match it.
    func refreshSize() {
        guard let pb = stream?.latestPixelBuffer else { return }
        let w = Double(CVPixelBufferGetWidth(pb)), h = Double(CVPixelBufferGetHeight(pb))
        let scale = min(1, 1280 / max(w, h))
        size = (Int((w * scale).rounded(.down)), Int((h * scale).rounded(.down)))
        Registry.shared.imageSizes[phone.id] = size
    }
}

func text(_ phone: Phone?, _ t: String, isError: Bool) -> JSON {
    ["ok": !isError, "phone": phone?.id ?? NSNull(), "text": phone.map { "[\($0.name)] \(t)" } ?? t]
}

func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue ?? (v as? String).flatMap(Double.init) }
func settleArg(_ a: JSON) -> Int { min(max(Int(num(a["settle_ms"]) ?? 3000), 300), 5000) }

@MainActor
enum Tools {
    static let needsHID: Set<String> = ["tap", "tap_text", "double_tap", "long_press", "drag", "flick",
                                        "type_text", "press_key", "back", "home", "open_app"]
    static let all: Set<String> = needsHID.union(["screenshot", "find_text", "wait"])

    static func call(_ name: String, _ a: JSON) async -> JSON {
        let phone: Phone
        switch Registry.shared.resolve(a["phone"] as? String) {
        case .success(let p): phone = p
        case .failure(let e): return text(nil, e.description, isError: true)
        }
        let lane = Registry.shared.lane(phone.id)
        await lane.acquire(); defer { lane.release() }
        let stream = await Registry.shared.stream(for: phone)
        var engine: InputEngine?
        if needsHID.contains(name) {
            engine = await Registry.shared.engine(for: phone)
            if engine == nil {
                return text(phone, "Not connected to the iPhone over Bluetooth. Pair it (POST /pair, then Settings > Bluetooth on the iPhone) and keep it in range.", isError: true)
            }
        }
        let ctx = ToolContext(phone: phone, stream: stream, engine: engine)
        return await run(name, a, ctx)
    }

    static func run(_ name: String, _ a: JSON, _ c: ToolContext) async -> JSON {
        let e = c.engine
        switch name {
        case "screenshot":
            let (t, ok) = await c.settle(1500)
            return await c.shot(t, settled: ok)
        case "wait":
            await sleepMs(min(max(Int(num(a["ms"]) ?? 1000), 0), 120_000))
            let (t, ok) = await c.settle(3000)
            return await c.shot("waited; \(t)", settled: ok)
        case "find_text":
            return await findText(a, c)
        case "tap", "double_tap":
            guard let x = num(a["x"]), let y = num(a["y"]) else { return text(c.phone, "x and y are required", isError: true) }
            await e!.tap(c.frac(x, y), count: name == "tap" ? 1 : 2)
            let (t, ok) = await c.settle(settleArg(a))
            return await c.shot("\(name) done; \(t)", settled: ok)
        case "long_press":
            guard let x = num(a["x"]), let y = num(a["y"]) else { return text(c.phone, "x and y are required", isError: true) }
            await e!.longPress(c.frac(x, y), ms: Int(num(a["ms"]) ?? num(a["duration_ms"]) ?? 800))
            let (t, ok) = await c.settle(settleArg(a))
            return await c.shot("long_press done; \(t)", settled: ok)
        case "drag":
            guard let fx = num(a["from_x"]), let fy = num(a["from_y"]), let tx = num(a["to_x"]), let ty = num(a["to_y"]) else {
                return text(c.phone, "from_x, from_y, to_x, to_y are required", isError: true)
            }
            await e!.drag(from: c.frac(fx, fy), to: c.frac(tx, ty), durationMs: Int(num(a["duration_ms"]) ?? 800))
            let (t, ok) = await c.settle(settleArg(a))
            return await c.shot("drag done; \(t)", settled: ok)
        case "flick":
            guard let x = num(a["x"]), let y = num(a["y"]), let dir = a["direction"] as? String else {
                return text(c.phone, "x, y, direction are required", isError: true)
            }
            let p = c.frac(x, y)
            var to = p
            switch dir {
            case "up": to.y -= 0.3
            case "down": to.y += 0.3
            case "left": to.x -= 0.3
            default: to.x += 0.3
            }
            to = (min(max(to.x, 0), 1), min(max(to.y, 0), 1))
            await e!.flick(from: p, to: to)
            let (t, ok) = await c.settle(settleArg(a))
            return await c.shot("flick done; \(t)", settled: ok)
        case "back":
            await e!.back()
            let (t, ok) = await c.settle(settleArg(a))
            return await c.shot("back done; \(t)", settled: ok)
        case "home":
            let (t, ok) = await homeFlow(c)
            return await c.shot("home done; \(t)", settled: ok)
        case "type_text":
            let s = a["text"] as? String ?? ""
            let bad = await e!.type(s)
            if !bad.isEmpty {
                let list = bad.map { "'\($0)'" }.joined(separator: " ")
                return text(c.phone, "Nothing typed: unsupported characters \(list). Only US-keyboard ASCII can be typed.", isError: true)
            }
            let (t, ok) = await c.settle(3000)
            return await c.shot("typed \(s.count) chars; verify the field (autocorrect may alter text). \(t)", settled: ok)
        case "press_key":
            guard let k = a["key"] as? String, let (u, shift) = USKeymap.key(named: k) else {
                return text(c.phone, "unknown key", isError: true)
            }
            var mods: UInt8 = shift ? 0x02 : 0
            for m in (a["modifiers"] as? [String]) ?? [] {
                guard let bit = USKeymap.modifier(m) else { return text(c.phone, "unknown modifier \(m)", isError: true) }
                mods |= bit
            }
            for _ in 0..<max(1, Int(num(a["repeat"]) ?? 1)) { await e!.key(u, modifiers: mods) }
            let (t, ok) = await c.settle(settleArg(a))
            return await c.shot("press_key done; \(t)", settled: ok)
        case "tap_text":
            return await tapText(a, c)
        case "open_app":
            return await openApp(a, c)
        default:
            return text(c.phone, "unknown tool \(name)", isError: true)
        }
    }

    static func findText(_ a: JSON, _ c: ToolContext) async -> JSON {
        guard c.stream != nil else {
            return text(c.phone, "phoned can't see this iPhone's screen (it isn't plugged in over USB), so it can't read text on it. Plug it in, or use coordinate tools without verification.", isError: true)
        }
        _ = await c.settle(1500)
        c.refreshSize()
        let hits = OCR.find(await c.ocr(), a["query"] as? String, exact: a["exact"] as? Bool ?? false)
        let W = Double(c.size.w), H = Double(c.size.h)
        let lines: [JSON] = hits.map { h in
            ["text": h.text, "center": [Int(h.box.midX * W), Int(h.box.midY * H)],
             "box": [Int(h.box.minX * W), Int(h.box.minY * H), Int(h.box.width * W), Int(h.box.height * H)],
             "confidence": h.confidence]
        }
        let summary = hits.isEmpty ? "no matching text (screenshot \(c.size.w)x\(c.size.h))"
            : "screenshot \(c.size.w)x\(c.size.h), \(hits.count) lines:\n" + lines.map { l in
                let ct = l["center"] as! [Int], b = l["box"] as! [Int]
                return "\"\(l["text"]!)\" center=(\(ct[0]),\(ct[1])) box=(\(b[0]),\(b[1]),\(b[2]),\(b[3]))"
            }.joined(separator: "\n")
        var out = text(c.phone, summary, isError: false)
        out["lines"] = lines; out["width"] = c.size.w; out["height"] = c.size.h
        return out
    }

    static func tapText(_ a: JSON, _ c: ToolContext) async -> JSON {
        guard c.stream != nil else {
            return text(c.phone, "phoned can't see this iPhone's screen (it isn't plugged in over USB), so it can't find text on it.", isError: true)
        }
        guard let q = a["text"] as? String, !q.isEmpty else { return text(c.phone, "text is required", isError: true) }
        let index = Int(num(a["index"]) ?? 0)
        guard index >= 0 else { return text(c.phone, "index must be >= 0", isError: true) }
        _ = await c.settle(1500)
        c.refreshSize()
        let hits = OCR.find(await c.ocr(), q, exact: a["exact"] as? Bool ?? true)
        guard index < hits.count else {
            return await c.shot("text \"\(q)\" not found on screen (\(hits.count) matches); nothing tapped", settled: true, isError: true)
        }
        let h = hits[index]
        await c.engine!.tap((Double(h.box.midX), Double(h.box.midY)), count: 1)
        let (t, ok) = await c.settle(settleArg(a))
        let px = Int(h.box.midX * Double(c.size.w)), py = Int(h.box.midY * Double(c.size.h))
        return await c.shot("tapped \"\(h.text)\" at (\(px), \(py)); \(t)", settled: ok)
    }

    @discardableResult
    static func homeFlow(_ c: ToolContext) async -> (String, Bool) {
        let e = c.engine!
        let before = c.stream?.signature ?? []
        await e.escape(); await sleepMs(150)
        await e.escape(); await sleepMs(150)
        await e.home()
        var r = await c.settle(1500)
        if let s = c.stream, signatureDiff(before, s.signature) < 40 {
            await e.drag(from: (0.5, 0.998), to: (0.5, 0.5), durationMs: 250)
            r = await c.settle(1500)
        }
        return r
    }

    static func openApp(_ a: JSON, _ c: ToolContext) async -> JSON {
        guard c.stream != nil else {
            return text(c.phone, "phoned can't see this iPhone's screen (it isn't plugged in over USB), so it can't open apps by name.", isError: true)
        }
        let name = (a["name"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, InputEngine.unsupported(name).isEmpty else {
            return text(c.phone, "app name must be non-empty US-keyboard ASCII", isError: true)
        }
        let e = c.engine!
        await homeFlow(c)
        await e.spotlight()
        _ = await c.settle(1500)
        await e.key(0x04, modifiers: 0x08)
        await e.key(0x2A)
        _ = await e.type(name)
        await sleepMs(600)
        _ = await c.settle(2000)
        c.refreshSize()
        let hit = OCR.find(await c.ocr(), name, exact: true).first { $0.box.midY < 0.78 }
        guard let h = hit else {
            await e.escape()
            _ = await c.settle(1500)
            return await c.shot("No app named \"\(name)\" found in Spotlight results; nothing opened.", settled: true, isError: true)
        }
        let before = c.stream?.signature ?? []
        await e.tap((Double(h.box.midX), Double(h.box.midY)))
        let (t, ok) = await c.settle(3000)
        let px = Int(h.box.midX * Double(c.size.w)), py = Int(h.box.midY * Double(c.size.h))
        if let s = c.stream, signatureDiff(before, s.signature) < 40 {
            return await c.shot("Tapped \"\(name)\" at (\(px), \(py)) but Spotlight still appears open; verify. \(t)", settled: ok)
        }
        return await c.shot("opened \"\(name)\" (tapped Spotlight result at (\(px), \(py))); \(t)", settled: ok)
    }

    // MARK: non-phone endpoints

    static func listPhones() -> JSON {
        let ps = Registry.shared.phones()
        let rows: [JSON] = ps.map { p in
            let usb = p.udid != nil || p.camera != nil
            var reason: [String] = []
            if !p.hidReady { reason.append(p.bt == nil ? "no Bluetooth address known" : "not connected over Bluetooth; phoned tries to connect when a call names it") }
            if p.camera == nil { reason.append("no screen (not plugged in over USB)") }
            return ["id": p.id, "name": p.name, "model": p.model ?? NSNull(), "ios": p.osVersion ?? NSNull(),
                    "bluetooth_address": p.bt ?? NSNull(), "bluetooth": p.hidReady ? "connected" : "not connected",
                    "usb": usb ? "plugged in" : "not plugged in", "screen": p.camera != nil,
                    "ready": p.hidReady, "reason": reason.joined(separator: "; ")]
        }
        let summary = ps.isEmpty ? "No iPhones found. Plug one in over USB and pair it (POST /pair)."
            : "\(ps.count) iPhone(s):\n" + rows.map { "id=\($0["id"]!) name=\"\($0["name"]!)\" bluetooth=\($0["bluetooth"]!) usb=\($0["usb"]!) ready=\(($0["ready"] as! Bool) ? "yes" : "no")" }.joined(separator: "\n")
        return ["ok": !ps.isEmpty, "phones": rows, "text": summary]
    }

    static func pair() async -> JSON {
        let hid = ClassicHIDDevice.shared
        let sdp = hid.publish()
        let cod = hid.advertise(seconds: 180)
        let disc = await Discoverability.shared.start(seconds: 180)
        var at: [JSON] = []
        for u in Lockdown.shared.devices where u.trusted {
            if let b = u.bluetoothAddress { hid.knownAddresses.insert(b) }
            at.append(["udid": u.udid, "assistive_touch": Lockdown.shared.setAssistiveTouch(u.udid, true)])
        }
        let mac = Host.current().localizedName ?? "this Mac"
        let steps = """
        For the next 180 s this Mac (\(mac)) advertises as a Bluetooth keyboard/pointer.
        1. On the iPhone open Settings > Bluetooth and tap "\(mac)" under Other Devices; confirm the code.
        2. Plug the iPhone into this Mac over USB, unlock it, and tap Trust if asked.
        3. AssistiveTouch must be ON for the pointer (phoned tries to switch it on over USB; else Settings > Accessibility > Touch > AssistiveTouch).
        4. Check POST /list_phones: ready=yes means taps will work.
        """
        return ["ok": sdp && disc != "failed", "sdp_published": sdp, "class_of_device_rc": cod,
                "discoverable": disc, "assistive_touch": at, "text": steps]
    }

    static func status() -> JSON {
        let hc = IOBluetoothHostController.default()
        let hid = ClassicHIDDevice.shared
        let peers: [JSON] = hid.peers.values.sorted { $0.address < $1.address }.map { p in
            ["address": p.address, "name": p.device?.nameOrAddress ?? NSNull(), "ready": p.isReady,
             "suspended": p.suspended, "channels": p.fds.keys.sorted().map { String(format: "0x%02X", $0) },
             "failure": p.failure ?? NSNull()]
        }
        let cams: [JSON] = ScreenCapture.devices().map { ["name": $0.localizedName, "id": $0.uniqueID, "model": $0.modelID] }
        let usb: [JSON] = Lockdown.shared.devices.map { u in
            ["udid": u.udid, "trusted": u.trusted, "name": u.name ?? NSNull(), "product_type": u.productType ?? NSNull(),
             "bluetooth_address": u.bluetoothAddress ?? NSNull(), "assistive_touch": u.assistiveTouchOn ?? NSNull()]
        }
        return [
            "ok": true,
            "bluetooth": ["power": hc.map { $0.powerState == kBluetoothHCIPowerStateON ? "on" : "off" } ?? "no controller",
                          "address": hc?.addressAsString() ?? NSNull(),
                          "class_of_device": hc.map { String(format: "0x%06X", $0.classOfDevice()) } ?? NSNull(),
                          "sdp_published": hid.record != nil,
                          "sdp_handle": String(format: "0x%08X", hid.recordHandle),
                          "discoverable": Discoverability.shared.isDiscoverable(),
                          "discoverable_strategy": Discoverability.shared.strategy ?? NSNull(),
                          "classic_peer_api": ClassicHIDDevice.classicPeerAPIPresent,
                          "swizzled": hid.swizzled] as JSON,
            "peers": peers,
            "peers_ready": peers.filter { $0["ready"] as? Bool == true }.count,
            "capture_devices": cams,
            "mobile_device": ["loaded": Lockdown.shared.loaded, "error": Lockdown.shared.loadError ?? NSNull()] as JSON,
            "usb_phones": usb,
        ]
    }

    static func route(_ path: String, _ body: JSON) async -> JSON? {
        let name = path.split(separator: "?").first.map { String($0.dropFirst()) } ?? ""
        switch name {
        case "status": return status()
        case "list_phones": return listPhones()
        case "pair": return await pair()
        default: return all.contains(name) ? await call(name, body) : nil
        }
    }
}

// MARK: - HTTP (loopback only, JSON in/out, Connection: close)

final class HTTPServer {
    let port: UInt16
    var listener: NWListener?
    init(port: UInt16) { self.port = port }

    func start() throws {
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)
        let l = try NWListener(using: params)
        l.newConnectionHandler = { [weak self] c in self?.accept(c) }
        l.stateUpdateHandler = { st in
            if case .ready = st { log("phoned: listening on http://127.0.0.1:\(self.port)") }
            if case .failed(let e) = st { log("phoned: listener failed \(e)"); exit(1) }
        }
        l.start(queue: .main)
        listener = l
    }

    private func accept(_ c: NWConnection) {
        c.start(queue: .main)
        receive(c, Data())
    }

    private func receive(_ c: NWConnection, _ buf: Data) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, done, err in
            guard let self else { return }
            var b = buf
            if let data { b.append(data) }
            if let req = Self.parse(b) {
                if req.method == "GET", req.path.hasPrefix("/stream") {
                    Task { @MainActor in await self.mjpeg(c, query: req.path) }
                    return
                }
                Task { @MainActor in self.respond(c, await self.handle(req.method, req.path, req.body)) }
            } else if done || err != nil {
                c.cancel()
            } else {
                self.receive(c, b)
            }
        }
    }

    static func parse(_ b: Data) -> (method: String, path: String, body: Data)? {
        guard let r = b.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let head = String(decoding: b[..<r.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        let first = head.first?.split(separator: " ") ?? []
        guard first.count >= 2 else { return ("GET", "/", Data()) }
        var len = 0
        for h in head.dropFirst() {
            let kv = h.split(separator: ":", maxSplits: 1)
            if kv.count == 2, kv[0].lowercased() == "content-length" { len = Int(kv[1].trimmingCharacters(in: .whitespaces)) ?? 0 }
        }
        let body = b[r.upperBound...]
        guard body.count >= len else { return nil }
        return (String(first[0]), String(first[1]), Data(body.prefix(len)))
    }

    @MainActor
    private func handle(_ method: String, _ path: String, _ body: Data) async -> (Int, JSON) {
        let args: JSON
        if body.isEmpty { args = [:] } else {
            guard let j = try? JSONSerialization.jsonObject(with: body) as? JSON else { return (400, ["ok": false, "text": "body must be a JSON object"]) }
            args = j
        }
        let t0 = Date()
        guard let out = await Tools.route(path, args) else { return (404, ["ok": false, "text": "not found: \(path)"]) }
        log("\(method) \(path) -> ok=\(out["ok"] ?? "?") in \(Int(Date().timeIntervalSince(t0) * 1000)) ms")
        return (200, out)
    }

    /// GET /stream.mjpeg[?phone=<id>&fps=60&max=960&q=0.6]: live MJPEG of the phone screen for the UI.
    /// Sends a frame whenever the capture produced a new one (up to `fps`), one in flight at a time.
    @MainActor
    private func mjpeg(_ c: NWConnection, query path: String) async {
        let items = URLComponents(string: "http://x\(path)")?.queryItems ?? []
        func q(_ k: String) -> String? { items.first { $0.name == k }?.value }
        let fps = min(max(Double(q("fps") ?? "60") ?? 60, 1), 60)
        let maxSide = min(max(Double(q("max") ?? "960") ?? 960, 200), 1600)
        let quality = min(max(Double(q("q") ?? "0.6") ?? 0.6, 0.2), 0.95)
        guard case .success(let phone) = Registry.shared.resolve(q("phone")),
              let stream = await Registry.shared.stream(for: phone) else {
            let msg = Data("HTTP/1.1 503 Service Unavailable\r\nContent-Type: text/plain\r\nConnection: close\r\n\r\nno screen\n".utf8)
            c.send(content: msg, completion: .contentProcessed { _ in c.cancel() })
            return
        }
        let head = "HTTP/1.1 200 OK\r\nContent-Type: multipart/x-mixed-replace; boundary=frame\r\n"
            + "Cache-Control: no-cache, no-store\r\nAccess-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n"
        c.send(content: Data(head.utf8), completion: .contentProcessed { _ in })
        log("stream: client connected (\(Int(fps)) fps max, \(Int(maxSide)) px)")
        let interval = 1.0 / fps
        Task.detached {
            var lastCount = -1
            var lastSent = 0.0
            while true {
                let t0 = CACurrentMediaTime()
                let count = stream.frameCount
                // new frame, or a 1 s keep-alive so a static screen still shows up
                if count != lastCount || t0 - lastSent > 1.0, let j = stream.jpeg(maxSide: maxSide, quality: quality) {
                    lastCount = count; lastSent = t0
                    var part = Data("--frame\r\nContent-Type: image/jpeg\r\nContent-Length: \(j.data.count)\r\n\r\n".utf8)
                    part.append(j.data); part.append(Data("\r\n".utf8))
                    let ok: Bool = await withCheckedContinuation { cont in
                        c.send(content: part, completion: .contentProcessed { err in cont.resume(returning: err == nil) })
                    }
                    if !ok { break }
                }
                let wait = interval - (CACurrentMediaTime() - t0)
                if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1e9)) }
                if case .cancelled = c.state { break }
                if case .failed = c.state { break }
            }
            log("stream: client gone")
            c.cancel()
        }
    }

    private func respond(_ c: NWConnection, _ r: (Int, JSON)) {
        let body = (try? JSONSerialization.data(withJSONObject: r.1, options: [.sortedKeys])) ?? Data("{}".utf8)
        let reason = [200: "OK", 400: "Bad Request", 404: "Not Found"][r.0] ?? "OK"
        var out = Data("HTTP/1.1 \(r.0) \(reason)\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n".utf8)
        out.append(body)
        c.send(content: out, completion: .contentProcessed { _ in c.cancel() })
    }
}
