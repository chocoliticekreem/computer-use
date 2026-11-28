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

struct BongoRide: Hashable { var name: String; var blurb: String; var price: Double; var eta: Int; var icon: String; var photo: String? = nil }
let bongoRides = [
    BongoRide(name: "Bonk", blurb: "Everyday rides", price: 9.80, eta: 3, icon: "car.fill", photo: "car-compact"),
    BongoRide(name: "Bonk Green", blurb: "Electric cars. Smug included.", price: 11.20, eta: 5, icon: "leaf.fill", photo: "car-electric"),
    BongoRide(name: "Bonk Comfort", blurb: "Top-rated drivers, newer cars", price: 13.60, eta: 6, icon: "car.side.fill", photo: "car-sedan"),
    BongoRide(name: "Bonk Drum", blurb: "Comes with a live drummer. Loud.", price: 24.00, eta: 15, icon: "music.note"),
]

enum BongoRoute: Hashable { case scooter(String), riding(String), rides(String), searching(String), settings,
                             ebike, trip(Int), payment, promos, profile }

final class BongoNav: ObservableObject { @Published var path: [BongoRoute] = []; @Published var acct: [BongoRoute] = [] }

struct BongoRoot: View {
    @StateObject var nav = BongoNav()
    @State private var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $nav.path) { BongoHome().navigationDestination(for: BongoRoute.self, destination: dest) }
                .environment(\.popToRoot, { nav.path = [] })
                .tabItem { Label("Home", systemImage: "scooter") }.tag(0)
            NavigationStack { BongoHistory().navigationDestination(for: BongoRoute.self, destination: dest) }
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
        case .ebike: BonkEBikeView()
        case .trip(let i): BonkTripDetail(t: bonkTrips[i])
        case .payment: BonkPaymentView()
        case .promos: BonkPromosView()
        case .profile: BonkProfileView()
        }
    }
}

struct BonkPhoto: View {
    var name: String
    var w: CGFloat?
    var h: CGFloat
    var radius: CGFloat = 12
    var body: some View {
        Image(name).resizable().scaledToFill()
            .frame(width: w, height: h).frame(maxWidth: w == nil ? .infinity : nil)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: radius))
    }
}

struct UnlockPriceCard: View {
    var title: String
    var price: String
    var sub: String
    var highlight = false
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(highlight ? .white.opacity(0.85) : .secondary)
            Text(price).font(.title3.weight(.heavy))
            Text(sub).font(.caption2).foregroundStyle(highlight ? .white.opacity(0.85) : .secondary).lineLimit(1)
        }
        .foregroundStyle(highlight ? .white : .primary)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(highlight ? bongoBrand.primary : Color.white, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.black.opacity(highlight ? 0 : 0.08)))
    }
}

struct MiniMap: View {
    var pins: Int = 4
    var onPin: ((Int) -> Void)? = nil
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
                ctx.fill(Path(roundedRect: CGRect(x: size.width * 0.08, y: size.height * 0.62, width: 110, height: 60), cornerRadius: 14),
                         with: .color(Color(hex: 0xBFE3C9)))
                let zone = Path(roundedRect: CGRect(x: size.width * 0.12, y: size.height * 0.12, width: size.width * 0.76, height: size.height * 0.76), cornerRadius: 40)
                ctx.fill(zone, with: .color(bongoBrand.primary.opacity(0.08)))
                ctx.stroke(zone, with: .color(bongoBrand.primary.opacity(0.6)), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
            }
            ForEach(0..<pins, id: \.self) { i in
                Button { onPin?(i) } label: {
                    Image(systemName: "scooter").font(.headline).foregroundStyle(.white)
                        .frame(width: 34, height: 34).background(bongoBrand.primary, in: Circle())
                        .overlay(Circle().stroke(.white, lineWidth: 2.5)).shadow(color: .black.opacity(0.25), radius: 3, y: 2)
                }
                .buttonStyle(.plain)
                .disabled(onPin == nil)
                .accessibilityLabel(onPin == nil ? "Scooter" : "Scooter \(scooters[i % scooters.count].id) on map")
                .offset(x: [-90, 40, 110, -20][i % 4], y: [-30, -60, 30, 50][i % 4])
            }
            Image(systemName: "location.circle.fill").font(.system(size: 30)).foregroundStyle(.blue)
        }
    }
}

