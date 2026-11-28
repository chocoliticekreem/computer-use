// Eat Me: a parody food-delivery app. Fake restaurants, fake fees, fake refunds.
import SwiftUI

// The same sources also build "Munch Box" (target MunchBox, compile flag MUNCHBOX): different branding,
// restaurant order/ETAs and fees, so the same basket costs a different amount in each app.
#if MUNCHBOX
let grubBrand = Brand(name: "Munch Box", primary: Color(hex: 0x111111), accent: Color(hex: 0x19C45A))
let grubHighlight = Color(hex: 0x19C45A)
let grubWordmark = "munch box"
let grubTagline = "Open wide."
let grubServiceInfo = "Helps us run Munch Box and keep the box shut"
let grubMascot = "We've had a word with the box."
#else
let grubBrand = Brand(name: "Eat Me", primary: Color(hex: 0x12B5A6), accent: Color(hex: 0xFF8A3D))
let grubHighlight = Color(hex: 0x12B5A6)
let grubWordmark = "eat me"
let grubTagline = "We come to you."
let grubServiceInfo = "Helps us run Eat Me and pay for the kangaroo"
let grubMascot = "We've had a word with the kangaroo."
#endif

@main struct GrubrooApp: App {
    @StateObject var state = DemoState()
    @StateObject var basket = Basket()
    var body: some Scene {
        WindowGroup {
            GrubRoot()
                .environmentObject(state)
                .environmentObject(basket)
                .environment(\.brand, grubBrand)
                .tint(grubBrand.primary)
        }
    }
}

// MARK: - Data

struct MenuItem: Identifiable, Hashable, Codable {
    var id: String
    var name: String
    var desc: String
    var price: Double
    var symbol: String
    var popular = false
}

struct Restaurant: Identifiable, Hashable {
    var id: String
    var name: String
    var cuisine: String
    var rating: Double
    var reviews: String
    var eta: String
    var distance: String
    var symbol: String
    var color: Color
    var tag: String? = nil
    var menu: [(String, [MenuItem])]

    static func == (a: Restaurant, b: Restaurant) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
    var allItems: [MenuItem] { menu.flatMap { $0.1 } }
}

let baseRestaurants: [Restaurant] = [
    Restaurant(id: "mcd", name: "McDougal's Old Street", cuisine: "Burgers · American · Breakfast", rating: 4.3, reviews: "500+",
               eta: "15–25 min", distance: "0.4 mi", symbol: "takeoutbag.and.cup.and.straw.fill", color: Color(hex: 0xD9412B),
               tag: "Popular near you", menu: [
        ("Meals", [
            MenuItem(id: "bigmic", name: "Big Mic Meal", desc: "Two patties, special sauce, lettuce, cheese, pickles, onions on a sesame bun. With fries and a drink.", price: 7.99, symbol: "fork.knife", popular: true),
            MenuItem(id: "nuggmeal", name: "9 Chicken McNuggles Meal", desc: "Nine nuggles with two dips, fries and a drink.", price: 7.49, symbol: "fork.knife"),
            MenuItem(id: "filet", name: "Filet-o-Fiche Meal", desc: "A fish of some description. Fries and a drink.", price: 6.89, symbol: "fish.fill"),
        ]),
        ("Sides & drinks", [
            MenuItem(id: "cola", name: "Coca-Cola (Medium)", desc: "Ice cold. Mostly ice.", price: 2.29, symbol: "cup.and.saucer.fill", popular: true),
            MenuItem(id: "fries", name: "Large Fries", desc: "Salted, golden, gone in 40 seconds.", price: 2.49, symbol: "flame.fill"),
            MenuItem(id: "cheesy", name: "Cheesy Bites", desc: "Six bites of molten regret.", price: 3.19, symbol: "circle.grid.cross.fill"),
        ]),
        ("Desserts", [
            MenuItem(id: "flurry", name: "McFlurrie Oreo-ish", desc: "The machine is working today. Probably.", price: 2.59, symbol: "snowflake"),
        ]),
    ]),
    Restaurant(id: "nandos", name: "Nando-ish", cuisine: "Peri-peri · Chicken", rating: 4.6, reviews: "1,000+",
               eta: "25–40 min", distance: "1.1 mi", symbol: "flame.fill", color: Color(hex: 0xB3172E), menu: [
        ("Chicken", [
            MenuItem(id: "half", name: "1/2 Chicken", desc: "Flame-grilled. Choose your heat: Lemon & Herb to 'Call an ambulance'.", price: 10.95, symbol: "flame.fill", popular: true),
            MenuItem(id: "wrap", name: "Fino-ish Wrap", desc: "Chicken breast, peri mayo, regret-free.", price: 9.25, symbol: "fork.knife"),
        ]),
        ("Sides", [
            MenuItem(id: "chips", name: "Peri Chips", desc: "Dusted with the good stuff.", price: 3.95, symbol: "flame"),
            MenuItem(id: "rice", name: "Spicy Rice", desc: "Mildly spicy. Wildly orange.", price: 3.95, symbol: "circle.dotted"),
        ]),
    ]),
    Restaurant(id: "wok", name: "Wok This Way", cuisine: "Chinese · Noodles", rating: 4.5, reviews: "800+",
               eta: "20–35 min", distance: "0.8 mi", symbol: "frying.pan.fill", color: Color(hex: 0xE0A100),
               tag: "20% off selected items", menu: [
        ("Noodles", [
            MenuItem(id: "chow", name: "Chicken Chow Mein", desc: "Walks this way, talks this way.", price: 8.80, symbol: "frying.pan.fill", popular: true),
            MenuItem(id: "singapore", name: "Singapore Noodles", desc: "Curry-spiced vermicelli, prawns, char siu.", price: 9.20, symbol: "frying.pan"),
        ]),
        ("Starters", [
            MenuItem(id: "rolls", name: "Spring Rolls (4)", desc: "Crispy. Loud. Delicious.", price: 4.50, symbol: "rectangle.stack.fill"),
        ]),
    ]),
    Restaurant(id: "pret", name: "Pret-a-Mangle", cuisine: "Sandwiches · Coffee · Healthy-ish", rating: 4.4, reviews: "300+",
               eta: "10–20 min", distance: "0.2 mi", symbol: "cup.and.saucer.fill", color: Color(hex: 0x7A1F2B), menu: [
        ("Sandwiches", [
            MenuItem(id: "blt", name: "Very Mangled BLT", desc: "Bacon, lettuce, tomato, enthusiasm.", price: 5.25, symbol: "square.split.diagonal.fill", popular: true),
            MenuItem(id: "tuna", name: "Tuna Mayo Baguette", desc: "Fish, but make it lunch.", price: 4.95, symbol: "fish"),
        ]),
        ("Coffee", [
            MenuItem(id: "latte", name: "Oat Flat White", desc: "You know you want it.", price: 3.45, symbol: "cup.and.saucer.fill"),
        ]),
    ]),
    Restaurant(id: "kebab", name: "Kebabylon", cuisine: "Turkish · Grill · Late night", rating: 4.7, reviews: "200+",
               eta: "30–45 min", distance: "1.6 mi", symbol: "fork.knife.circle.fill", color: Color(hex: 0x6B8E23),
               tag: "Open till 4am", menu: [
        ("Grill", [
            MenuItem(id: "doner", name: "Large Doner Wrap", desc: "The 2am classic, now available at lunchtime.", price: 9.50, symbol: "fork.knife", popular: true),
            MenuItem(id: "halloumi", name: "Halloumi Fries", desc: "Squeaky and proud of it.", price: 5.50, symbol: "rectangle.grid.1x2.fill"),
        ]),
    ]),
    Restaurant(id: "greg", name: "Greggles", cuisine: "Bakery · Breakfast", rating: 4.2, reviews: "900+",
               eta: "10–20 min", distance: "0.3 mi", symbol: "birthday.cake.fill", color: Color(hex: 0x1E4FA3), menu: [
        ("Bakes", [
            MenuItem(id: "sroll", name: "Sausage Roll-ish", desc: "Flaky pastry, sausage, a vibe.", price: 1.45, symbol: "oval.portrait.fill", popular: true),
            MenuItem(id: "vroll", name: "Vegan Sausage Roll-ish", desc: "Same vibe, no sausage.", price: 1.55, symbol: "leaf.fill"),
        ]),
    ]),
]

