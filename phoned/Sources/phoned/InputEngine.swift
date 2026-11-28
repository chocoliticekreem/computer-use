import Foundation

// MARK: - US keymap (doc 01 §5.5)

enum USKeymap {
    static let named: [String: UInt8] = [
        "enter": 0x28, "return": 0x28, "escape": 0x29, "esc": 0x29, "backspace": 0x2A, "tab": 0x2B,
        "space": 0x2C, "right": 0x4F, "arrow_right": 0x4F, "left": 0x50, "arrow_left": 0x50,
        "down": 0x51, "arrow_down": 0x51, "up": 0x52, "arrow_up": 0x52,
    ]
    static let symbols: [Character: (UInt8, Bool)] = [
        "\n": (0x28, false), "\t": (0x2B, false), " ": (0x2C, false),
        "-": (0x2D, false), "_": (0x2D, true), "=": (0x2E, false), "+": (0x2E, true),
        "[": (0x2F, false), "{": (0x2F, true), "]": (0x30, false), "}": (0x30, true),
        "\\": (0x31, false), "|": (0x31, true), ";": (0x33, false), ":": (0x33, true),
        "'": (0x34, false), "\"": (0x34, true), "`": (0x35, false), "~": (0x35, true),
        ",": (0x36, false), "<": (0x36, true), ".": (0x37, false), ">": (0x37, true),
        "/": (0x38, false), "?": (0x38, true), "!": (0x1E, true), "@": (0x1F, true),
        "#": (0x20, true), "$": (0x21, true), "%": (0x22, true), "^": (0x23, true),
        "&": (0x24, true), "*": (0x25, true), "(": (0x26, true), ")": (0x27, true),
    ]

    static func usage(for ch: Character) -> (UInt8, Bool)? {
        guard ch.unicodeScalars.count == 1, let s = ch.unicodeScalars.first, s.isASCII else { return nil }
        let v = UInt8(s.value)
        switch v {
        case 0x61...0x7A: return (v - 0x5D, false)
        case 0x41...0x5A: return (v - 0x3D, true)
        case 0x31...0x39: return (v - 0x13, false)
        case 0x30: return (0x27, false)
        default: return symbols[ch]
        }
    }

    static func key(named name: String) -> (UInt8, Bool)? {
        if let u = named[name.lowercased()] { return (u, false) }
        guard name.count == 1, let c = name.first else { return nil }
        return usage(for: c)
    }

    static func modifier(_ name: String) -> UInt8? {
        switch name.lowercased() {
        case "ctrl", "control": return 0x01
        case "shift": return 0x02
        case "alt", "option", "alternate": return 0x04
        case "cmd", "command": return 0x08
        default: return nil
        }
    }
}

// MARK: - Sink

@MainActor
struct PhoneSink {
    let address: String
    var isReady: Bool { ClassicHIDDevice.shared.peers[normAddr(address)]?.isReady ?? false }
    func sendPointer(_ r: PointerReport) { ClassicHIDDevice.shared.sendPointer(address, r) }
    func sendKeyboard(_ mods: UInt8, _ keys: [UInt8]) { ClassicHIDDevice.shared.sendKeyboard(address, mods, keys) }
}

// MARK: - InputEngine (doc 01 §5)

typealias Pt = (x: Double, y: Double)

@MainActor
final class InputEngine {
    let sink: PhoneSink
    var glideMs = 250
    var pressMs = 120
    var dragHz = 125.0
    var reportGapMs = 50

    init(sink: PhoneSink) { self.sink = sink }

    private func send(_ p: Pt, _ b: UInt32) { sink.sendPointer(PointerReport(x: p.x, y: p.y, buttons: b)) }
    private static func ease(_ t: Double) -> Double { t < 0.5 ? 2 * t * t : 1 - pow(2 - 2 * t, 2) / 2 }
    private func lerp(_ a: Pt, _ b: Pt, _ e: Double) -> Pt { (a.x + (b.x - a.x) * e, a.y + (b.y - a.y) * e) }

