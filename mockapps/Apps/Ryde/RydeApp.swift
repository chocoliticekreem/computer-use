// Ryde: a parody ride-hailing app. "Ryde or die." No cars will arrive.
// The Pull target ("Get picked up.") compiles this same file with the PULL flag: pink branding, its own tiers,
// driver and fares, same flow and labels.
import SwiftUI

/// Per-app strings and colours (Ryde Me vs Pull).
enum RydeCfg {
    #if PULL
    static let appName = "Pull"
    static let tagline = "Get picked up."
    static let pink = Color(hex: 0xE5197F)
    static let tint: Color = pink
    static let promoGradient = [Color(hex: 0x9E0F5A), Color(hex: 0xFF4FA8)]
    static let defaultTier = "Pull"
    static let driver = "Sharon"
    static let driverLine = "Sharon · 4.93 ★"
    static let car = "Kia Niro-ish · Pink"
    static let plate = "PU11 ME"
    static let plateColor = Color(hex: 0xFFD400)
    static let trips = "5,102 trips · 4 yrs on Pull"
    static let ways = "Ways to pull"
    static let cash = "Pull Cash £0.00"
    static let busyHint = "Some rides have surge pricing. Wait & Save or the tandem are cheaper."
    static let suggestions = [("Ride", "car-compact"), ("Lux", "car-executive"), ("XL", "car-minivan"), ("Tandem", "bicycle")]
    static let nearby = "6 pinks nearby"
    #else
    static let appName = "Ryde Me"
    static let tagline = "Ryde or die."
    static let tint: Color = .black
    static let promoGradient = [Color(hex: 0x1C6B48), Color(hex: 0x2BD37A)]
    static let defaultTier = "RydeX"
    static let driver = "Gary"
    static let driverLine = "Gary · 4.91 ★"
    static let car = "Toyota Prius-ish · Silver"
    static let plate = "LR19 RYD"
    static let plateColor = Color(hex: 0xFFD400)
    static let trips = "8,214 trips · 6 yrs on Ryde"
    static let ways = "Ways to ryde"
    static let cash = "Ryde Cash £0.00"
    static let busyHint = "Some rides have surge pricing. Wait & Save or the donkey are cheaper."
    static let suggestions = [("Ride", "car-compact"), ("Reserve", "car-executive"), ("XL", "car-minivan"), ("Donkey", "donkey")]
    static let nearby = "4 cars nearby"
    #endif
}

#if PULL
let rydeBrand = Brand(name: "Pull", primary: RydeCfg.pink, accent: Color(hex: 0xFF4FA8),
                      background: Color(hex: 0xFBF1F6))
#else
let rydeBrand = Brand(name: "Ryde Me", primary: Color(hex: 0x111111), accent: Color(hex: 0x2BD37A),
                      background: Color(hex: 0xF3F3F3))
#endif

/// Per-launch market conditions: picked once when the app starts, so prices are stable within a session but
/// differ between launches (and between Ryde Me and Pull, which roll their own).
enum Market {
    private static var rng = SystemRandomNumberGenerator()
    /// Surge multiplier applied to tiers flagged `surge` (1.0 = no surge today).
    static let surge: Double = [1.0, 1.0, 1.1, 1.25, 1.5].randomElement(using: &rng)!
    /// Promo percentage off tiers flagged `promo` (0 = no promo today).
    static let promoPct: Int = [0, 0, 10, 15, 20].randomElement(using: &rng)!
    /// Base fare jitter in pounds, added to every trip before multipliers.
    static let baseJitter: Double = [-0.60, -0.30, 0, 0, 0.30, 0.50, 0.90].randomElement(using: &rng)!

    static var surgeLabel: String {
        let twoDp = Int((surge * 100).rounded()) % 10 != 0
        return "Surge " + String(format: twoDp ? "%.2f×" : "%.1f×", surge)
    }
    static var promoLabel: String { "\(promoPct)% off" }
}

@main struct RydeApp: App {
    @StateObject var state = DemoState()
    var body: some Scene {
        WindowGroup {
            RydeRoot()
                .environmentObject(state)
                .environment(\.brand, rydeBrand)
                .tint(RydeCfg.tint)
        }
    }
}

struct Place: Identifiable, Hashable {
    var id: String { name }
    var name: String
    var address: String
    var miles: Double
    var minutes: Int
    var icon: String = "mappin.circle.fill"
}