let popThighs = Restaurant(id: "popthighs", name: "Pop Thighs", cuisine: "Fried chicken · Louisiana-style · Sandwiches",
                           rating: 4.5, reviews: "700+", eta: "15–25 min", distance: "0.5 mi", symbol: "flame.fill",
                           color: Color(hex: 0xE5671E), tag: "Crunch first, ask questions later", menu: [
    ("Sandwiches", [
        MenuItem(id: "pt-classic", name: "Classic Chicken Sandwich", desc: "Buttermilk-battered thigh, pickles and mayo on a brioche bun. Louisiana-ish.", price: 5.49, symbol: "flame.fill", popular: true),
        MenuItem(id: "pt-spicy", name: "Spicy Chicken Sandwich", desc: "Same crunch, Cajun spicy mayo. Hot enough to have opinions.", price: 5.79, symbol: "flame"),
    ]),
    ("Chicken", [
        MenuItem(id: "pt-tenders", name: "3pc Tenders", desc: "Three hand-battered tenders with one dip.", price: 5.99, symbol: "circle.grid.cross.fill"),
    ]),
    ("Sides", [
        MenuItem(id: "pt-fries", name: "Cajun Fries", desc: "Seasoned like they owe someone money.", price: 2.69, symbol: "flame"),
        MenuItem(id: "pt-biscuit", name: "Biscuit", desc: "A buttery American scone. Do not put jam on it. Or do.", price: 1.49, symbol: "circle.fill"),
    ]),
])

#if MUNCHBOX
// Munch Box: different shop order and slightly different ETAs for the same restaurants.
let restaurants: [Restaurant] = {
    let eta: [String: String] = ["popthighs": "20–30 min", "mcd": "15–30 min", "nandos": "30–45 min", "wok": "25–35 min",
                                 "pret": "10–25 min", "kebab": "35–50 min", "greg": "15–25 min"]
    let order = ["nandos", "popthighs", "wok", "mcd", "kebab", "pret", "greg"]
    let all = baseRestaurants + [popThighs]
    return order.compactMap { id in
        guard var r = all.first(where: { $0.id == id }) else { return nil }
        if let e = eta[id] { r.eta = e }
        if id == "popthighs" { r.tag = "£1.00 off delivery" }
        return r
    }
}()
#else
let restaurants: [Restaurant] = [baseRestaurants[0], popThighs] + baseRestaurants.dropFirst()
#endif

// MARK: - Photos (asset catalog slugs)

let restaurantPhoto: [String: String] = [
    "mcd": "hero-mcdougals", "nandos": "hero-nandoish", "wok": "hero-wokthisway",
    "pret": "hero-pretamangle", "kebab": "chicken-wrap", "greg": "salad",
    "popthighs": "nuggets",
]

let itemPhoto: [String: String] = [
    "bigmic": "burger-meal", "nuggmeal": "nuggets", "filet": "burger-meal", "cola": "cola", "fries": "fries",
    "cheesy": "nuggets", "flurry": "milkshake",
    "half": "hero-nandoish", "wrap": "chicken-wrap", "chips": "fries", "rice": "salad",
    "chow": "noodles-box", "singapore": "hero-wokthisway", "rolls": "noodles-box",
    "blt": "hero-pretamangle", "tuna": "salad",
    "doner": "chicken-wrap", "halloumi": "fries",
    "pt-classic": "burger-meal", "pt-spicy": "chicken-wrap", "pt-tenders": "nuggets", "pt-fries": "fries",
]

extension Restaurant {
    var photo: String? { restaurantPhoto[id] }
}

func photoForOrderLine(_ name: String) -> String? {
    for r in restaurants { if let i = r.allItems.first(where: { $0.name == name }) { return itemPhoto[i.id] } }
    return nil
}