    func move(_ p: Pt) async { send(p, 0); await sleepMs(reportGapMs) }

    func tap(_ p: Pt, count: Int = 1) async {
        send(p, 0); await sleepMs(glideMs)
        for i in 0..<count {
            send(p, 1); await sleepMs(pressMs)
            send(p, 0)
            if i < count - 1 { await sleepMs(90) }
        }
        await sleepMs(reportGapMs)
    }

    func longPress(_ p: Pt, ms: Int) async {
        send(p, 0); await sleepMs(glideMs)
        send(p, 1); await sleepMs(ms)
        send(p, 0); await sleepMs(reportGapMs)
    }

    func drag(from a: Pt, to b: Pt, durationMs d: Int = 800, holdFirstMs h: Int = 0, settleMs s: Int = 60) async {
        send(a, 0); await sleepMs(glideMs)
        send(a, 1); await sleepMs(h)
        var steps = Int(Double(d) / 1000 * dragHz)
        if steps < 3 { steps = 2 }
        let stepMs = Int(1000 / dragHz)
        for i in 1...steps {
            send(lerp(a, b, Self.ease(Double(i) / Double(steps))), 1); await sleepMs(stepMs)
        }
        await sleepMs(s)
        send(b, 0); await sleepMs(reportGapMs)
    }

    func flick(from a: Pt, to b: Pt) async {
        send(a, 0); await sleepMs(glideMs)
        send(a, 1); await sleepMs(30)
        let steps = max(2, Int(dragHz * 0.09))
        let stepMs = Int(1000 / dragHz)
        for i in 1...steps {
            send(lerp(a, b, Self.ease(Double(i) / Double(steps))), 1); await sleepMs(stepMs)
        }
        send(b, 0); await sleepMs(reportGapMs)
    }

    func back() async { await flick(from: (0.005, 0.5), to: (0.45, 0.5)) }

    func key(_ usage: UInt8, modifiers mods: UInt8 = 0) async {
        if mods != 0 { sink.sendKeyboard(mods, []); await sleepMs(reportGapMs) }
        sink.sendKeyboard(mods, [usage]); await sleepMs(reportGapMs)
        sink.sendKeyboard(mods, []); await sleepMs(reportGapMs)
        if mods != 0 { sink.sendKeyboard(0, []); await sleepMs(reportGapMs) }
    }

    func home() async { await key(0x0B, modifiers: 0x08) }
    func spotlight() async { await key(0x2C, modifiers: 0x08) }
    func escape() async { await key(0x29) }

    static func unsupported(_ text: String) -> [Character] { text.filter { USKeymap.usage(for: $0) == nil } }

    /// Returns the unsupported characters; types nothing if there are any.
    func type(_ text: String) async -> [Character] {
        let bad = Self.unsupported(text)
        if !bad.isEmpty { return bad }
        let gap = reportGapMs
        sink.sendKeyboard(0, [])
        // iOS drops the first keystroke after the link has been idle / after a pointer click focused the
        // field ("12" arrived as "2"). Wake the keyboard path with a bare Shift tap, then give it a beat.
        await sleepMs(120)
        sink.sendKeyboard(0x02, []); await sleepMs(60)
        sink.sendKeyboard(0, []); await sleepMs(150)
        var shiftHeld = false
        for ch in text {
            guard let (u, shift) = USKeymap.usage(for: ch) else { continue }
            if shift && !shiftHeld { sink.sendKeyboard(0x02, []); await sleepMs(gap) }
            if !shift && shiftHeld { sink.sendKeyboard(0, []); await sleepMs(gap) }
            let m: UInt8 = shift ? 0x02 : 0
            sink.sendKeyboard(m, [u]); await sleepMs(gap)
            sink.sendKeyboard(m, []); await sleepMs(gap)
            shiftHeld = shift
        }
        sink.sendKeyboard(0, []); await sleepMs(reportGapMs)
        return []
    }
}