let places: [Place] = [
    Place(name: "King's Cross St Pancras", address: "Euston Rd, London N1C", miles: 1.9, minutes: 14, icon: "tram.fill"),
    Place(name: "Heathrow Terminal 5", address: "Wallis Rd, Hounslow TW6", miles: 19.4, minutes: 58, icon: "airplane"),
    Place(name: "Shoreditch High Street", address: "Bethnal Green Rd, London E1", miles: 0.9, minutes: 8, icon: "building.2.fill"),
    Place(name: "Camden Market", address: "Camden Lock Pl, London NW1", miles: 3.2, minutes: 21, icon: "bag.fill"),
    Place(name: "The O2", address: "Peninsula Square, London SE10", miles: 6.8, minutes: 31, icon: "music.mic"),
    Place(name: "Buckingham Palace", address: "Front door please, London SW1A", miles: 3.9, minutes: 24, icon: "crown.fill"),
]

struct RideOption: Identifiable, Hashable {
    var id: String { name }
    var name: String
    var blurb: String
    var seats: Int
    var mult: Double
    var etaMin: Int
    var icon: String
    var surge = false
    var promo = false
    var photo = "car-compact"
}

#if PULL
let rideOptions: [RideOption] = [
    RideOption(name: "Pull", blurb: "Everyday rides, pink moustache optional", seats: 4, mult: 1.0, etaMin: 4, icon: "car.fill", promo: true, photo: "car-compact"),
    RideOption(name: "Pull Wait & Save", blurb: "Hang about a bit. Save a bit.", seats: 4, mult: 0.78, etaMin: 14, icon: "hourglass", photo: "car-sedan"),
    RideOption(name: "Pull XL", blurb: "Room for the whole hen do", seats: 6, mult: 1.55, etaMin: 7, icon: "bus.fill", surge: true, photo: "car-minivan"),
    RideOption(name: "Pull Lux", blurb: "Leather seats. Driver calls you 'love'.", seats: 4, mult: 2.20, etaMin: 9, icon: "car.rear.fill", surge: true, photo: "car-executive"),
    RideOption(name: "Pull Tandem", blurb: "You pedal at the back. Bring calves.", seats: 1, mult: 0.30, etaMin: 25, icon: "bicycle", photo: "bicycle"),
]
#else
let rideOptions: [RideOption] = [
    RideOption(name: "RydeX", blurb: "Affordable everyday rides", seats: 4, mult: 1.0, etaMin: 3, icon: "car.fill", promo: true, photo: "car-compact"),
    RideOption(name: "Wait & Save", blurb: "Wait a bit. Save a bit. Ponder life.", seats: 4, mult: 0.82, etaMin: 12, icon: "hourglass", photo: "car-sedan"),
    RideOption(name: "Ryde Comfort", blurb: "Newer cars, extra legroom, quiet mode", seats: 4, mult: 1.28, etaMin: 4, icon: "car.side.fill", surge: true, photo: "car-electric"),
    RideOption(name: "RydeXL", blurb: "Bigger cars for groups and IKEA hauls", seats: 6, mult: 1.62, etaMin: 6, icon: "bus.fill", surge: true, photo: "car-minivan"),
    RideOption(name: "Ryde Exec", blurb: "Black cars. Driver judges you silently.", seats: 4, mult: 2.35, etaMin: 7, icon: "car.rear.fill", photo: "car-executive"),
    RideOption(name: "Ryde Donkey", blurb: "Slow but scenic. Carrot tip not included.", seats: 1, mult: 0.25, etaMin: 45, icon: "hare.fill", photo: "donkey"),
]
#endif

func isSurging(_ o: RideOption) -> Bool { o.surge && Market.surge > 1.0 }
func hasPromo(_ o: RideOption) -> Bool { o.promo && Market.promoPct > 0 }

/// Pre-promo fare (includes surge). Pull: lower booking fee, cheaper per mile, dearer per minute.
func fare(_ o: RideOption, _ p: Place) -> Double {
    #if PULL
    let base = 2.40 + p.miles * 1.38 + Double(p.minutes) * 0.27
    #else
    let base = 3.0 + p.miles * 1.55 + Double(p.minutes) * 0.22
    #endif
    let surge = o.surge ? Market.surge : 1.0
    return (max(2.5, (base + Market.baseJitter) * o.mult * surge) * 100).rounded() / 100
}