func restaurantNamed(_ name: String) -> Restaurant? { restaurants.first { $0.name == name } }

/// Fixed-frame photo with a gradient + SF Symbol fallback when no photo exists.
struct GrubPhoto: View {
    var name: String?
    var symbol: String = "fork.knife"
    var color: Color = grubHighlight
    var width: CGFloat? = nil
    var height: CGFloat
    var corner: CGFloat = 12
    var body: some View {
        Group {
            if let name {
                Color.clear.overlay(Image(name).resizable().scaledToFill())
            } else {
                LinearGradient(colors: [color, color.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay(Image(systemName: symbol).font(.system(size: height * 0.38)).foregroundStyle(.white.opacity(0.9)))
            }
        }
        .frame(width: width, height: height)
        .frame(maxWidth: width == nil ? .infinity : nil)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .accessibilityHidden(true)
    }
}

// MARK: - Personalised pricing

enum AccountType: String, CaseIterable { case new = "New", loyal = "Loyal", lapsed = "Lapsed" }

/// Per-launch "market conditions": fees and promos wobble every time the app is opened, like real
/// dynamic pricing, so each comparison run is different. Fixed for the whole session (basket == checkout).
enum Market {
    private static var rng = SystemRandomNumberGenerator()
    static let deliveryJitter: Double = [-0.50, -0.30, 0, 0, 0.20, 0.40, 0.80, 1.20].randomElement(using: &rng)!
    static let serviceJitter: Double = [-0.03, -0.01, 0, 0.01, 0.02, 0.04].randomElement(using: &rng)!
    #if MUNCHBOX
    static let promoOff: Double = [0, 0.50, 1.00, 1.00, 1.50, 2.00].randomElement(using: &rng)!
    #else
    static let promoOff: Double = [0, 0, 0, 0.75, 1.00, 1.50].randomElement(using: &rng)!
    #endif
}

struct Fees {
    var subtotal: Double
    var account: AccountType

    #if MUNCHBOX
    // Munch Box: cheaper delivery (with a £1.00 promo off it) but a chunkier service fee.
    var deliveryBase: Double {
        let base: Double
        switch account { case .new: base = 0.99; case .loyal: base = 1.99; case .lapsed: base = 1.49 }
        return max(0.49, base + Market.deliveryJitter)
    }
    var promo: Double { min(Market.promoOff, deliveryBase) }
    var serviceRate: Double {
        let r: Double
        switch account { case .new: r = 0.10; case .loyal: r = 0.15; case .lapsed: r = 0.12 }
        return max(0.03, r + Market.serviceJitter)
    }
    var service: Double { (subtotal * serviceRate * 100).rounded() / 100 + (account == .loyal ? 1.00 : 0.50) }
    #else
    // "Loyal" customers quietly pay a bit more; "Lapsed" get a win-back discount. The demo's whole point.
    var deliveryBase: Double {
        let base: Double
        switch account { case .new: base = 0.99; case .loyal: base = 2.79; case .lapsed: base = 1.49 }
        return max(0.49, base + Market.deliveryJitter)
    }
    var promo: Double { min(Market.promoOff, deliveryBase) }
    var serviceRate: Double {
        let r: Double
        switch account { case .new: r = 0.05; case .loyal: r = 0.12; case .lapsed: r = 0.08 }
        return max(0.03, r + Market.serviceJitter)
    }
    var service: Double { (subtotal * serviceRate * 100).rounded() / 100 + (account == .loyal ? 0.50 : 0) }
    #endif
    /// Delivery fee actually charged (after any promo).
    var delivery: Double { ((deliveryBase - promo) * 100).rounded() / 100 }
    var smallOrder: Double { subtotal > 0 && subtotal < 12 ? ((12 - subtotal) * 100).rounded() / 100 : 0 }
    var total: Double { subtotal + delivery + service + smallOrder }
}

// MARK: - Basket

final class Basket: ObservableObject {
    @Published var restaurant: Restaurant?
    @Published var qty: [String: Int] = [:]

    func add(_ item: MenuItem, from r: Restaurant) {
        if restaurant?.id != r.id { restaurant = r; qty = [:] }
        qty[item.id, default: 0] += 1
    }
    func remove(_ item: MenuItem) {
        guard let q = qty[item.id] else { return }
        qty[item.id] = q > 1 ? q - 1 : nil
        if qty.isEmpty { restaurant = nil }
    }
    var lines: [(MenuItem, Int)] {
        guard let r = restaurant else { return [] }
        return r.allItems.compactMap { i in qty[i.id].map { (i, $0) } }
    }
    var count: Int { qty.values.reduce(0, +) }
    var subtotal: Double { lines.reduce(0) { $0 + $1.0.price * Double($1.1) } }
    func clear() { restaurant = nil; qty = [:] }
}

// MARK: - Orders

struct OrderLine: Codable, Hashable { var name: String; var qty: Int; var price: Double }

struct GrubOrder: Codable, Identifiable, Hashable {
    var id: String
    var restaurant: String
    var date: String
    var status: String
    var lines: [OrderLine]
    var delivery: Double
    var service: Double
    var smallOrder: Double
    var subtotal: Double { lines.reduce(0) { $0 + $1.price * Double($1.qty) } }
    var total: Double { subtotal + delivery + service + smallOrder }
}

let seedOrders: [GrubOrder] = [
    GrubOrder(id: "GR-30417", restaurant: "McDougal's Old Street", date: "Today, 12:41", status: "Delivered",
              lines: [OrderLine(name: "Big Mic Meal", qty: 1, price: 7.99),
                      OrderLine(name: "Coca-Cola (Medium)", qty: 1, price: 2.29),
                      OrderLine(name: "Large Fries", qty: 1, price: 2.49),
                      OrderLine(name: "McFlurrie Oreo-ish", qty: 1, price: 2.59)],
              delivery: 2.79, service: 2.34, smallOrder: 0),
    GrubOrder(id: "GR-29981", restaurant: "Nando-ish", date: "Tue 24 Nov, 19:12", status: "Delivered",
              lines: [OrderLine(name: "1/2 Chicken", qty: 1, price: 10.95), OrderLine(name: "Peri Chips", qty: 2, price: 3.95)],
              delivery: 2.79, service: 2.81, smallOrder: 0),
    GrubOrder(id: "GR-29544", restaurant: "Wok This Way", date: "Fri 20 Nov, 20:03", status: "Delivered",
              lines: [OrderLine(name: "Chicken Chow Mein", qty: 1, price: 8.80), OrderLine(name: "Spring Rolls (4)", qty: 1, price: 4.50)],
              delivery: 2.79, service: 2.10, smallOrder: 0),
    GrubOrder(id: "GR-28803", restaurant: "Pret-a-Mangle", date: "Mon 16 Nov, 08:47", status: "Delivered",
              lines: [OrderLine(name: "Oat Flat White", qty: 1, price: 3.45), OrderLine(name: "Very Mangled BLT", qty: 1, price: 5.25)],
              delivery: 2.79, service: 1.54, smallOrder: 3.30),
]

extension DemoState {
    var account: AccountType { AccountType(rawValue: self["accountType"] ?? "") ?? .loyal }
    var placedOrders: [GrubOrder] { decode("placedOrders", as: [GrubOrder].self) ?? [] }
    var allOrders: [GrubOrder] { placedOrders.reversed() + seedOrders }
}

// MARK: - Routing

enum GrubRoute: Hashable {
    case restaurant(String), basket, checkout, order(String), help(String), missing(String), settings
}

struct GrubRoot: View {
    @State private var tab = 0
    @State private var homePath: [GrubRoute] = []
    @State private var ordersPath: [GrubRoute] = []
    @State private var accountPath: [GrubRoute] = []

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $homePath) {
                GrubHome().navigationDestination(for: GrubRoute.self, destination: destination)
            }
            .environment(\.popToRoot, { homePath = [] })
            .tabItem { Label("Home", systemImage: "house.fill") }.tag(0)

            NavigationStack(path: $ordersPath) {
                OrdersList().navigationDestination(for: GrubRoute.self, destination: destination)
            }
            .environment(\.popToRoot, { ordersPath = [] })
            .tabItem { Label("Orders", systemImage: "bag.fill") }.tag(1)

            NavigationStack(path: $accountPath) {
                GrubAccount().navigationDestination(for: GrubRoute.self, destination: destination)
            }
            .environment(\.popToRoot, { accountPath = [] })
            .tabItem { Label("Account", systemImage: "person.crop.circle") }.tag(2)
        }
    }

    @ViewBuilder func destination(_ r: GrubRoute) -> some View {
        switch r {
        case .restaurant(let id): RestaurantView(r: restaurants.first { $0.id == id }!)
        case .basket: BasketView()
        case .checkout: CheckoutView()
        case .order(let id): OrderDetail(orderID: id)
        case .help(let id): GetHelpView(orderID: id)
        case .missing(let id): MissingItemsView(orderID: id)
        case .settings: GrubSettings()
        }
    }
}

