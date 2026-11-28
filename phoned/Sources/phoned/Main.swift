import AVFoundation
import CoreBluetooth
import Foundation
import IOBluetooth

@main
enum Phoned {
    static let port: UInt16 = 47802

    @MainActor
    static func main() {
        let cmd = CommandLine.arguments.dropFirst().first ?? "serve"
        switch cmd {
        case "serve": serve()
        case "doctor": doctor()
        default:
            print("usage: phoned [serve|doctor]")
            exit(2)
        }
    }

    static func pumpRunLoop(_ seconds: Double) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    @MainActor
    static func serve() {
        let server = HTTPServer(port: port)
        do { try server.start() } catch { log("phoned: cannot listen on \(port): \(error)"); exit(1) }
        // Loading the CoreMediaIO screen-capture plugins takes seconds; keep the main thread free for the API.
        DispatchQueue.global().async { ScreenCapture.allow(true) }
        var central: CBCentralManager?
        if CBCentralManager.authorization == .notDetermined {
            central = CBCentralManager(delegate: nil, queue: nil)  // triggers the Bluetooth permission prompt
        }
        _ = central
        Lockdown.shared.start()
        let hid = ClassicHIDDevice.shared
        hid.installSwizzle()
        hid.publish()
        hid.watchConnections()
        for a in hid.knownAddresses { hid.hook(hid.peer(a)) }
        Task { @MainActor in
            for a in hid.knownAddresses where IOBluetoothDevice(addressString: a)?.isConnected() == true {
                _ = await hid.connect(a)
            }
        }
        var sources: [DispatchSourceSignal] = []
        for sig in [SIGINT, SIGTERM] {
            signal(sig, SIG_IGN)
            let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            src.setEventHandler {
                MainActor.assumeIsolated {
                    if Discoverability.shared.strategy != nil { Discoverability.shared.end() }
                    hid.unpublish()
                }
                exit(0)
            }
            src.resume()
            sources.append(src)
        }
        _ = sources
        RunLoop.main.run()
    }

    @MainActor
    static func doctor() {
        func row(_ k: String, _ v: Any) { print("  \(k.padding(toLength: 42, withPad: " ", startingAt: 0)) \(v)") }
        let authNames = ["notDetermined", "restricted", "denied", "allowedAlways"]

        print("Bluetooth")
        row("TCC authorization", authNames[Int(CBCentralManager.authorization.rawValue)])
        if let hc = IOBluetoothHostController.default() {
            row("controller power", hc.powerState == kBluetoothHCIPowerStateON ? "on" : "off")
            row("controller address", hc.addressAsString() ?? "?")
            row("class of device", String(format: "0x%06X", hc.classOfDevice()))
        } else { row("controller", "NOT FOUND") }
        let hid = ClassicHIDDevice.shared
        if hid.publish() {
            row("SDP publish", String(format: "ok (handle 0x%08X), removed again", hid.recordHandle))
            hid.unpublish()
        } else { row("SDP publish", "FAILED") }
        let cbp: AnyClass? = objcClass("CBClassicPeer")
        row("CBClassicPeer class", cbp != nil ? "present" : "MISSING")
        for s in ["openL2CAPChannel:", "setConnectL2CAPCallback:", "setDisconnectL2CAPCallback:", "handleL2CAPChannelOpened:"] {
            row("  -\(s)", cbp.flatMap { class_getInstanceMethod($0, NSSelectorFromString(s)) } != nil ? "present" : "MISSING")
        }
        let ch: AnyClass? = objcClass("CBL2CAPChannel")
        row("CBL2CAPChannel PSM/socketFD", ch.map { class_getInstanceMethod($0, NSSelectorFromString("socketFD")) != nil
            && class_getInstanceMethod($0, NSSelectorFromString("PSM")) != nil ? "present" : "MISSING" } ?? "MISSING")
        let probe = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice])?.first
        row("-[IOBluetoothDevice classicPeer]", probe.map { callObj($0, "classicPeer").map { "\(type(of: $0))" } ?? "nil" } ?? "no paired device to probe")
        if let c = coordinator() {
            row("coordinator", "present")
            row("  classicManager", callObj(c, "classicManager").map { "\(type(of: $0))" } ?? "nil")
            row("  isDiscoverable", Discoverability.shared.isDiscoverable())
        } else { row("coordinator", "MISSING") }
        let iob = dlopen("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth", RTLD_NOW)
        row("IOBluetoothPreferenceSetDiscoverableState", iob.flatMap { dlsym($0, "IOBluetoothPreferenceSetDiscoverableState") } != nil ? "present" : "missing")
        row("system_profiler discoverable", Discoverability.profilerDiscoverable())
        row("paired devices", (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice])?.count ?? 0)
        let known = hid.knownAddresses
        row("phones known to phoned", known.isEmpty ? "none" : known.sorted().joined(separator: ", "))

        print("Screen")
        let camAuth = ["notDetermined", "restricted", "denied", "authorized"][AVCaptureDevice.authorizationStatus(for: .video).rawValue]
        row("camera authorization", camAuth)
        row("allow screen-capture devices", "status \(ScreenCapture.allow(true))")

        print("Device (MobileDevice lockdown)")
        Lockdown.shared.start()
        row("MobileDevice dlopen", Lockdown.shared.loaded ? "ok" : "FAILED (\(Lockdown.shared.loadError ?? "?"))")
        row("notification subscribe", Lockdown.shared.subscribed ? "ok" : "no")

        pumpRunLoop(2.5)  // let capture devices appear and lockdown attach callbacks fire
        let cams = ScreenCapture.devices()
        print("Screen capture devices (.external, muxed): \(cams.count)")
        for d in cams { row("  \(d.localizedName)", "id=\(d.uniqueID) model=\(d.modelID)") }
        Lockdown.shared.refreshAll()
        let usb = Lockdown.shared.devices
        print("iPhones on USB: \(usb.count)")
        for u in usb {
            row("  \(u.udid)", "trusted=\(u.trusted) name=\(u.name ?? "?") type=\(u.productType ?? "?") ios=\(u.osVersion ?? "?") bt=\(u.bluetoothAddress ?? "?") assistiveTouch=\(u.assistiveTouchOn.map { "\($0)" } ?? "?")")
        }
        if usb.isEmpty && cams.isEmpty { print("  (no iPhone attached: plug one in over USB, unlock it and tap Trust)") }
    }
}