struct BongoHome: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var nav: BongoNav
    @EnvironmentObject var state: DemoState
    @State private var mode = "Scooters"
    @State private var priceInfo: String?
    @State private var dest = ""
    let places = ["King's Cross St Pancras", "Shoreditch High Street", "Camden Market", "Heathrow Terminal 5"]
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
            MiniMap(onPin: { i in nav.path.append(.scooter(scooters[i % scooters.count].id)) }).frame(height: 200)
            if mode == "Scooters" {
                List {
                    Section {
                        HStack(spacing: 8) {
                            Button { priceInfo = "Unlock" } label: {
                                UnlockPriceCard(title: "Unlock", price: gbp(unlockFee), sub: "Free this weekend", highlight: true)
                            }
                            Button { priceInfo = "Per minute" } label: {
                                UnlockPriceCard(title: "Per minute", price: gbp(perMinute), sub: "Scooters & e-bikes")
                            }
                            Button { priceInfo = "Day pass" } label: {
                                UnlockPriceCard(title: "Day pass", price: gbp(6.99), sub: state.flag("bonk.daypass") ? "Active today" : "Unlimited 30 min")
                            }
                        }
                        .buttonStyle(.plain)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 6, trailing: 12))
                        ZStack(alignment: .bottomLeading) {
                            NavigationLink(value: BongoRoute.ebike) { EmptyView() }.opacity(0)
                            BonkPhoto(name: "e-bike", w: nil, h: 110, radius: 16)
                                .overlay(LinearGradient(colors: [.black.opacity(0.65), .clear], startPoint: .leading, endPoint: .trailing)
                                    .clipShape(RoundedRectangle(cornerRadius: 16)))
                            VStack(alignment: .leading, spacing: 3) {
                                Badge(text: "NEW", color: bongoBrand.primary, filled: true)
                                Text("Bonk e-bikes are here").font(.headline)
                                Text("Same app. More pedal. Less judgement.").font(.caption)
                            }
                            .foregroundStyle(.white).padding(12)
                        }
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 8, trailing: 12))
                    }
                    Section {
                        ForEach(scooters) { s in
                            NavigationLink(value: BongoRoute.scooter(s.id)) {
                                HStack(spacing: 14) {
                                    BonkPhoto(name: "e-scooter", w: 64, h: 56)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("Scooter \(s.id)").font(.headline)
                                        Text("\(s.metres) m away · \(s.street)").font(.subheadline).foregroundStyle(.secondary)
                                        Text("Unlock \(gbp(unlockFee)) + \(gbp(perMinute))/min").font(.subheadline.weight(.semibold))
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 4) {
                                        Label("\(s.battery)%", systemImage: s.battery > 50 ? "battery.75" : "battery.25")
                                            .font(.subheadline.weight(.semibold)).foregroundStyle(s.battery > 20 ? .green : .red)
                                        Text(s.range).font(.caption).foregroundStyle(.secondary)
                                    }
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
                        SearchField(placeholder: "Search destination", text: $dest)
                            .listRowSeparator(.hidden)
                        let typed = dest.trimmingCharacters(in: .whitespaces)
                        if !typed.isEmpty && !places.contains(where: { $0.lowercased() == typed.lowercased() }) {
                            NavigationLink(value: BongoRoute.rides(typed)) {
                                RowCell(icon: "magnifyingglass.circle.fill", title: typed, subtitle: "Go to this place", chevron: false)
                            }
                        }
                        ForEach(places.filter { typed.isEmpty || $0.lowercased().contains(typed.lowercased()) }, id: \.self) { p in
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
        .sheet(isPresented: Binding(get: { priceInfo != nil }, set: { if !$0 { priceInfo = nil } })) {
            BonkPriceSheet(kind: priceInfo ?? "Unlock")
        }
    }
}

struct ScooterDetail: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var nav: BongoNav
    var s: Scooter
    @State private var confirm = false
    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                Image("e-scooter").resizable().scaledToFill()
                    .frame(maxWidth: .infinity).frame(height: 160).clipped()
                Badge(text: "\(s.battery)% · \(s.range)", color: s.battery > 20 ? brand.primary : .red, filled: true).padding(12)
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Scooter \(s.id)").font(.title.weight(.bold))
                    Spacer()
                    Badge(text: "\(s.metres) m away", color: brand.primary)
                }
                HStack(spacing: 20) {
                    Label("\(s.battery)%", systemImage: "battery.75")
                    Label(s.range + " range", systemImage: "road.lanes")
                    Label("\(s.metres) m", systemImage: "figure.walk")
                }
                .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    UnlockPriceCard(title: "Unlock", price: gbp(unlockFee), sub: "One-off", highlight: true)
                    UnlockPriceCard(title: "Per minute", price: gbp(perMinute), sub: "Billed at end")
                    UnlockPriceCard(title: "20 min est.", price: gbp(unlockFee + 20 * perMinute), sub: "To Angel")
                }
                Card(padding: 12) {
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
                HStack(spacing: 12) {
                    BonkPhoto(name: "e-scooter", w: 64, h: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Start your ride?").font(.title2.weight(.bold))
                        Text("Scooter \(s.id) · \(s.battery)% battery").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Text("You'll pay \(gbp(unlockFee)) to unlock and \(gbp(perMinute)) per minute, charged to Visa •••• 4242 when you end the ride.")
                    .foregroundStyle(.secondary)
                Spacer()
                PrimaryButton("Confirm unlock") {
                    confirm = false
                    nav.path.append(.riding(s.id))
                }
            }
            .padding(20)
            .presentationDetents([.fraction(0.42)])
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
                                if let ph = r.photo {
                                    BonkPhoto(name: ph, w: 72, h: 50, radius: 10)
                                } else {
                                    Image(systemName: r.icon).font(.title2).foregroundStyle(.white)
                                        .frame(width: 72, height: 50).background(brand.accent, in: RoundedRectangle(cornerRadius: 10))
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(r.name).font(.headline)
                                    Text("\(r.eta) min away · \(r.blurb)").font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(gbp(r.price)).font(.headline)
                                    if r.name == "Bonk Green" { Badge(text: "Eco", color: brand.primary) }
                                }
                            }
                            .padding(12)
                            .background(sel == r.name ? brand.primary.opacity(0.07) : Color.white, in: RoundedRectangle(cornerRadius: 12))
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

struct BonkTrip: Hashable { var icon: String; var title: String; var subtitle: String; var price: Double; var photo: String; var from: String; var to: String }
let bonkTrips = [
    BonkTrip(icon: "scooter", title: "Scooter ride · 14 min", subtitle: "Thu 26 Nov · Old Street → Angel", price: 4.08, photo: "e-scooter", from: "Old Street", to: "Angel"),
    BonkTrip(icon: "car.fill", title: "Bonk to Camden Market", subtitle: "Sun 22 Nov · 13:15", price: 12.40, photo: "car-compact", from: "Old Street Station", to: "Camden Market"),
    BonkTrip(icon: "music.note", title: "Bonk Drum to The O2", subtitle: "Sat 7 Nov · Ears still ringing", price: 31.00, photo: "car-sedan", from: "Shoreditch", to: "The O2"),
]

struct BongoHistory: View {
    var body: some View {
        List {
            ForEach(Array(bonkTrips.enumerated()), id: \.offset) { i, t in
                NavigationLink(value: BongoRoute.trip(i)) {
                    RowCell(icon: t.icon, title: t.title, subtitle: t.subtitle, trailing: String(format: "£%.2f", t.price), chevron: false)
                }
            }
        }
        .navigationTitle("Activity")
    }
}

struct BongoAccount: View {
    var body: some View {
        List {
            NavigationLink(value: BongoRoute.profile) {
            HStack(spacing: 14) {
                Image("avatar-2").resizable().scaledToFill().frame(width: 54, height: 54).clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tom E. Rowe").font(.title3.weight(.bold))
                    Text("4.9 ★ rider · 212 rides").foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 6)
            }
            NavigationLink(value: BongoRoute.payment) { RowCell(icon: "creditcard.fill", title: "Payment", subtitle: "Visa •••• 4242", chevron: false) }
            NavigationLink(value: BongoRoute.promos) { RowCell(icon: "gift.fill", title: "Promotions", subtitle: "Free unlocks this weekend", chevron: false) }
            NavigationLink(value: BongoRoute.settings) { RowCell(icon: "gearshape.fill", title: "Settings", chevron: false) }
        }
        .navigationTitle("Account")
    }
}

// MARK: - Extra screens (pricing, e-bike, trips, account)

struct BonkPriceSheet: View {
    @Environment(\.brand) var brand
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var state: DemoState
    var kind: String
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch kind {
            case "Day pass":
                Text("Bonk Day Pass").font(.title2.weight(.bold))
                Text("Unlimited rides up to 30 min each, until midnight. Unlocks included.").foregroundStyle(.secondary)
                PriceLine(label: "Day pass", value: gbp(6.99), bold: true, info: "Charged to Visa •••• 4242")
                Spacer()
                if state.flag("bonk.daypass") {
                    Label("Day pass active until midnight", systemImage: "checkmark.seal.fill")
                        .font(.headline).foregroundStyle(brand.primary)
                    SecondaryButton("Done") { dismiss() }
                } else {
                    PrimaryButton("Buy day pass · \(gbp(6.99))") { state.setFlag("bonk.daypass") }
                }
            case "Per minute":
                Text("Per-minute pricing").font(.title2.weight(.bold))
                PriceLine(label: "Scooters", value: gbp(perMinute) + "/min")
                PriceLine(label: "E-bikes", value: gbp(perMinute) + "/min")
                PriceLine(label: "Parking outside a zone", value: gbp(15), info: "Please don't park it in the canal")
                Text("Billed when you end the ride. Rounded up to the next minute, as is tradition.").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                PrimaryButton("Got it") { dismiss() }
            default:
                Text("Unlock fee").font(.title2.weight(.bold))
                PriceLine(label: "Unlock", value: gbp(unlockFee), info: "Free this weekend")
                InfoBanner(icon: "gift.fill", title: "Free unlocks this weekend", message: "Applied automatically. No code needed.", color: brand.primary)
                    .padding(.horizontal, -16)
                Spacer()
                PrimaryButton("Got it") { dismiss() }
            }
        }
        .padding(20)
        .presentationDetents([.fraction(0.5)])
    }
}