// MARK: - Home

struct GrubHome: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var basket: Basket
    @State private var query = ""

    var filtered: [Restaurant] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return restaurants }
        return restaurants.filter {
            $0.name.lowercased().contains(q) || $0.cuisine.lowercased().contains(q)
                || $0.allItems.contains { $0.name.lowercased().contains(q) }
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Now · Delivering to").font(.subheadline).opacity(0.85)
                            HStack(spacing: 4) {
                                Text("12 Old Street, EC1V").font(.headline)
                                Image(systemName: "chevron.down").font(.caption.weight(.bold))
                            }
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(grubWordmark).font(.system(size: 26, weight: .heavy, design: .rounded))
                            Text(grubTagline).font(.caption.weight(.semibold)).opacity(0.9)
                        }
                    }
                    SearchField(placeholder: "Search \(grubBrand.name)", text: $query)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16)
                .background(brand.primary)

                if query.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach([("Burgers", "burger-meal"), ("Chicken", "hero-nandoish"),
                                     ("Chinese", "noodles-box"), ("Sandwiches", "hero-pretamangle"),
                                     ("Fries", "fries"), ("Wrap", "chicken-wrap"), ("Healthy", "salad")], id: \.0) { c in
                                Button { query = c.0 } label: {
                                    VStack(spacing: 6) {
                                        Image(c.1).resizable().scaledToFill()
                                            .frame(width: 64, height: 64).clipShape(Circle())
                                            .overlay(Circle().stroke(Color.white, lineWidth: 2))
                                            .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
                                        Text(c.0).font(.caption.weight(.semibold)).foregroundStyle(.primary)
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(c.0)
                            }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 14)
                    }

                    GrubHeroCarousel()

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(["Offers", "Under 30 min", "Rating 4.5+", "Free delivery", "\(grubBrand.name) Plus"], id: \.self) { f in
                                Text(f).font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14).frame(height: 36)
                                    .background(Color.white, in: Capsule())
                                    .overlay(Capsule().stroke(Color.black.opacity(0.08)))
                            }
                        }
                        .padding(.horizontal, 16).padding(.top, 14)
                    }

                    InfoBanner(icon: "gift.fill", title: "\(grubBrand.name) Plus: free delivery*",
                               message: "*On orders over £25. Delivery fees still apply. Terms are long.", color: brand.accent)
                        .padding(.top, 12)
                }

                SectionHeader(title: query.isEmpty ? "Restaurants near you" : "Results for \"\(query)\"",
                              action: query.isEmpty ? "\(filtered.count) open now" : nil)
                if filtered.isEmpty {
                    Text("No restaurants found. Try 'McDougal's'.").foregroundStyle(.secondary).padding(30)
                }
                LazyVStack(spacing: 14) {
                    ForEach(filtered) { r in
                        NavigationLink(value: GrubRoute.restaurant(r.id)) { RestaurantCard(r: r) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 24)
            }
        }
        .background(brand.background)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .bottom) { BasketPill() }
    }
}