/// What the rider pays (after promo).
func finalFare(_ o: RideOption, _ p: Place) -> Double {
    let f = fare(o, p)
    return hasPromo(o) ? ((f * (1 - Double(Market.promoPct) / 100)) * 100).rounded() / 100 : f
}

func clock(plus minutes: Int) -> String {
    let f = DateFormatter()
    f.dateFormat = "HH:mm"
    return f.string(from: Date().addingTimeInterval(Double(minutes) * 60))
}

enum RydeRoute: Hashable { case whereTo, options(String), searching(String, String), settings, chat }

final class RydeNav: ObservableObject { @Published var path: [RydeRoute] = [] }

struct RydeRoot: View {
    @State private var tab = 0
    @StateObject private var nav = RydeNav()
    @State private var accountPath: [RydeRoute] = []
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $nav.path) {
                RydeHome().navigationDestination(for: RydeRoute.self, destination: dest)
            }
            .environmentObject(nav)
            .environment(\.popToRoot, { nav.path = [] })
            .tabItem { Label("Home", systemImage: "house.fill") }.tag(0)
            NavigationStack { RydeActivity() }
                .tabItem { Label("Activity", systemImage: "list.bullet.rectangle") }.tag(1)
            NavigationStack(path: $accountPath) {
                RydeAccount().navigationDestination(for: RydeRoute.self, destination: dest)
            }
            .tabItem { Label("Account", systemImage: "person.fill") }.tag(2)
        }
    }

    @ViewBuilder func dest(_ r: RydeRoute) -> some View {
        switch r {
        case .whereTo: WhereToView()
        case .options(let p): RideOptionsView(place: places.first { $0.name == p }!)
        case .searching(let p, let o): SearchingView(place: places.first { $0.name == p }!, option: rideOptions.first { $0.name == o }!)
        case .settings: DemoSettingsView()
        case .chat:
            ChatView(key: "chat.driver", title: "\(RydeCfg.driver) · \(RydeCfg.car)", seed: [
                ChatMessage(text: "Hi, I'm on my way. Are you the one waving?", mine: false, time: "Now"),
            ], placeholder: "Send a message...")
        }
    }
}

// MARK: - Home