struct BonkEBikeView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var body: some View {
        let reserved = state.flag("bonk.ebike.reserved")
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                BonkPhoto(name: "e-bike", w: nil, h: 200, radius: 0)
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("E-bike E-2207").font(.title.weight(.bold))
                        Spacer()
                        Badge(text: "NEW", color: brand.primary, filled: true)
                    }
                    Text("Bonk e-bikes are here").font(.headline)
                    Text("Same app. More pedal. Less judgement. Pedal assist up to 15.5 mph.").foregroundStyle(.secondary)
                    HStack(spacing: 20) {
                        Label("88%", systemImage: "battery.75")
                        Label("45 km range", systemImage: "road.lanes")
                        Label("120 m", systemImage: "figure.walk")
                    }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        UnlockPriceCard(title: "Unlock", price: gbp(unlockFee), sub: "One-off", highlight: true)
                        UnlockPriceCard(title: "Per minute", price: gbp(perMinute), sub: "Billed at end")
                    }
                    if reserved {
                        InfoBanner(icon: "clock.fill", title: "Reserved for 15 minutes", message: "E-2207 is held for you at Bunhill Row. Free of charge.", color: brand.primary)
                            .padding(.horizontal, -16)
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 20)
        }
        .navigationTitle("E-bike")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                if reserved {
                    SecondaryButton("Cancel reservation") { state.setFlag("bonk.ebike.reserved", false) }
                } else {
                    PrimaryButton("Reserve e-bike (free, 15 min)") { state.setFlag("bonk.ebike.reserved") }
                }
            }
        }
    }
}