struct GrubHeroCarousel: View {
    @State private var page = 0
    let slides: [(String, String, String, String)] = [
        ("mcd", "hero-mcdougals", "Big Mic Meal from £7.99", "McDougal's Old Street · 15–25 min"),
        ("wok", "hero-wokthisway", "20% off selected noodles", "Wok This Way · ends Sunday"),
        ("nandos", "hero-nandoish", "Peri-peri, now even peri-er", "Nando-ish · 4.6 rating"),
        ("pret", "hero-pretamangle", "Lunch in 10–20 min", "Pret-a-Mangle · 0.2 mi"),
    ]
    var body: some View {
      VStack(spacing: 0) {
        TabView(selection: $page) {
            ForEach(Array(slides.enumerated()), id: \.offset) { i, s in
                NavigationLink(value: GrubRoute.restaurant(s.0)) {
                    ZStack(alignment: .bottomLeading) {
                        GrubPhoto(name: s.1, height: 170, corner: 18)
                        LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(s.2).font(.title3.weight(.heavy)).foregroundStyle(.white)
                            Text(s.3).font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.9))
                        }
                        .padding(14)
                    }
                    .padding(.horizontal, 16)
                }
                .buttonStyle(.plain)
                .tag(i)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(height: 172)
        HStack(spacing: 6) {
            ForEach(0..<slides.count, id: \.self) { i in
                Capsule().fill(i == page ? grubHighlight : Color.black.opacity(0.18))
                    .frame(width: i == page ? 18 : 7, height: 7)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
      }
    }
}

struct RestaurantCard: View {
    @EnvironmentObject var state: DemoState
    var r: Restaurant
    var body: some View {
        let fee = Fees(subtotal: 20, account: state.account).delivery
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                GrubPhoto(name: r.photo, symbol: r.symbol, color: r.color, height: 160, corner: 0)
                HStack {
                    if let tag = r.tag { Badge(text: tag, color: grubHighlight, filled: true) }
                    Spacer()
                    Image(systemName: "heart").font(.subheadline.weight(.bold)).foregroundStyle(.primary)
                        .frame(width: 34, height: 34).background(.white, in: Circle())
                }
                .padding(10)
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        VStack(spacing: 0) {
                            Text(r.eta.replacingOccurrences(of: " min", with: "")).font(.subheadline.weight(.heavy))
                            Text("min").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.white, in: RoundedRectangle(cornerRadius: 12))
                        .shadow(color: .black.opacity(0.15), radius: 4, y: 1)
                    }
                }
                .padding(10)
            }
            .frame(height: 160)
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(r.name).font(.headline).lineLimit(1)
                    Spacer()
                    HStack(spacing: 3) {
                        Image(systemName: "star.fill").font(.caption2)
                        Text(String(format: "%.1f", r.rating)).font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(grubHighlight, in: Capsule())
                }
                Text(r.cuisine).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                HStack(spacing: 6) {
                    Label("\(gbp(fee)) delivery", systemImage: "bicycle")
                    Text("·")
                    Text(r.distance)
                    Text("·")
                    Text("\(r.reviews) ratings")
                }
                .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(12)
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.07), radius: 8, y: 3)
        .padding(.horizontal, 16)
    }
}

struct BasketPill: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var basket: Basket
    var body: some View {
        if basket.count > 0 {
            NavigationLink(value: GrubRoute.basket) {
                HStack {
                    Text("\(basket.count)").font(.headline).frame(width: 30, height: 30)
                        .background(Color.white.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
                    Spacer()
                    Text("View basket").font(.headline)
                    Spacer()
                    Text(gbp(basket.subtotal)).font(.headline)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(height: 58)
                .background(brand.primary, in: RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal, 16).padding(.bottom, 8)
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Restaurant menu

struct RestaurantView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var basket: Basket
    @EnvironmentObject var state: DemoState
    var r: Restaurant

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                GrubPhoto(name: r.photo, symbol: r.symbol, color: r.color, height: 220, corner: 0)
                    .overlay(LinearGradient(colors: [.black.opacity(0.25), .clear], startPoint: .top, endPoint: .center))
                VStack(alignment: .leading, spacing: 8) {
                    Text(r.name).font(.title.weight(.bold))
                    Text(r.cuisine).foregroundStyle(.secondary)
                    HStack(spacing: 14) {
                        Label(String(format: "%.1f (%@)", r.rating, r.reviews), systemImage: "star.fill")
                            .foregroundStyle(grubHighlight)
                        Label(r.eta, systemImage: "clock")
                        Label(r.distance, systemImage: "location")
                    }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    Divider().padding(.vertical, 2)
                    HStack(spacing: 10) {
                        Image(systemName: "bicycle").foregroundStyle(brand.primary)
                        Text("\(gbp(Fees(subtotal: 20, account: state.account).delivery)) delivery · £12 minimum before small order fee")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let tag = r.tag {
                        HStack(spacing: 10) {
                            Image(systemName: "tag.fill").foregroundStyle(brand.accent)
                            Text(tag).font(.subheadline.weight(.semibold))
                        }
                    }
                }
                .padding(16)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .shadow(color: .black.opacity(0.08), radius: 10, y: 3)
                .padding(.horizontal, 12)
                .offset(y: -28)
                .padding(.bottom, -28)
                ForEach(r.menu, id: \.0) { section in
                    Text(section.0).font(.title3.weight(.bold)).padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 4)
                    ForEach(section.1) { item in
                        MenuRow(item: item, qty: basket.restaurant?.id == r.id ? (basket.qty[item.id] ?? 0) : 0,
                                add: { basket.add(item, from: r) }, remove: { basket.remove(item) })
                        Divider().padding(.leading, 16)
                    }
                }
                Spacer(minLength: 30)
            }
        }
        .background(Color.white)
        .navigationTitle(r.name)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { BasketPill() }
    }
}

struct MenuRow: View {
    @Environment(\.brand) var brand
    var item: MenuItem
    var qty: Int
    var add: () -> Void
    var remove: () -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.name).font(.body.weight(.semibold))
                    if item.popular { Badge(text: "Popular", color: brand.accent) }
                }
                Text(item.desc).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                Text(gbp(item.price)).font(.body)
                if qty > 0 {
                    HStack(spacing: 0) {
                        Button(action: remove) {
                            Image(systemName: "minus").frame(width: 44, height: 36)
                        }.accessibilityLabel("Remove one \(item.name)")
                        Text("\(qty)").font(.headline).frame(minWidth: 28)
                        Button(action: add) {
                            Image(systemName: "plus").frame(width: 44, height: 36)
                        }.accessibilityLabel("Add another \(item.name)")
                    }
                    .foregroundStyle(brand.primary)
                    .background(brand.primary.opacity(0.12), in: Capsule())
                    .padding(.top, 2)
                }
            }
            Spacer()
            ZStack(alignment: .bottomTrailing) {
                GrubPhoto(name: itemPhoto[item.id], symbol: item.symbol, color: brand.primary.opacity(0.85), width: 96, height: 96)
                if qty == 0 {
                    Button(action: add) {
                        Text("Add").font(.subheadline.weight(.bold)).padding(.horizontal, 14).padding(.vertical, 8)
                            .foregroundStyle(brand.primary).background(Color.white, in: Capsule())
                            .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
                    }
                    .offset(x: 6, y: 8)
                    .accessibilityLabel("Add \(item.name)")
                }
            }
        }
        .padding(16)
        .contentShape(Rectangle())
        .onTapGesture { if qty == 0 { add() } }
    }
}

