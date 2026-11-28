// Ryde: a parody ride-hailing app. "Ryde or die." No cars will arrive.
import SwiftUI

let rydeBrand = Brand(name: "Ryde Me", primary: Color(hex: 0x111111), accent: Color(hex: 0x2BD37A),
                      background: Color(hex: 0xF3F3F3))

@main struct RydeApp: App {
    @StateObject var state = DemoState()
    var body: some Scene {
        WindowGroup {
            RydeRoot()
                .environmentObject(state)
                .environment(\.brand, rydeBrand)
                .tint(.black)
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
}

let rideOptions: [RideOption] = [
    RideOption(name: "RydeX", blurb: "Affordable everyday rides", seats: 4, mult: 1.0, etaMin: 3, icon: "car.fill", promo: true),
    RideOption(name: "Wait & Save", blurb: "Wait a bit. Save a bit. Ponder life.", seats: 4, mult: 0.82, etaMin: 12, icon: "hourglass"),
    RideOption(name: "Ryde Comfort", blurb: "Newer cars, extra legroom, quiet mode", seats: 4, mult: 1.28, etaMin: 4, icon: "car.side.fill", surge: true),
    RideOption(name: "RydeXL", blurb: "Bigger cars for groups and IKEA hauls", seats: 6, mult: 1.62, etaMin: 6, icon: "bus.fill", surge: true),
    RideOption(name: "Ryde Exec", blurb: "Black cars. Driver judges you silently.", seats: 4, mult: 2.35, etaMin: 7, icon: "car.rear.fill"),
    RideOption(name: "Ryde Donkey", blurb: "Slow but scenic. Carrot tip not included.", seats: 1, mult: 0.25, etaMin: 45, icon: "hare.fill"),
]

func fare(_ o: RideOption, _ p: Place) -> Double {
    let base = 3.0 + p.miles * 1.55 + Double(p.minutes) * 0.22
    let surge = o.surge ? 1.4 : 1.0
    return ((base * o.mult * surge) * 100).rounded() / 100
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
            ChatView(key: "chat.driver", title: "Gary · Toyota Prius-ish", seed: [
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
                    Text("Ryde Me").font(.system(size: 36, weight: .heavy))
                    Text("Ryde or die.").font(.subheadline.italic()).foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 20).padding(.top, 8)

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
                HStack(spacing: 12) {
                    ForEach([("Ride", "car.fill"), ("Reserve", "calendar"), ("Courier", "shippingbox.fill"), ("Donkey", "hare.fill")], id: \.0) { s in
                        VStack(spacing: 8) {
                            Image(systemName: s.1).font(.title2).frame(width: 74, height: 58)
                                .background(Color(hex: 0xEEEEEE), in: RoundedRectangle(cornerRadius: 12))
                            Text(s.0).font(.caption.weight(.semibold))
                        }
                    }
                }
                .padding(.horizontal, 20)

                ZStack(alignment: .leading) {
                    LinearGradient(colors: [Color(hex: 0x1C6B48), Color(hex: 0x2BD37A)], startPoint: .leading, endPoint: .trailing)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("20% off your next 3 RydeX trips").font(.title3.weight(.bold))
                        Text("Promo applied automatically. Expires when we feel like it.").font(.subheadline)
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

struct FakeMap: View {
    var label: String
    var body: some View {
        ZStack {
            Color(hex: 0xE7ECEF)
            Canvas { ctx, size in
                for i in stride(from: 0.0, through: size.width, by: 46) {
                    ctx.stroke(Path { $0.move(to: CGPoint(x: i, y: 0)); $0.addLine(to: CGPoint(x: i + 40, y: size.height)) },
                               with: .color(.white), lineWidth: 7)
                }
                for j in stride(from: 0.0, through: size.height, by: 52) {
                    ctx.stroke(Path { $0.move(to: CGPoint(x: 0, y: j)); $0.addLine(to: CGPoint(x: size.width, y: j + 18)) },
                               with: .color(.white), lineWidth: 5)
                }
                ctx.fill(Path(ellipseIn: CGRect(x: size.width * 0.62, y: size.height * 0.12, width: 120, height: 70)),
                         with: .color(Color(hex: 0xC8E6C9)))
                var route = Path()
                route.move(to: CGPoint(x: size.width * 0.2, y: size.height * 0.78))
                route.addCurve(to: CGPoint(x: size.width * 0.8, y: size.height * 0.25),
                               control1: CGPoint(x: size.width * 0.35, y: size.height * 0.2),
                               control2: CGPoint(x: size.width * 0.6, y: size.height * 0.9))
                ctx.stroke(route, with: .color(.black), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                ctx.fill(Path(ellipseIn: CGRect(x: size.width * 0.2 - 9, y: size.height * 0.78 - 9, width: 18, height: 18)), with: .color(.black))
                ctx.fill(Path(CGRect(x: size.width * 0.8 - 9, y: size.height * 0.25 - 9, width: 18, height: 18)), with: .color(.black))
            }
            VStack {
                HStack {
                    Spacer()
                    Text(label).font(.caption.weight(.bold)).padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.black, in: Capsule()).foregroundStyle(.white)
                }
                Spacer()
            }
            .padding(12)
        }
    }
}

struct RideOptionsView: View {
    var place: Place
    @EnvironmentObject var nav: RydeNav
    @State private var selected = "RydeX"
    @State private var confirming = false

    var body: some View {
        let option = rideOptions.first { $0.name == selected }!
        VStack(spacing: 0) {
            FakeMap(label: "\(place.minutes) min · \(String(format: "%.1f", place.miles)) mi")
                .frame(height: 200)
            ScrollView {
                VStack(spacing: 0) {
                    Text("Choose a ride").font(.headline).padding(.vertical, 10)
                    InfoBanner(icon: "bolt.fill", title: "Busy area · Fares are higher than usual",
                               message: "Some rides have surge pricing. Wait & Save or the donkey are cheaper.", color: .orange)
                        .padding(.bottom, 8)
                    ForEach(rideOptions) { o in
                        Button { selected = o.name } label: { optionRow(o) }.buttonStyle(.plain)
                    }
                }
            }
            BottomBar {
                HStack {
                    Image(systemName: "creditcard.fill")
                    Text("Visa •••• 4242 · Promo 20% off RydeX").font(.subheadline.weight(.semibold))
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
                RowCell(icon: "figure.wave", iconColor: .black, title: "Old Street Station, Exit 2",
                        subtitle: "Stand by the coffee cart. Look approachable.", chevron: false)
                Divider()
                PriceLine(label: "\(option.name) to \(place.name)", value: gbp(fare(option, place) * (option.promo ? 0.8 : 1)), bold: true,
                          info: option.surge ? "Includes surge (busy area)" : (option.promo ? "20% promo applied" : nil))
                Spacer()
                PrimaryButton("Confirm pickup") {
                    confirming = false
                    nav.path.append(.searching(place.name, option.name))
                }
            }
            .padding(20)
            .presentationDetents([.medium])
        }
    }

    func optionRow(_ o: RideOption) -> some View {
        let price = fare(o, place)
        let isSel = o.name == selected
        return HStack(spacing: 14) {
            Image(systemName: o.icon).font(.system(size: 30)).frame(width: 64, height: 48)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(o.name).font(.headline)
                    Image(systemName: "person.fill").font(.caption)
                    Text("\(o.seats)").font(.subheadline)
                    if o.surge { Badge(text: "Surge 1.4×", color: .orange) }
                    if o.promo { Badge(text: "20% off", color: Color(hex: 0x1C8A55)) }
                }
                Text("\(clock(plus: o.etaMin + place.minutes)) drop-off · \(o.etaMin) min away").font(.subheadline)
                Text(o.blurb).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if o.promo {
                    Text(gbp(price * 0.8)).font(.headline)
                    Text(gbp(price)).font(.caption).strikethrough().foregroundStyle(.secondary)
                } else {
                    Text(gbp(price)).font(.headline)
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12).stroke(isSel ? Color.black : Color.clear, lineWidth: 2.5))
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
            FakeMap(label: matched ? "Driver 3 min away" : "Searching…").frame(height: 280)
            VStack(alignment: .leading, spacing: 16) {
                if !matched {
                    HStack(spacing: 14) {
                        ZStack {
                            Circle().stroke(Color.black.opacity(0.2), lineWidth: 6).frame(width: 52, height: 52)
                                .scaleEffect(pulse ? 1.25 : 0.85).opacity(pulse ? 0.2 : 1)
                            Image(systemName: option.icon).font(.title2)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Finding your driver…").font(.title2.weight(.bold))
                            Text("Connecting you with nearby \(option.name) drivers").foregroundStyle(.secondary)
                        }
                    }
                    ProgressView().progressViewStyle(.linear).tint(.black)
                } else {
                    Text("Gary is on the way").font(.title2.weight(.bold))
                    HStack(spacing: 14) {
                        Image(systemName: "person.crop.circle.fill").font(.system(size: 50))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Gary · 4.91 ★").font(.headline)
                            Text("Toyota Prius-ish · Silver").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("LR19 RYD").font(.headline.monospaced()).padding(8)
                            .background(Color(hex: 0xFFD400), in: RoundedRectangle(cornerRadius: 6))
                    }
                    NavigationLink(value: RydeRoute.chat) {
                        HStack {
                            Image(systemName: "message.fill")
                            Text("Send a message to Gary")
                            Spacer()
                        }
                        .padding(.horizontal, 16).frame(height: 52)
                        .background(Color(hex: 0xEEEEEE), in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                }
                PriceLine(label: "\(option.name) to \(place.name)", value: gbp(fare(option, place) * (option.promo ? 0.8 : 1)))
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
            DispatchQueue.main.asyncAfter(deadline: .now() + 7) { withAnimation { matched = true } }
        }
        .confirmationDialog(matched ? "Cancel this ride? A £4.00 cancellation fee may apply." : "Cancel your ride request?",
                            isPresented: $askCancel, titleVisibility: .visible) {
            Button("Yes, cancel", role: .destructive) { popToRoot() }
            Button("Keep searching", role: .cancel) {}
        }
    }
}

// MARK: - Activity + account

struct RydeActivity: View {
    var body: some View {
        List {
            Section("Past") {
                RowCell(icon: "car.fill", iconColor: .black, title: "King's Cross St Pancras", subtitle: "Wed 25 Nov · 18:22 · RydeX", trailing: "£11.40", chevron: false)
                RowCell(icon: "car.fill", iconColor: .black, title: "Shoreditch High Street", subtitle: "Sat 21 Nov · 23:58 · Ryde Comfort", trailing: "£17.85", chevron: false)
                RowCell(icon: "hare.fill", iconColor: .black, title: "Camden Market", subtitle: "Sun 15 Nov · 11:04 · Ryde Donkey", trailing: "£3.50", chevron: false)
                RowCell(icon: "airplane", iconColor: .black, title: "Heathrow Terminal 5", subtitle: "Mon 9 Nov · 05:31 · RydeX", trailing: "£48.20", chevron: false)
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
                RowCell(icon: "wallet.pass.fill", iconColor: .black, title: "Wallet", subtitle: "Visa •••• 4242 · Ryde Cash £0.00", chevron: false)
                RowCell(icon: "shield.fill", iconColor: .black, title: "Safety", chevron: false)
                RowCell(icon: "questionmark.circle.fill", iconColor: .black, title: "Help", chevron: false)
                NavigationLink(value: RydeRoute.settings) { RowCell(icon: "gearshape.fill", iconColor: .black, title: "Settings", chevron: false) }
            }
        }
        .navigationTitle("Account")
    }
}