struct BonkTripDetail: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var t: BonkTrip
    @State private var emailed = false
    @State private var reporting = false
    @State private var issue = ""
    var body: some View {
        let key = "bonk.issue.\(t.title)"
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                BonkPhoto(name: t.photo, w: nil, h: 160, radius: 0)
                VStack(alignment: .leading, spacing: 6) {
                    Text(t.title).font(.title2.weight(.bold))
                    Text(t.subtitle).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                Card {
                    PriceLine(label: "From", value: t.from)
                    PriceLine(label: "To", value: t.to)
                    Divider()
                    PriceLine(label: "Total", value: gbp(t.price), bold: true, info: "Visa •••• 4242")
                }
                if emailed {
                    InfoBanner(icon: "envelope.fill", title: "Receipt sent", message: "We emailed the receipt to tom@example.com.", color: brand.primary)
                }
                if let ref = state[key] {
                    InfoBanner(icon: "checkmark.bubble.fill", title: "Issue reported · \(ref)", message: "Our team will get back to you within 24 hours.", color: .orange)
                }
                VStack(spacing: 10) {
                    PrimaryButton("Email receipt") { emailed = true }
                    SecondaryButton("Report an issue") { reporting = true }
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 20)
        }
        .navigationTitle("Trip details")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $reporting) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Report an issue").font(.title2.weight(.bold))
                Text("What went wrong with this trip?").foregroundStyle(.secondary)
                TextBox(placeholder: "e.g. I was charged twice", text: $issue).padding(.horizontal, -16)
                Spacer()
                PrimaryButton("Submit report", disabled: issue.trimmingCharacters(in: .whitespaces).isEmpty) {
                    state[key] = state.ref(key, prefix: "BK-")
                    reporting = false
                }
            }
            .padding(20)
            .presentationDetents([.medium])
        }
    }
}