struct RydeHome: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    Text(RydeCfg.appName).font(.system(size: 36, weight: .heavy))
                    Text(RydeCfg.tagline).font(.subheadline.italic()).foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 20).padding(.top, 8)

                FakeMap(label: RydeCfg.nearby, pickup: "You · Old Street")
                    .frame(height: 170)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .padding(.horizontal, 16)

                NavigationLink(value: RydeRoute.whereTo) {
                    HStack(spacing: 12) {
                        Image(systemName: "magnifyingglass").font(.title3.weight(.bold))
                        Text("Where to?").font(.title3.weight(.bold))
                        Spacer()
                        HStack(spacing: 6) {
                            Image(systemName: "clock.fill")
                            Text("Now")
                            Image(systemName: "chevron.down").font(.caption)
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Color.white, in: Capsule())
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 16)
                    .frame(height: 62)
                    .background(Color(hex: 0xEEEEEE), in: Capsule())
                    .padding(.horizontal, 16)
                }
                .buttonStyle(.plain)

                VStack(spacing: 0) {
                    ForEach([places[0], places[2]]) { p in
                        NavigationLink(value: RydeRoute.options(p.name)) {
                            RowCell(icon: "clock.arrow.circlepath", iconColor: .black, title: p.name, subtitle: p.address)
                        }.buttonStyle(.plain)
                        Divider().padding(.leading, 74)
                    }
                }

                Text("Suggestions").font(.title3.weight(.bold)).padding(.horizontal, 20)
                HStack(spacing: 10) {
                    ForEach(RydeCfg.suggestions, id: \.0) { s in
                        VStack(spacing: 6) {
                            Image(s.1).resizable().scaledToFill()
                                .frame(maxWidth: .infinity).frame(height: 58).clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            Text(s.0).font(.caption.weight(.semibold))
                        }
                    }
                }
                .padding(.horizontal, 16)

                Text(RydeCfg.ways).font(.title3.weight(.bold)).padding(.horizontal, 20)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(rideOptions.prefix(5)) { o in
                            VStack(alignment: .leading, spacing: 6) {
                                ZStack(alignment: .topLeading) {
                                    RydePhoto(name: o.photo, w: 200, h: 112, radius: 14)
                                    if hasPromo(o) { Badge(text: Market.promoLabel, color: Color(hex: 0x1C8A55), filled: true).padding(8) }
                                    else if isSurging(o) { Badge(text: "Busy", color: .orange, filled: true).padding(8) }
                                }
                                Text(o.name).font(.headline)
                                Text(o.blurb).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            .frame(width: 200)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                ZStack(alignment: .leading) {
                    LinearGradient(colors: RydeCfg.promoGradient, startPoint: .leading, endPoint: .trailing)
                    VStack(alignment: .leading, spacing: 6) {
                        if Market.promoPct > 0 {
                            Text("\(Market.promoPct)% off your next 3 \(RydeCfg.defaultTier) trips").font(.title3.weight(.bold))
                            Text("Promo applied automatically. Expires when we feel like it.").font(.subheadline)
                        } else {
                            Text("Invite a mate, get £5 off").font(.title3.weight(.bold))
                            Text("No promos today. Prices are what they are.").font(.subheadline)
                        }
                    }
                    .foregroundStyle(.white).padding(18)
                }
                .frame(height: 110)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 20)
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct WhereToView: View {
    @State private var query = ""
    var filtered: [Place] {
        let q = query.lowercased().trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? places : places.filter { $0.name.lowercased().contains(q) || $0.address.lowercased().contains(q) }
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(spacing: 4) {
                    Circle().fill(.black).frame(width: 9, height: 9)
                    Rectangle().fill(.black).frame(width: 2, height: 30)
                    Rectangle().fill(.black).frame(width: 9, height: 9)
                }
                VStack(spacing: 10) {
                    HStack {
                        Text("Old Street Station (Current location)").foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 12).frame(height: 44)
                    .background(Color(hex: 0xEEEEEE), in: RoundedRectangle(cornerRadius: 8))
                    TextField("Where to?", text: $query)
                        .autocorrectionDisabled()
                        .padding(.horizontal, 12).frame(height: 44)
                        .background(Color(hex: 0xEEEEEE), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(16)
            Divider()
            List(filtered) { p in
                NavigationLink(value: RydeRoute.options(p.name)) {
                    RowCell(icon: p.icon, iconColor: .black, title: p.name, subtitle: "\(p.address) · \(String(format: "%.1f", p.miles)) mi", chevron: false)
                }
                .listRowInsets(EdgeInsets())
            }
            .listStyle(.plain)
        }
        .navigationTitle("Plan your ride")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Map + options

struct RydePhoto: View {
    var name: String
    var w: CGFloat
    var h: CGFloat
    var radius: CGFloat = 10
    var body: some View {
        Image(name).resizable().scaledToFill()
            .frame(width: w, height: h).clipped()
            .clipShape(RoundedRectangle(cornerRadius: radius))
    }
}

/// Night-city "map": dimmed aerial photo with a route Path and pickup/drop-off pins.
struct FakeMap: View {
    var label: String
    var pickup = "Old Street"
    var dropoff: String? = nil
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let a = CGPoint(x: w * 0.2, y: h * 0.74)
            let b = CGPoint(x: w * 0.8, y: h * 0.28)
            let route = Path { p in
                p.move(to: a)
                p.addLine(to: CGPoint(x: w * 0.2, y: h * 0.55))
                p.addQuadCurve(to: CGPoint(x: w * 0.48, y: h * 0.48), control: CGPoint(x: w * 0.22, y: h * 0.46))
                p.addLine(to: CGPoint(x: w * 0.62, y: h * 0.5))
                p.addQuadCurve(to: CGPoint(x: w * 0.8, y: h * 0.38), control: CGPoint(x: w * 0.8, y: h * 0.52))
                p.addLine(to: b)
            }
            ZStack {
                Image("map-night-city").resizable().scaledToFill()
                    .frame(width: w, height: h).clipped()
                    .saturation(0.35)
                    .overlay(Color.black.opacity(0.45))
                route.stroke(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 11, lineCap: .round, lineJoin: .round))
                route.stroke(rydeBrand.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                // pickup pin
                ZStack {
                    Circle().fill(rydeBrand.accent.opacity(0.3)).frame(width: 34, height: 34)
                    Circle().fill(.white).frame(width: 16, height: 16)
                    Circle().fill(.black).frame(width: 8, height: 8)
                }
                .position(a)
                pinLabel(pickup, icon: "figure.wave").position(x: min(max(a.x + 40, 70), w - 70), y: a.y + 28)
                // drop-off pin
                ZStack {
                    Rectangle().fill(.white).frame(width: 18, height: 18)
                    Rectangle().fill(.black).frame(width: 8, height: 8)
                }
                .shadow(radius: 3)
                .position(b)
                if let dropoff {
                    pinLabel(dropoff, icon: "flag.checkered").position(x: min(max(b.x - 30, 80), w - 80), y: max(b.y - 28, 16))
                }
                VStack {
                    HStack {
                        Spacer()
                        Text(label).font(.caption.weight(.bold)).padding(.horizontal, 10).padding(.vertical, 6)
                            .background(.black.opacity(0.85), in: Capsule()).foregroundStyle(.white)
                    }
                    Spacer()
                }
                .padding(12)
            }
        }
        .clipped()
    }

    func pinLabel(_ t: String, icon: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.caption2.weight(.bold))
            Text(t).font(.caption.weight(.semibold)).lineLimit(1)
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(.white, in: RoundedRectangle(cornerRadius: 6))
        .foregroundStyle(.black)
        .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
        .frame(maxWidth: 160)
    }
}

struct RideOptionsView: View {
    var place: Place
    @EnvironmentObject var nav: RydeNav
    @State private var selected = RydeCfg.defaultTier
    @State private var confirming = false

    var body: some View {
        let option = rideOptions.first { $0.name == selected }!
        VStack(spacing: 0) {
            FakeMap(label: "\(place.minutes) min · \(String(format: "%.1f", place.miles)) mi", dropoff: place.name)
                .frame(height: 230)
            ScrollView {
                VStack(spacing: 0) {
                    Capsule().fill(Color.gray.opacity(0.35)).frame(width: 40, height: 5).padding(.top, 8)
                    Text("Choose a ride").font(.title3.weight(.bold)).padding(.vertical, 8)
                    if Market.surge > 1.0 {
                        InfoBanner(icon: "bolt.fill", title: "Busy area · Fares are higher than usual",
                                   message: RydeCfg.busyHint, color: .orange)
                            .padding(.bottom, 8)
                    }
                    ForEach(rideOptions) { o in
                        Button { selected = o.name } label: { optionRow(o) }.buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 8)
            }
            .background(.white)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 18, topTrailingRadius: 18))
            .padding(.top, -16)
            BottomBar {
                HStack {
                    Image(systemName: "creditcard.fill")
                    Text(Market.promoPct > 0 ? "Visa •••• 4242 · Promo \(Market.promoPct)% off \(RydeCfg.defaultTier)" : "Visa •••• 4242").font(.subheadline.weight(.semibold))
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption)
                }
                PrimaryButton("Request \(option.name)") { confirming = true }
            }
        }
        .navigationTitle(place.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $confirming) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Confirm your pickup spot").font(.title2.weight(.bold))
                HStack(spacing: 12) {
                    RydePhoto(name: option.photo, w: 90, h: 60)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(option.name).font(.headline)
                        Text("\(option.etaMin) min away · \(option.seats) seats").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                RowCell(icon: "figure.wave", iconColor: .black, title: "Old Street Station, Exit 2",
                        subtitle: "Stand by the coffee cart. Look approachable.", chevron: false)
                Divider()
                PriceLine(label: "\(option.name) to \(place.name)", value: gbp(finalFare(option, place)), bold: true,
                          info: isSurging(option) ? "Includes \(Market.surgeLabel.lowercased()) (busy area)" : (hasPromo(option) ? "\(Market.promoPct)% promo applied" : nil))
                Spacer()
                PrimaryButton("Confirm pickup") {
                    confirming = false
                    nav.path.append(.searching(place.name, option.name))
                }
            }
            .padding(20)
            .presentationDetents([.fraction(0.58)])
        }
    }

    func optionRow(_ o: RideOption) -> some View {
        let price = fare(o, place)
        let isSel = o.name == selected
        return HStack(spacing: 12) {
            RydePhoto(name: o.photo, w: 76, h: 54)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(o.name).font(.headline).lineLimit(1)
                    Image(systemName: "person.fill").font(.caption)
                    Text("\(o.seats)").font(.subheadline)
                }
                if isSurging(o) || hasPromo(o) || o.name == RydeCfg.defaultTier {
                    HStack(spacing: 6) {
                        if isSurging(o) { Badge(text: Market.surgeLabel, color: .orange) }
                        if hasPromo(o) { Badge(text: Market.promoLabel, color: Color(hex: 0x1C8A55)) }
                        if o.name == RydeCfg.defaultTier { Badge(text: "Fastest", color: .blue) }
                    }
                }
                Text("\(clock(plus: o.etaMin + place.minutes)) drop-off · \(o.etaMin) min away").font(.subheadline)
                Text(o.blurb).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if hasPromo(o) {
                    Text(gbp(finalFare(o, place))).font(.headline)
                    Text(gbp(price)).font(.caption).strikethrough().foregroundStyle(.secondary)
                } else {
                    Text(gbp(price)).font(.headline)
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12).stroke(isSel ? RydeCfg.tint : Color.clear, lineWidth: 2.5))
        .background(isSel ? Color(hex: 0xF6F6F6) : .white, in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 10).padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