// MARK: - Basket + checkout

struct FeeBreakdown: View {
    var fees: Fees
    var body: some View {
        VStack(spacing: 0) {
            PriceLine(label: "Subtotal", value: gbp(fees.subtotal))
            if fees.promo > 0 {
                PriceLine(label: "Delivery fee", value: gbp(fees.delivery),
                          info: "Promo applied: \(gbp(fees.promo)) off delivery", strike: gbp(fees.deliveryBase))
            } else {
                PriceLine(label: "Delivery fee", value: gbp(fees.delivery),
                          info: fees.account == .new ? "New customer offer" : nil)
            }
            PriceLine(label: "Service fee", value: gbp(fees.service),
                      info: grubServiceInfo)
            PriceLine(label: "Small order fee", value: gbp(fees.smallOrder),
                      info: fees.smallOrder > 0 ? "Added to orders under £12.00. Add \(gbp(fees.smallOrder)) more to remove it."
                                                : "Not applied: order is £12.00 or more")
            Divider().padding(.vertical, 4)
            PriceLine(label: "Total", value: gbp(fees.total), bold: true)
        }
    }
}

struct BasketView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var basket: Basket
    @EnvironmentObject var state: DemoState

    var body: some View {
        let fees = Fees(subtotal: basket.subtotal, account: state.account)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let r = basket.restaurant {
                    HStack(spacing: 12) {
                        GrubPhoto(name: r.photo, symbol: r.symbol, color: r.color, width: 56, height: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name).font(.title3.weight(.bold))
                            Label("Delivery in \(r.eta)", systemImage: "clock").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 16).padding(.top, 10)
                }
                Card {
                    ForEach(basket.lines, id: \.0.id) { item, q in
                        HStack(spacing: 12) {
                            GrubPhoto(name: itemPhoto[item.id], symbol: item.symbol, color: brand.primary, width: 48, height: 48, corner: 10)
                            Text("\(q)×").font(.body.weight(.bold)).foregroundStyle(brand.primary)
                            Text(item.name).lineLimit(2)
                            Spacer()
                            Text(gbp(item.price * Double(q))).font(.body.weight(.semibold))
                        }
                        .padding(.vertical, 6)
                    }
                    if basket.lines.isEmpty { Text("Your basket is empty").foregroundStyle(.secondary) }
                }
                Card {
                    Text("Price breakdown").font(.headline).padding(.bottom, 4)
                    FeeBreakdown(fees: fees)
                }
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Basket")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                NavigationLink(value: GrubRoute.checkout) {
                    Text("Go to checkout")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 56)
                        .foregroundStyle(.white)
                        .background(basket.count == 0 ? Color.gray.opacity(0.4) : brand.primary, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .disabled(basket.count == 0)
            }
        }
    }
}

struct CheckoutView: View {
    @Environment(\.brand) var brand
    @Environment(\.popToRoot) var popToRoot
    @EnvironmentObject var basket: Basket
    @EnvironmentObject var state: DemoState
    @State private var placed: GrubOrder?

