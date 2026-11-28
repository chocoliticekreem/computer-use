import AVFoundation
import CoreImage
import CoreMediaIO
import Foundation
import ImageIO
import QuartzCore
import UniformTypeIdentifiers
import Vision

// MARK: - CoreMediaIO opt-in (doc 02 §2.1)

enum ScreenCapture {
    @discardableResult
    static func allow(_ on: Bool) -> OSStatus {
        var addr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyAllowScreenCaptureDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var v: UInt32 = on ? 1 : 0
        let st = CMIOObjectSetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &addr, 0, nil, 4, &v)
        log("screen: allow screen capture devices -> \(st)")
        return st
    }

    static func devices() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.external], mediaType: .muxed, position: .unspecified).devices
    }

    static func normID(_ s: String) -> String { s.replacingOccurrences(of: "-", with: "").lowercased() }
}

// MARK: - Signature (doc 02 §4.1, §4.2)

func frameSignature(_ pb: CVPixelBuffer) -> [UInt8] {
    CVPixelBufferLockBaseAddress(pb, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(pb)?.assumingMemoryBound(to: UInt8.self) else { return [] }
    let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb), bpr = CVPixelBufferGetBytesPerRow(pb)
    var out = [UInt8](); out.reserveCapacity(2048)
    for r in 0..<64 {
        let y = (r * h + h / 2) / 64
        for c in 0..<32 {
            let x = (c * w + w / 2) / 32
            let p = base + y * bpr + x * 4
            out.append(UInt8((Int(p[0]) + 2 * Int(p[1]) + Int(p[2])) >> 2))
        }
    }
    return out
}

func signatureDiff(_ a: [UInt8], _ b: [UInt8]) -> Int {
    guard !a.isEmpty, a.count == b.count else { return .max }
    return zip(a, b).filter { abs(Int($0) - Int($1)) > 12 }.count
}

// MARK: - ScreenStream (doc 02 §2.4, §2.5)

final class ScreenStream: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    let queue = DispatchQueue(label: "phoned.screen")
    let lock = NSLock()
    let ciContext = CIContext()
    let device: AVCaptureDevice
    private var latest: CVPixelBuffer?
    private(set) var frameCount = 0
    private var lastSig: [UInt8] = []
    private var lastChange = CACurrentMediaTime()

    init(device: AVCaptureDevice) throws {
        self.device = device
        super.init()
        session.beginConfiguration()
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw PhonedError("cannot add input") }
        session.addInput(input)
        let out = AVCaptureVideoDataOutput()
        out.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        out.alwaysDiscardsLateVideoFrames = true
        out.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(out) else { throw PhonedError("cannot add output") }
        session.addOutput(out)
        session.commitConfiguration()
        session.startRunning()
        log("screen: started \(device.localizedName) id=\(device.uniqueID) model=\(device.modelID)")
    }

    var isRunning: Bool { session.isRunning && device.isConnected }

    func stop() {
        session.stopRunning()
        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sb: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        let sig = frameSignature(pb)
        lock.lock()
        if signatureDiff(sig, lastSig) > 3 { lastChange = CACurrentMediaTime() }
        lastSig = sig; latest = pb; frameCount += 1
        lock.unlock()
    }

    var latestPixelBuffer: CVPixelBuffer? { lock.lock(); defer { lock.unlock() }; return latest }
    var signature: [UInt8] { lock.lock(); defer { lock.unlock() }; return lastSig }
    var hasFrame: Bool { latestPixelBuffer != nil }

    // doc 02 §4.3
    func waitForSettle(minMs: Int, quietMs: Int, maxMs: Int) async -> (ms: Int, settled: Bool) {
        let t0 = CACurrentMediaTime()
        await sleepMs(minMs)
        while true {
            let elapsed = Int((CACurrentMediaTime() - t0) * 1000)
            let lc = lock.withLock { lastChange }
            let quiet = (CACurrentMediaTime() - lc) * 1000
            if Double(quietMs) <= quiet || maxMs <= elapsed { return (elapsed, Double(quietMs) <= quiet) }
            await sleepMs(50)
        }
    }

    func fullImage() -> CGImage? {
        guard let pb = latestPixelBuffer else { return nil }
        let img = CIImage(cvPixelBuffer: pb)
        return ciContext.createCGImage(img, from: img.extent)
    }

    // doc 02 §2.5: longest side <= maxSide (never upscale), JPEG at `quality`.
    func jpeg(maxSide: Double = 1280, quality: Double = 0.8) -> (data: Data, w: Int, h: Int)? {
        guard let pb = latestPixelBuffer else { return nil }
        var img = CIImage(cvPixelBuffer: pb)
        let w = img.extent.width, h = img.extent.height
        let scale = maxSide / max(w, h)
        if scale < 1 { img = img.transformed(by: CGAffineTransform(scaleX: scale, y: scale)) }
        guard let cg = ciContext.createCGImage(img, from: img.extent.integral) else { return nil }
        let data = NSMutableData()
        guard let dst = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dst, cg, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dst) else { return nil }
        return (data as Data, cg.width, cg.height)
    }
}

// MARK: - OCR (doc 02 §5)

struct TextHit {
    let text: String
    let box: CGRect  // normalized, top-left origin
    let confidence: Float
}

enum OCR {
    static func recognize(_ cg: CGImage) -> [TextHit] {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        guard (try? handler.perform([req])) != nil else { return [] }
        return (req.results ?? []).compactMap { obs in
            guard let top = obs.topCandidates(1).first else { return nil }
            let bb = obs.boundingBox
            return TextHit(text: top.string, box: CGRect(x: bb.minX, y: 1 - bb.maxY, width: bb.width, height: bb.height),
                           confidence: top.confidence)
        }
    }

    static func norm(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Filter (exact or substring), sorted topmost first (stable).
    static func find(_ hits: [TextHit], _ query: String?, exact: Bool) -> [TextHit] {
        let filtered: [TextHit]
        if let q0 = query, !q0.isEmpty {
            let q = norm(q0)
            filtered = hits.filter { exact ? norm($0.text) == q : norm($0.text).contains(q) }
        } else { filtered = hits }
        return filtered.enumerated().sorted { a, b in
            a.element.box.minY == b.element.box.minY ? a.offset < b.offset : a.element.box.minY < b.element.box.minY
        }.map(\.element)
    }
}

struct PhonedError: Error, CustomStringConvertible {
    let description: String
    init(_ s: String) { description = s }
}