// MARK: - Searching / matched

struct SearchingView: View {
    @Environment(\.popToRoot) var popToRoot
    @Environment(\.dismiss) var dismiss
    var place: Place
    var option: RideOption
    @State private var pulse = false
    @State private var matched = false
    @State private var askCancel = false

    var body: some View {
        VStack(spacing: 0) {
            FakeMap(label: matched ? "Driver 3 min away" : "Searching…", dropoff: place.name).frame(height: 260)
            VStack(alignment: .leading, spacing: 16) {
                if !matched {
                    HStack(spacing: 14) {
                        ZStack {
                            Circle().stroke(Color.black.opacity(0.2), lineWidth: 6).frame(width: 52, height: 52)
                                .scaleEffect(pulse ? 1.25 : 0.85).opacity(pulse ? 0.2 : 1)
                            RydePhoto(name: option.photo, w: 44, h: 44, radius: 22)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Finding your driver…").font(.title2.weight(.bold))
                            Text("Connecting you with nearby \(option.name) drivers").foregroundStyle(.secondary)
                        }
                    }
                    ProgressView().progressViewStyle(.linear).tint(RydeCfg.tint)
                } else {
                    Text("\(RydeCfg.driver) is on the way").font(.title2.weight(.bold))
                    HStack(spacing: 14) {
                        Image("avatar-1").resizable().scaledToFill().frame(width: 54, height: 54).clipShape(Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            Text(RydeCfg.driverLine).font(.headline)
                            Text(RydeCfg.car).foregroundStyle(.secondary)
                            Text(RydeCfg.trips).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(spacing: 6) {
                            RydePhoto(name: option.photo, w: 74, h: 44, radius: 8)
                            Text(RydeCfg.plate).font(.subheadline.monospaced().weight(.bold)).padding(.horizontal, 6).padding(.vertical, 4)
                            .background(RydeCfg.plateColor, in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                    NavigationLink(value: RydeRoute.chat) {
                        HStack {
                            Image(systemName: "message.fill")
                            Text("Send a message to \(RydeCfg.driver)")
                            Spacer()
                        }
                        .padding(.horizontal, 16).frame(height: 52)
                        .background(Color(hex: 0xEEEEEE), in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                }
                PriceLine(label: "\(option.name) to \(place.name)", value: gbp(finalFare(option, place)))
                Spacer()
                SecondaryButton(matched ? "Cancel ride" : "Cancel") { askCancel = true }
            }
            .padding(20)
        }
        .navigationBarBackButtonHidden(true)
        .navigationTitle(matched ? "Driver found" : "Requesting \(option.name)")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true)) { pulse = true }
            RydeLive.start(place: place, option: option, price: gbp(finalFare(option, place)))
            DispatchQueue.main.asyncAfter(deadline: .now() + 7) {
                withAnimation { matched = true }
                RydeLive.matched()
            }
        }
        .confirmationDialog(matched ? "Cancel this ride? A £4.00 cancellation fee may apply." : "Cancel your ride request?",
                            isPresented: $askCancel, titleVisibility: .visible) {
            Button("Yes, cancel", role: .destructive) { RydeLive.end(); popToRoot() }
            Button("Keep searching", role: .cancel) {}
        }
    }
}

// MARK: - Activity + account

struct RydeActivity: View {
    var body: some View {
        List {
            Section("Past") {
                #if PULL
                RowCell(icon: "car.fill", iconColor: .black, title: "King's Cross St Pancras", subtitle: "Thu 26 Nov · 19:05 · Pull", trailing: "£10.95", chevron: false)
                RowCell(icon: "car.rear.fill", iconColor: .black, title: "Shoreditch High Street", subtitle: "Sat 21 Nov · 00:41 · Pull Lux", trailing: "£19.30", chevron: false)
                RowCell(icon: "bicycle", iconColor: .black, title: "Camden Market", subtitle: "Sun 15 Nov · 12:20 · Pull Tandem", trailing: "£4.10", chevron: false)
                RowCell(icon: "airplane", iconColor: .black, title: "Heathrow Terminal 5", subtitle: "Tue 10 Nov · 04:58 · Pull", trailing: "£46.75", chevron: false)
                #else
                RowCell(icon: "car.fill", iconColor: .black, title: "King's Cross St Pancras", subtitle: "Wed 25 Nov · 18:22 · RydeX", trailing: "£11.40", chevron: false)
                RowCell(icon: "car.fill", iconColor: .black, title: "Shoreditch High Street", subtitle: "Sat 21 Nov · 23:58 · Ryde Comfort", trailing: "£17.85", chevron: false)
                RowCell(icon: "hare.fill", iconColor: .black, title: "Camden Market", subtitle: "Sun 15 Nov · 11:04 · Ryde Donkey", trailing: "£3.50", chevron: false)
                RowCell(icon: "airplane", iconColor: .black, title: "Heathrow Terminal 5", subtitle: "Mon 9 Nov · 05:31 · RydeX", trailing: "£48.20", chevron: false)
                #endif
            }
        }
        .navigationTitle("Activity")
    }
}

struct RydeAccount: View {
    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "person.crop.circle.fill").font(.system(size: 54))
                    VStack(alignment: .leading) {
                        Text("Tom E. Rowe").font(.title3.weight(.bold))
                        Text("4.86 ★ rider rating").foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 6)
            }
            Section {
                RowCell(icon: "wallet.pass.fill", iconColor: .black, title: "Wallet", subtitle: "Visa •••• 4242 · \(RydeCfg.cash)", chevron: false)
                RowCell(icon: "shield.fill", iconColor: .black, title: "Safety", chevron: false)
                RowCell(icon: "questionmark.circle.fill", iconColor: .black, title: "Help", chevron: false)
                NavigationLink(value: RydeRoute.settings) { RowCell(icon: "gearshape.fill", iconColor: .black, title: "Settings", chevron: false) }
            }
        }
        .navigationTitle("Account")
    }
}