    var body: some View {
        let fees = Fees(subtotal: basket.subtotal, account: state.account)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Card {
                    RowCell(icon: "mappin.circle.fill", title: "Delivery address", subtitle: "Flat 3, 12 Old Street, London EC1V 9HL", chevron: false)
                    Divider()
                    RowCell(icon: "clock.fill", title: "Standard delivery", subtitle: basket.restaurant?.eta ?? "20–35 min", chevron: false)
                    Divider()
                    RowCell(icon: "creditcard.fill", title: "Payment", subtitle: "Visa •••• 4242 (pretend card)", chevron: false)
                }
                .padding(.top, 12)
                Card {
                    Text("Order summary").font(.headline).padding(.bottom, 6)
                    ForEach(basket.lines, id: \.0.id) { item, q in
                        PriceLine(label: "\(q)× \(item.name)", value: gbp(item.price * Double(q)))
                    }
                    Divider().padding(.vertical, 6)
                    FeeBreakdown(fees: fees)
                }
                Text("By placing your order you agree that nothing here is real and no food will arrive.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 20)
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Checkout")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                PrimaryButton("Place order", disabled: basket.count == 0) { place(fees) }
                Text("Total \(gbp(fees.total))").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .fullScreenCover(item: $placed) { o in
            ConfirmationView(title: "Order placed!",
                             message: "\(o.restaurant) is preparing your order. Your rider will be with you in about 25 minutes.",
                             reference: o.id, amount: gbp(o.total), amountLabel: "Total charged") {
                placed = nil
                basket.clear()
                popToRoot()
            }
        }
    }

    func place(_ fees: Fees) {
        guard let r = basket.restaurant else { return }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        let o = GrubOrder(id: "GR-" + String(Int.random(in: 31000..<99999)), restaurant: r.name,
                          date: "Today, " + f.string(from: Date()), status: "Preparing",
                          lines: basket.lines.map { OrderLine(name: $0.0.name, qty: $0.1, price: $0.0.price) },
                          delivery: fees.delivery, service: fees.service, smallOrder: fees.smallOrder)
        state.encode("placedOrders", state.placedOrders + [o])
        placed = o
        EatMeLive.start(restaurant: r.name, items: o.lines.map { "\($0.qty)× \($0.name)" }.joined(separator: ", "),
                        total: gbp(fees.total))
    }
}

// MARK: - Orders + refund flow

struct OrdersList: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var body: some View {
        List {
            ForEach(state.allOrders) { o in
                NavigationLink(value: GrubRoute.order(o.id)) {
                    HStack(spacing: 14) {
                        GrubPhoto(name: restaurantNamed(o.restaurant)?.photo,
                                  symbol: restaurantNamed(o.restaurant)?.symbol ?? "bag.fill",
                                  color: restaurantNamed(o.restaurant)?.color ?? brand.primary, width: 64, height: 64)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(o.restaurant).font(.headline)
                            Text("\(o.date) · \(gbp(o.total))").font(.subheadline).foregroundStyle(.secondary)
                            Text(o.lines.map { "\($0.qty)× \($0.name)" }.joined(separator: ", "))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            if let ref = state["refund.\(o.id)"] {
                                Badge(text: "Refund requested · \(ref.split(separator: "|").last ?? "")", color: brand.primary)
                            } else {
                                Text(o.status).font(.subheadline.weight(.semibold))
                                    .foregroundStyle(o.status == "Delivered" ? .green : brand.accent)
                            }
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Orders")
    }
}

struct OrderDetail: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var orderID: String
    var body: some View {
        let o = (state.allOrders.first { $0.id == orderID } ?? seedOrders[0])
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                GrubPhoto(name: restaurantNamed(o.restaurant)?.photo, symbol: restaurantNamed(o.restaurant)?.symbol ?? "bag.fill",
                          color: restaurantNamed(o.restaurant)?.color ?? brand.primary, height: 140, corner: 16)
                    .padding(.horizontal, 16).padding(.top, 12)
                VStack(alignment: .leading, spacing: 6) {
                    Text(o.restaurant).font(.title2.weight(.bold))
                    Text("\(o.status) · \(o.date)").foregroundStyle(.secondary)
                    Text("Order \(o.id) · Rider: Dave (on a bike, allegedly)").font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                if let refund = state["refund.\(o.id)"] {
                    let parts = refund.split(separator: "|").map(String.init)
                    InfoBanner(icon: "checkmark.seal.fill", title: "Refund requested · \(parts.last ?? "")",
                               message: "\(parts.first ?? "") will be refunded to your Visa •••• 4242 within 3–5 working days.",
                               color: brand.primary)
                }
                Card {
                    Text("Your order").font(.headline).padding(.bottom, 6)
                    ForEach(o.lines, id: \.self) { l in
                        HStack(spacing: 10) {
                            GrubPhoto(name: photoForOrderLine(l.name), color: brand.primary, width: 40, height: 40, corner: 8)
                            PriceLine(label: "\(l.qty)× \(l.name)", value: gbp(l.price * Double(l.qty)))
                        }
                    }
                    Divider().padding(.vertical, 6)
                    PriceLine(label: "Subtotal", value: gbp(o.subtotal))
                    PriceLine(label: "Delivery fee", value: gbp(o.delivery))
                    PriceLine(label: "Service fee", value: gbp(o.service))
                    if o.smallOrder > 0 { PriceLine(label: "Small order fee", value: gbp(o.smallOrder)) }
                    Divider().padding(.vertical, 4)
                    PriceLine(label: "Total", value: gbp(o.total), bold: true)
                    PriceLine(label: "Paid with", value: "Visa •••• 4242")
                }
                Card(padding: 0) {
                    NavigationLink(value: GrubRoute.help(o.id)) {
                        RowCell(icon: "questionmark.circle.fill", title: "Get help", subtitle: "Missing items, wrong order, late delivery")
                    }.buttonStyle(.plain)
                    Divider()
                    RowCell(icon: "arrow.clockwise", title: "Reorder", subtitle: "Same again? We won't judge.", chevron: false)
                    Divider()
                    RowCell(icon: "doc.text", title: "View receipt", chevron: false)
                }
            }
            .padding(.bottom, 24)
        }
        .background(brand.background)
        .navigationTitle("Order details")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct GetHelpView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var orderID: String
    var body: some View {
        let o = (state.allOrders.first { $0.id == orderID } ?? seedOrders[0])
        List {
            Section {
                HStack(spacing: 12) {
                    GrubPhoto(name: restaurantNamed(o.restaurant)?.photo, symbol: restaurantNamed(o.restaurant)?.symbol ?? "bag.fill",
                              color: restaurantNamed(o.restaurant)?.color ?? brand.primary, width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(o.restaurant).font(.headline)
                        Text("Order \(o.id) · \(o.date) · \(gbp(o.total))").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            Section {
                NavigationLink(value: GrubRoute.missing(orderID)) {
                    RowCell(icon: "bag.badge.minus", title: "Missing item", subtitle: "Something wasn't in the bag", chevron: false)
                }
                RowCell(icon: "arrow.left.arrow.right", title: "Wrong item", subtitle: "You got someone else's dinner", chevron: false)
                RowCell(icon: "hand.thumbsdown", title: "Food quality", subtitle: "Cold, spilled or sad", chevron: false)
                RowCell(icon: "clock.badge.exclamationmark", title: "Order was late", chevron: false)
                RowCell(icon: "ellipsis.bubble", title: "Something else", chevron: false)
            } header: {
                Text("What went wrong with your order?").font(.headline).foregroundStyle(.primary).textCase(nil)
            }
        }
        .navigationTitle("Get help")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct MissingItemsView: View {
    @Environment(\.brand) var brand
    @Environment(\.popToRoot) var popToRoot
    @EnvironmentObject var state: DemoState
    var orderID: String
    @State private var picked: Set<String> = []
    @State private var note = ""
    @State private var done: (String, String)?

    var body: some View {
        let o = (state.allOrders.first { $0.id == orderID } ?? seedOrders[0])
        let amount = o.lines.filter { picked.contains($0.name) }.reduce(0) { $0 + $1.price * Double($1.qty) }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Which items were missing?").font(.title2.weight(.bold)).padding(.horizontal, 16).padding(.top, 12)
                Text("Select everything that didn't arrive. We'll refund the item price.")
                    .foregroundStyle(.secondary).padding(.horizontal, 16)
                InfoBanner(icon: "checkmark.shield.fill", title: "Refunds go back to your original payment",
                           message: "Order \(o.id) from \(o.restaurant). Most missing-item refunds are approved instantly.",
                           color: brand.primary)
                Card(padding: 0) {
                    ForEach(o.lines, id: \.self) { l in
                        let on = picked.contains(l.name)
                        Button {
                            if on { picked.remove(l.name) } else { picked.insert(l.name) }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: on ? "checkmark.square.fill" : "square")
                                    .font(.title2).foregroundStyle(on ? brand.primary : Color.secondary)
                                GrubPhoto(name: photoForOrderLine(l.name), color: brand.primary, width: 52, height: 52, corner: 10)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(l.name).font(.body.weight(.medium)).foregroundStyle(.primary)
                                    Text("\(l.qty)× · \(gbp(l.price * Double(l.qty)))").font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 10).padding(.horizontal, 16)
                            .frame(minHeight: 68)
                            .background(on ? brand.primary.opacity(0.07) : Color.clear)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider().padding(.leading, 16)
                    }
                }
                Text("Add a photo").font(.headline).padding(.horizontal, 16).padding(.top, 6)
                PhotoPlaceholder(label: "Add a photo of your order (optional)")
                Text("Anything else? (optional)").font(.headline).padding(.horizontal, 16).padding(.top, 6)
                TextBox(placeholder: "e.g. The Coca-Cola was not in the bag", text: $note)
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Missing item")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                if !picked.isEmpty {
                    Text("Refund amount: \(gbp(amount))").font(.subheadline.weight(.semibold))
                }
                PrimaryButton("Request refund", disabled: picked.isEmpty) {
                    let ref = "GR-" + String(Int.random(in: 40000..<49999))
                    state["refund.\(o.id)"] = "\(gbp(amount))|\(ref)"
                    done = (gbp(amount), ref)
                }
            }
        }
        .fullScreenCover(isPresented: Binding(get: { done != nil }, set: { if !$0 { done = nil } })) {
            ConfirmationView(title: "Refund requested",
                             message: "Sorry about that. \(done?.0 ?? "") will go back to your Visa •••• 4242 within 3–5 working days. \(grubMascot)",
                             reference: done?.1, amount: done?.0, amountLabel: "Refund amount") {
                done = nil
                popToRoot()
            }
        }
    }
}

// MARK: - Account + settings

struct GrubAccount: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "person.crop.circle.fill").font(.system(size: 54)).foregroundStyle(brand.primary)
                    VStack(alignment: .leading) {
                        Text("Tom E. Rowe").font(.title3.weight(.bold))
                        Text("Member since 2019 · \(state.account.rawValue) customer").foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 6)
            }
            Section {
                RowCell(icon: "creditcard", title: "Payment methods", subtitle: "Visa •••• 4242", chevron: false)
                RowCell(icon: "mappin.and.ellipse", title: "Saved addresses", subtitle: "Home · 12 Old Street", chevron: false)
                RowCell(icon: "star.circle", title: "\(grubBrand.name) Plus", subtitle: "Not subscribed", chevron: false)
                RowCell(icon: "questionmark.circle", title: "Help", chevron: false)
                NavigationLink(value: GrubRoute.settings) { RowCell(icon: "gearshape.fill", title: "Settings", chevron: false) }
            }
        }
        .navigationTitle("Account")
    }
}

