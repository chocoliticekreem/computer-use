// Bonk: a parody rides + e-scooter app. Zoom zoom, mostly.
import SwiftUI

let bongoBrand = Brand(name: "Bonk", primary: Color(hex: 0x1FA35B), accent: Color(hex: 0x0B3D2A),
                       background: Color(hex: 0xF3F6F4))

@main struct BongoApp: App {
    @StateObject var state = DemoState()
    var body: some Scene {
        WindowGroup {
            BongoRoot()
                .environmentObject(state)
                .environment(\.brand, bongoBrand)
                .tint(bongoBrand.primary)
        }
    }
}

struct Scooter: Identifiable, Hashable {
    var id: String
    var battery: Int
    var metres: Int
    var street: String
    var range: String
}

let scooters: [Scooter] = [
    Scooter(id: "B-4021", battery: 92, metres: 80, street: "Old Street roundabout", range: "28 km"),
    Scooter(id: "B-3377", battery: 64, metres: 140, street: "City Road, by the bins", range: "19 km"),
    Scooter(id: "B-1180", battery: 31, metres: 210, street: "Bunhill Fields gate", range: "9 km"),
    Scooter(id: "B-0666", battery: 12, metres: 350, street: "In a canal (probably)", range: "3 km"),
]

let unlockFee = 1.00
let perMinute = 0.22

struct BongoRide: Hashable { var name: String; var blurb: String; var price: Double; var eta: Int; var icon: String }
let bongoRides = [
    BongoRide(name: "Bonk", blurb: "Everyday rides", price: 9.80, eta: 3, icon: "car.fill"),
    BongoRide(name: "Bonk Green", blurb: "Electric cars. Smug included.", price: 11.20, eta: 5, icon: "leaf.fill"),
    BongoRide(name: "Bonk Comfort", blurb: "Top-rated drivers, newer cars", price: 13.60, eta: 6, icon: "car.side.fill"),
    BongoRide(name: "Bonk Drum", blurb: "Comes with a live drummer. Loud.", price: 24.00, eta: 15, icon: "music.note"),
]

enum BongoRoute: Hashable { case scooter(String), riding(String), rides(String), searching(String), settings }

final class BongoNav: ObservableObject { @Published var path: [BongoRoute] = []; @Published var acct: [BongoRoute] = [] }

struct BongoRoot: View {
    @StateObject var nav = BongoNav()
    @State private var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $nav.path) { BongoHome().navigationDestination(for: BongoRoute.self, destination: dest) }
                .environment(\.popToRoot, { nav.path = [] })
                .tabItem { Label("Home", systemImage: "scooter") }.tag(0)
            NavigationStack { BongoHistory() }
                .tabItem { Label("Activity", systemImage: "clock.fill") }.tag(1)
            NavigationStack(path: $nav.acct) { BongoAccount().navigationDestination(for: BongoRoute.self, destination: dest) }
                .tabItem { Label("Account", systemImage: "person.fill") }.tag(2)
        }
        .environmentObject(nav)
    }

    @ViewBuilder func dest(_ r: BongoRoute) -> some View {
        switch r {
        case .scooter(let id): ScooterDetail(s: scooters.first { $0.id == id }!)
        case .riding(let id): RidingView(s: scooters.first { $0.id == id }!)
        case .rides(let to): BongoRideOptions(to: to)
        case .searching(let r): BongoSearching(ride: r)
        case .settings: DemoSettingsView()
        }
    }
}

struct MiniMap: View {
    var pins: Int = 4
    var body: some View {
        ZStack {
            Color(hex: 0xE3EDE6)
            Canvas { ctx, size in
                for i in stride(from: -40.0, through: size.width, by: 60) {
                    ctx.stroke(Path { $0.move(to: CGPoint(x: i, y: 0)); $0.addLine(to: CGPoint(x: i + 60, y: size.height)) }, with: .color(.white), lineWidth: 8)
                }
                for j in stride(from: 0.0, through: size.height, by: 56) {
                    ctx.stroke(Path { $0.move(to: CGPoint(x: 0, y: j)); $0.addLine(to: CGPoint(x: size.width, y: j - 10)) }, with: .color(.white), lineWidth: 5)
                }
            }
            ForEach(0..<pins, id: \.self) { i in
                Image(systemName: "scooter").font(.headline).foregroundStyle(.white)
                    .frame(width: 34, height: 34).background(bongoBrand.primary, in: Circle())
                    .offset(x: [-90, 40, 110, -20][i % 4], y: [-30, -60, 30, 50][i % 4])
            }
            Image(systemName: "location.circle.fill").font(.system(size: 30)).foregroundStyle(.blue)
        }
    }
}