// MARK: - Live Activity (lock screen + Dynamic Island)

import ActivityKit

enum RydeLive {
    static var activity: Activity<RydeActivityAttributes>?
    static var timer: Timer?

    static func start(place: Place, option: RideOption, price: String) {
        LiveActivities.endAll(RydeActivityAttributes.self)
        let attrs = RydeActivityAttributes(driverName: RydeCfg.driver, car: RydeCfg.car, plate: RydeCfg.plate,
                                           tier: option.name, destination: place.name, price: price)
        activity = LiveActivities.start(attrs, .init(status: "Finding your driver…", etaMinutes: 0,
                                                     arrival: Date().addingTimeInterval(60 * 4), progress: 0.05))
    }

    /// Driver matched: count down 3 minutes and creep the progress bar towards pickup.
    static func matched() {
        let arrival = Date().addingTimeInterval(180)
        LiveActivities.update(activity, .init(status: "\(RydeCfg.driver) is on the way", etaMinutes: 3, arrival: arrival, progress: 0.15))
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { t in
            let left = arrival.timeIntervalSinceNow
            if left <= 0 {
                LiveActivities.update(activity, .init(status: "\(RydeCfg.driver) has arrived", etaMinutes: 0, arrival: Date(), progress: 1))
                t.invalidate(); return
            }
            let mins = Int(ceil(left / 60))
            LiveActivities.update(activity, .init(status: mins <= 1 ? "Arriving now" : "\(RydeCfg.driver) is on the way",
                                                  etaMinutes: mins, arrival: arrival, progress: 0.15 + 0.85 * (1 - left / 180)))
        }
    }

    static func end() {
        timer?.invalidate()
        LiveActivities.endAll(RydeActivityAttributes.self)
        activity = nil
    }
}