struct GrubSettings: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        DemoSettingsView {
            Section {
                Picker("Account type", selection: Binding(get: { state.account.rawValue }, set: { state["accountType"] = $0 })) {
                    ForEach(AccountType.allCases, id: \.self) { Text($0.rawValue).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .frame(minHeight: 44)
                let f = Fees(subtotal: 20, account: state.account)
                Text("On a £20 order: delivery \(gbp(f.delivery)), service fee \(gbp(f.service)), total \(gbp(f.total)).")
                    .font(.footnote).foregroundStyle(.secondary)
            } header: {
                Text("Pricing experiment (demo)")
            } footer: {
                Text("Account type: New / Loyal / Lapsed. Loyal customers pay slightly higher fees. Totally fictional.")
            }
        }
    }
}


// MARK: - Live Activity: order tracker on the lock screen + Dynamic Island

import ActivityKit

enum EatMeLive {
    static var timer: Timer?
    static let steps = ["Order accepted", "Being prepared", "Rider on the way", "Delivered"]

    static func start(restaurant: String, items: String, total: String) {
        LiveActivities.endAll(EatMeActivityAttributes.self)
        let arrival = Date().addingTimeInterval(60 * 18)
        let activity = LiveActivities.start(EatMeActivityAttributes(restaurant: restaurant, items: items, total: total),
                                            .init(status: steps[0], step: 0, arrival: arrival))
        var step = 0
        timer?.invalidate()
        // Demo pacing: advance a stage every 25 s so the audience sees it move.
        timer = Timer.scheduledTimer(withTimeInterval: 25, repeats: true) { t in
            step += 1
            if step >= steps.count - 1 {
                LiveActivities.update(activity, .init(status: "Rider is 2 min away", step: 2, arrival: Date().addingTimeInterval(120)))
                t.invalidate(); return
            }
            LiveActivities.update(activity, .init(status: steps[step], step: step, arrival: arrival))
        }
    }
}