struct BonkPaymentView: View {
    @EnvironmentObject var state: DemoState
    @State private var added = false
    let cards = [("Visa •••• 4242", "Expires 08/28"), ("Mastercard •••• 5100", "Expires 01/27"), ("Bonk Cash", "£3.20 balance")]
    var body: some View {
        let sel = state["bonk.card"] ?? cards[0].0
        List {
            Section("Payment methods") {
                ForEach(cards, id: \.0) { c in
                    ChoiceRow(title: c.0, subtitle: c.1, selected: sel == c.0) { state["bonk.card"] = c.0 }
                }
            }
            Section {
                Button { added = true } label: { Label("Add payment method", systemImage: "plus.circle.fill") }
                if added { Text("Card scanning isn't available in this demo.").foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("Payment")
    }
}

struct BonkPromosView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    @State private var code = ""
    @State private var msg: String?
    var body: some View {
        List {
            Section("Active") {
                Label { VStack(alignment: .leading, spacing: 2) { Text("Free unlocks this weekend").font(.body.weight(.semibold)); Text("Applied automatically · Ends Sun 23:59").font(.subheadline).foregroundStyle(.secondary) } } icon: { Image(systemName: "gift.fill").foregroundStyle(bongoBrand.primary) }.padding(.vertical, 4)
                if state.flag("bonk.promo.applied") {
                    Label { VStack(alignment: .leading, spacing: 2) { Text("BONK5 · £5 off your next ride").font(.body.weight(.semibold)); Text("Applied to your account").font(.subheadline).foregroundStyle(.secondary) } } icon: { Image(systemName: "tag.fill").foregroundStyle(bongoBrand.primary) }.padding(.vertical, 4)
                }
            }
            Section("Enter a promo code") {
                TextField("Promo code", text: $code)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                Button("Apply") {
                    if code.trimmingCharacters(in: .whitespaces).isEmpty {
                        msg = "Enter a code first."
                    } else {
                        state.setFlag("bonk.promo.applied")
                        msg = "Code applied: £5 off your next ride."
                        code = ""
                    }
                }
                .font(.body.weight(.semibold))
                if let msg { Text(msg).foregroundStyle(brand.primary) }
            }
        }
        .navigationTitle("Promotions")
    }
}

struct BonkProfileView: View {
    var body: some View {
        List {
            Section {
                HStack {
                    Spacer()
                    VStack(spacing: 8) {
                        Image("avatar-2").resizable().scaledToFill().frame(width: 96, height: 96).clipShape(Circle())
                        Text("Tom E. Rowe").font(.title2.weight(.bold))
                        Text("4.9 ★ rider · 212 rides").foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 8)
            }
            Section("Details") {
                PriceLine(label: "Phone", value: "+44 7700 900123")
                PriceLine(label: "Email", value: "tom@example.com")
                PriceLine(label: "Member since", value: "March 2021")
            }
            Section("Badges") {
                Label { VStack(alignment: .leading, spacing: 2) { Text("Green rider").font(.body.weight(.semibold)); Text("120 kg CO₂ saved-ish").font(.subheadline).foregroundStyle(.secondary) } } icon: { Image(systemName: "leaf.fill").foregroundStyle(bongoBrand.primary) }.padding(.vertical, 4)
                Label { VStack(alignment: .leading, spacing: 2) { Text("Drum survivor").font(.body.weight(.semibold)); Text("Took a Bonk Drum and lived").font(.subheadline).foregroundStyle(.secondary) } } icon: { Image(systemName: "music.note").foregroundStyle(bongoBrand.primary) }.padding(.vertical, 4)
            }
        }
        .navigationTitle("Profile")
    }
}