struct BongoHome: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var nav: BongoNav
    @State private var mode = "Scooters"
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text("bonk").font(.system(size: 30, weight: .heavy, design: .rounded)).foregroundStyle(brand.primary)
                    Text("Hop on.").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                Spacer()
                Picker("Mode", selection: $mode) {
                    Text("Ride").tag("Ride")
                    Text("Scooters").tag("Scooters")
                }
                .pickerStyle(.segmented).frame(width: 200)
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            MiniMap().frame(height: 230)
            if mode == "Scooters" {
                List {
                    Section {
                        ForEach(scooters) { s in
                            NavigationLink(value: BongoRoute.scooter(s.id)) {
                                HStack(spacing: 14) {
                                    SymbolTile(symbol: "scooter", color: brand.primary, size: 48)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("Scooter \(s.id)").font(.headline)
                                        Text("\(s.metres) m away · \(s.street)").font(.subheadline).foregroundStyle(.secondary)
                                        Text("Unlock \(gbp(unlockFee)) + \(gbp(perMinute))/min").font(.subheadline.weight(.semibold))
                                    }
                                    Spacer()
                                    Label("\(s.battery)%", systemImage: s.battery > 50 ? "battery.75" : "battery.25")
                                        .font(.subheadline.weight(.semibold)).foregroundStyle(s.battery > 20 ? .green : .red)
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    } header: { Text("Scooters nearby").font(.headline).foregroundStyle(.primary).textCase(nil) }
                }
                .listStyle(.plain)
            } else {
                List {
                    Section {
                        ForEach(["King's Cross St Pancras", "Shoreditch High Street", "Camden Market", "Heathrow Terminal 5"], id: \.self) { p in
                            NavigationLink(value: BongoRoute.rides(p)) {
                                RowCell(icon: "mappin.circle.fill", title: p, subtitle: "Suggested destination", chevron: false)
                            }
                        }
                    } header: { Text("Where to?").font(.headline).foregroundStyle(.primary).textCase(nil) }
                }
                .listStyle(.plain)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct ScooterDetail: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var nav: BongoNav
    var s: Scooter
    @State private var confirm = false
    var body: some View {
        VStack(spacing: 0) {
            MiniMap(pins: 1).frame(height: 220)
            VStack(alignment: .leading, spacing: 14) {
                Text("Scooter \(s.id)").font(.title.weight(.bold))
                HStack(spacing: 20) {
                    Label("\(s.battery)%", systemImage: "battery.75")
                    Label(s.range + " range", systemImage: "road.lanes")
                    Label("\(s.metres) m", systemImage: "figure.walk")
                }
                .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Card(padding: 12) {
                    PriceLine(label: "Unlock fee", value: gbp(unlockFee))
                    PriceLine(label: "Per minute", value: gbp(perMinute))
                    PriceLine(label: "Parking outside a zone", value: gbp(15), info: "Please don't park it in the canal")
                }
                .padding(.horizontal, -16)
                InfoBanner(icon: "shield.fill", title: "Ride safe", message: "Helmets recommended. One rider only. No pavement drifting.", color: brand.primary)
                    .padding(.horizontal, -16)
                Spacer()
                PrimaryButton("Unlock scooter") { confirm = true }
            }
            .padding(16)
        }
        .navigationTitle("Scooter")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $confirm) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Start your ride?").font(.title2.weight(.bold))
                Text("You'll pay \(gbp(unlockFee)) to unlock and \(gbp(perMinute)) per minute, charged to Visa •••• 4242 when you end the ride.")
                    .foregroundStyle(.secondary)
                Spacer()
                PrimaryButton("Confirm unlock") {
                    confirm = false
                    nav.path.append(.riding(s.id))
                }
            }
            .padding(20)
            .presentationDetents([.fraction(0.35)])
        }
    }
}

struct RidingView: View {
    @Environment(\.brand) var brand
    @Environment(\.popToRoot) var popToRoot
    @EnvironmentObject var state: DemoState
    var s: Scooter
    @State private var start = Date()
    @State private var ended: (Int, Double, String)?
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let secs = Int(ctx.date.timeIntervalSince(start))
            let mins = max(1, Int(ceil(Double(secs) / 60)))
            let cost = unlockFee + Double(mins) * perMinute
            VStack(spacing: 18) {
                MiniMap(pins: 0).frame(height: 240)
                Text("Riding \(s.id)").font(.title.weight(.bold))
                Text(String(format: "%02d:%02d", secs / 60, secs % 60)).font(.system(size: 56, weight: .heavy).monospacedDigit())
                Text("Current cost \(gbp(cost))").font(.title3.weight(.semibold)).foregroundStyle(brand.primary)
                Spacer()
                PrimaryButton("End ride", color: .black) {
                    ended = (mins, cost, "BG-" + String(Int.random(in: 10000..<99999)))
                }
                .padding(.horizontal, 16)
            }
        }
        .navigationBarBackButtonHidden(true)
        .navigationTitle("Ride in progress")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: Binding(get: { ended != nil }, set: { if !$0 { ended = nil } })) {
            ConfirmationView(title: "Ride ended", message: "Thanks for riding with Bonk. Scooter parked in a zone (we'll trust you).",
                             reference: ended?.2, amount: gbp(ended?.1 ?? 0), amountLabel: "\(ended?.0 ?? 1) min ride") {
                ended = nil
                popToRoot()
            }
        }
    }
}

struct BongoRideOptions: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var nav: BongoNav
    var to: String
    @State private var sel = "Bonk"
    @State private var confirm = false
    var body: some View {
        VStack(spacing: 0) {
            MiniMap(pins: 2).frame(height: 180)
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(bongoRides, id: \.name) { r in
                        Button { sel = r.name } label: {
                            HStack(spacing: 14) {
                                Image(systemName: r.icon).font(.title2).frame(width: 50)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(r.name).font(.headline)
                                    Text("\(r.eta) min away · \(r.blurb)").font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(gbp(r.price)).font(.headline)
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12).stroke(sel == r.name ? brand.primary : .clear, lineWidth: 2.5))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12)
            }
            BottomBar { PrimaryButton("Request \(sel)") { confirm = true } }
        }
        .navigationTitle(to)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $confirm) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Confirm pickup").font(.title2.weight(.bold))
                RowCell(icon: "figure.wave", title: "Old Street Station, Exit 2", subtitle: "Your driver will meet you here", chevron: false)
                Spacer()
                PrimaryButton("Confirm pickup") {
                    confirm = false
                    nav.path.append(.searching(sel))
                }
            }
            .padding(20)
            .presentationDetents([.fraction(0.4)])
        }
    }
}

struct BongoSearching: View {
    @Environment(\.popToRoot) var popToRoot
    var ride: String
    var body: some View {
        VStack(spacing: 20) {
            MiniMap(pins: 3).frame(height: 260)
            ProgressView().scaleEffect(1.6).padding(.top, 10)
            Text("Looking for a \(ride) driver…").font(.title2.weight(.bold))
            Text("This usually takes under a minute").foregroundStyle(.secondary)
            Spacer()
            SecondaryButton("Cancel") { popToRoot() }.padding(.horizontal, 16).padding(.bottom, 12)
        }
        .navigationBarBackButtonHidden(true)
        .navigationTitle("Requesting \(ride)")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct BongoHistory: View {
    var body: some View {
        List {
            RowCell(icon: "scooter", title: "Scooter ride · 14 min", subtitle: "Thu 26 Nov · Old Street → Angel", trailing: "£4.08", chevron: false)
            RowCell(icon: "car.fill", title: "Bonk to Camden Market", subtitle: "Sun 22 Nov · 13:15", trailing: "£12.40", chevron: false)
            RowCell(icon: "music.note", title: "Bonk Drum to The O2", subtitle: "Sat 7 Nov · Ears still ringing", trailing: "£31.00", chevron: false)
        }
        .navigationTitle("Activity")
    }
}

struct BongoAccount: View {
    var body: some View {
        List {
            RowCell(icon: "person.crop.circle.fill", title: "Tom E. Rowe", subtitle: "4.9 ★ rider", chevron: false)
            RowCell(icon: "creditcard.fill", title: "Payment", subtitle: "Visa •••• 4242", chevron: false)
            RowCell(icon: "gift.fill", title: "Promotions", subtitle: "Free unlocks this weekend", chevron: false)
            NavigationLink(value: BongoRoute.settings) { RowCell(icon: "gearshape.fill", title: "Settings", chevron: false) }
        }
        .navigationTitle("Account")
    }
}
