// Lingbuy: a parody cross-border shopping app. Flash sales that never end, prices that depend on who you are.
import SwiftUI
import UIKit

let lingBrand = Brand(name: "Lingbuy", primary: Color(hex: 0xE0313A), accent: Color(hex: 0xFFB400),
                      background: Color(hex: 0xF5F3F3))
let lingGold = Color(hex: 0xB07800)
let lingDark = Color(hex: 0x1F1F24)

@main struct LingbuyApp: App {
    @StateObject var state = DemoState()
    @StateObject var cart = LingCart()
    var body: some Scene {
        WindowGroup {
            LingRoot()
                .environmentObject(state)
                .environmentObject(cart)
                .environment(\.brand, lingBrand)
                .tint(lingBrand.primary)
        }
    }
}

struct Product: Identifiable, Hashable {
    var id: String
    var name: String
    var price: Double
    var was: Double
    var image: String
    var sold: String
    var rating: Double
    var reviews: String
    var blurb: String
    var freeShip: Bool = false
}

let products: [Product] = [
    Product(id: "buds", name: "Wireless Earbuds Pro-ish, Noise Cancelling, 40h Battery", price: 24.99, was: 59.99, image: "earbuds",
            sold: "12k+ sold", rating: 4.6, reviews: "3,412", blurb: "Bluetooth 5.3. Cancels noise, and occasionally the left earbud.", freeShip: true),
    Product(id: "toaster", name: "Retro 2-Slice Toaster, 6 Browning Levels", price: 21.49, was: 49.00, image: "toaster",
            sold: "5k+ sold", rating: 4.3, reviews: "1,208", blurb: "Makes toast. Setting 6 makes charcoal. Crumb tray included."),
    Product(id: "led", name: "Smart LED Strip 5m, 16M Colours, App Control", price: 11.99, was: 29.99, image: "led-strip",
            sold: "30k+ sold", rating: 4.7, reviews: "9,870", blurb: "Turns any shelf into a gaming setup. Any shelf.", freeShip: true),
    Product(id: "case", name: "Slim Phone Case 2-Pack, Shockproof-ish", price: 6.49, was: 15.99, image: "phone-case",
            sold: "40k+ sold", rating: 4.5, reviews: "15,302", blurb: "Survives drops from a height of roughly one sofa."),
    Product(id: "robot", name: "Dancing Robot Toy with Lights & Sounds", price: 13.90, was: 34.00, image: "kids-toy",
            sold: "8k+ sold", rating: 4.4, reviews: "2,051", blurb: "Dances. Sings. Has no off switch that a child can't find."),
    Product(id: "brushes", name: "Silicone Pastry Brush Set, 5 Colours", price: 4.99, was: 12.99, image: "kitchen-gadget",
            sold: "20k+ sold", rating: 4.8, reviews: "6,733", blurb: "Heat-proof to 230°C. Bake-off-proof not guaranteed.", freeShip: true),
    Product(id: "backpack", name: "Camera Backpack 25L, Waterproof-ish", price: 29.90, was: 79.00, image: "backpack",
            sold: "2k+ sold", rating: 4.2, reviews: "612", blurb: "Fits a camera, three lenses and one regret."),
]

func lingProduct(_ id: String) -> Product { products.first { $0.id == id } ?? products[0] }
func lingOff(_ p: Product) -> Int { Int(((1 - p.price / p.was) * 100).rounded()) }

// MARK: - Personalised member pricing

enum LingAccount: String, CaseIterable { case new = "New", loyal = "Loyal", lapsed = "Lapsed" }

struct LingPricing {
    var account: LingAccount
    // Loyal members get the smallest "member discount" and the highest shipping. That's the joke.
    var plusRate: Double { switch account { case .new: return 0.10; case .loyal: return 0.03; case .lapsed: return 0.15 } }
    var shipping: Double { switch account { case .new: return 1.99; case .loyal: return 4.49; case .lapsed: return 2.99 } }
    func memberPrice(_ p: Double) -> Double { ((p * (1 - plusRate)) * 100).rounded() / 100 }
}

extension DemoState {
    var lingAccount: LingAccount { LingAccount(rawValue: self["accountType"] ?? "") ?? .loyal }
}

final class LingCart: ObservableObject {
    @Published var qty: [String: Int] = [:]
    var lines: [(Product, Int)] { products.compactMap { p in qty[p.id].map { (p, $0) } } }
    var count: Int { qty.values.reduce(0, +) }
    var subtotal: Double { lines.reduce(0) { $0 + $1.0.price * Double($1.1) } }
}

// MARK: - The in-transit order (the "Where's my order?" demo)

enum LingParcel {
    static let order = "LB-21877"
    static let carrier = "Big Package"
    static let tracking = "BP7734 2210 9GB"
    static let eta = "Tue 1 Dec"
    static let originalEta = "Thu 26 Nov"
    static let placed = "Fri 20 Nov"
    static let latest = "Parcel is having a little rest at our hub"
    static let latestDetail = "Big Package Midlands Hub, Daventry. It's had a long journey. We'll get it moving again soon."
    static let latestTime = "Today, Sat 28 Nov · 07:12"
    static let item = lingProduct("toaster")
    static let shipping = 4.49
    static let discount = 0.64
    static var total: Double { item.price + shipping - discount }
}

struct LingEvent: Hashable {
    var title: String
    var detail: String? = nil
    var time: String
    var done: Bool = true
    var warning: Bool = false
}

let lingEvents: [LingEvent] = [
    LingEvent(title: "Out for delivery", time: "Expected \(LingParcel.eta)", done: false),
    LingEvent(title: LingParcel.latest, detail: LingParcel.latestDetail, time: LingParcel.latestTime, warning: true),
    LingEvent(title: "Delivery date updated", detail: "Now expected \(LingParcel.eta) (originally \(LingParcel.originalEta)). Sorry about that.",
              time: "Fri 27 Nov · 22:40", warning: true),
    LingEvent(title: "Arrived at Big Package hub", detail: "Midlands Hub, Daventry", time: "Thu 26 Nov · 14:05"),
    LingEvent(title: "Cleared customs", detail: "London Heathrow, United Kingdom", time: "Wed 25 Nov · 09:30"),
    LingEvent(title: "Departed origin country", detail: "In flight to the UK", time: "Mon 23 Nov · 03:15"),
    LingEvent(title: "Handed to Big Package", detail: "Shenzhen international sorting centre", time: "Sun 22 Nov · 18:20"),
    LingEvent(title: "Order placed", detail: "Order \(LingParcel.order) · paid", time: "\(LingParcel.placed) · 21:02"),
]

// MARK: - Routing

enum LingRoute: Hashable { case product(String), checkout, orders, order, transit, tracking, support, returns, settings
    case category(String), ordersFilter(String), favourites }

final class LingNav: ObservableObject {
    @Published var home: [LingRoute] = []
    @Published var cart: [LingRoute] = []
    @Published var account: [LingRoute] = []
    @Published var tab = 0
}

struct LingRoot: View {
    @StateObject var nav = LingNav()
    @EnvironmentObject var cart: LingCart
    var body: some View {
        TabView(selection: $nav.tab) {
            NavigationStack(path: $nav.home) { LingHome().navigationDestination(for: LingRoute.self, destination: dest) }
                .environment(\.popToRoot, { nav.home = [] })
                .tabItem { Label("Home", systemImage: "house.fill") }.tag(0)
            NavigationStack(path: $nav.cart) { LingBasket().navigationDestination(for: LingRoute.self, destination: dest) }
                .environment(\.popToRoot, { nav.cart = [] })
                .tabItem { Label("Basket", systemImage: "cart.fill") }.tag(1)
                .badge(cart.count)
            NavigationStack(path: $nav.account) { LingAccountView().navigationDestination(for: LingRoute.self, destination: dest) }
                .environment(\.popToRoot, { nav.account = [.orders] })
                .tabItem { Label("Account", systemImage: "person.fill") }.tag(2)
        }
        .environmentObject(nav)
    }

    @ViewBuilder func dest(_ r: LingRoute) -> some View {
        switch r {
        case .product(let id): ProductView(p: lingProduct(id))
        case .checkout: LingCheckout()
        case .orders: LingOrders()
        case .order: LingOrderDetail()
        case .transit: LingTransitDetail()
        case .tracking: LingTracking()
        case .support: LingSupport()
        case .returns: ReturnView()
        case .settings: LingSettings()
        case .category(let c): LingCategoryView(category: c)
        case .ordersFilter(let f): LingOrders(initialFilter: f)
        case .favourites: LingCategoryView(category: "Favourites")
        }
    }
}

// MARK: - Small building blocks

/// A product photo that fills a fixed-aspect box without overflowing its cell or stealing taps.
struct LingPhoto: View {
    var name: String
    var aspect: CGFloat = 1
    var corner: CGFloat = 12
    var body: some View {
        Color(hex: 0xEDEBEB)
            .aspectRatio(aspect, contentMode: .fit)
            .overlay(Image(name).resizable().scaledToFill())
            .clipShape(RoundedRectangle(cornerRadius: corner))
            .contentShape(RoundedRectangle(cornerRadius: corner))
    }
}

struct LingThumb: View {
    var name: String
    var size: CGFloat = 72
    var body: some View {
        Image(name).resizable().scaledToFill()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

struct PlusTag: View {
    var price: Double
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "crown.fill").font(.system(size: 9, weight: .bold))
            Text("PLUS \(gbp(price))").font(.caption2.weight(.heavy))
        }
        .foregroundStyle(Color(hex: 0x5A3D00))
        .padding(.horizontal, 6).padding(.vertical, 3)
        .background(LinearGradient(colors: [Color(hex: 0xFFD66B), Color(hex: 0xFFB400)], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 4))
    }
}

struct LingSectionTitle: View {
    var title: String
    var trailing: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title3.weight(.heavy))
            Spacer()
            if let trailing {
                HStack(spacing: 2) { Text(trailing); Image(systemName: "chevron.right") }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
    }
}

/// 5-step progress strip: Ordered → Shipped → In transit → Out for delivery → Delivered.
struct LingProgress: View {
    var reached: Int = 2
    var dark = false
    let steps = ["Ordered", "Shipped", "In transit", "Out for\ndelivery", "Delivered"]
    var body: some View {
        let on: Color = dark ? .white : lingBrand.primary
        let off: Color = dark ? .white.opacity(0.35) : Color.gray.opacity(0.3)
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(0..<steps.count, id: \.self) { i in
                    Circle().fill(i <= reached ? on : off).frame(width: i == reached ? 14 : 10, height: i == reached ? 14 : 10)
                    if i < steps.count - 1 {
                        Rectangle().fill(i < reached ? on : off).frame(height: 3)
                    }
                }
            }
            HStack(alignment: .top, spacing: 0) {
                ForEach(0..<steps.count, id: \.self) { i in
                    Text(steps[i]).font(.caption2.weight(i == reached ? .bold : .regular))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(dark ? (i <= reached ? Color.white : Color.white.opacity(0.7))
                                              : (i <= reached ? Color.primary : Color.secondary))
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

/// Plain-words status block used on the order row, order detail and tracking screens.
struct LingEtaBlock: View {
    var big = false
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text("In transit").font((big ? Font.title3 : .subheadline).weight(.heavy)).foregroundStyle(lingBrand.primary)
                Text("DELAYED").font(.caption2.weight(.heavy)).foregroundStyle(.white)
                    .padding(.horizontal, 6).padding(.vertical, 2).background(Color.orange, in: Capsule())
            }
            Text("Estimated delivery \(LingParcel.eta)").font((big ? Font.title2 : .subheadline).weight(.bold))
            Text("Originally \(LingParcel.originalEta)").font(big ? .subheadline : .caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Home

struct Countdown: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let cal = Calendar.current
            let end = cal.date(byAdding: .hour, value: 1, to: cal.dateInterval(of: .hour, for: ctx.date)!.start)!
            let s = max(0, Int(end.timeIntervalSince(ctx.date)))
            HStack(spacing: 3) {
                Text(String(format: "%02d", s / 3600)).modifier(TimeBox())
                Text(":").bold()
                Text(String(format: "%02d", (s % 3600) / 60)).modifier(TimeBox())
                Text(":").bold()
                Text(String(format: "%02d", s % 60)).modifier(TimeBox())
            }
        }
    }
}

struct TimeBox: ViewModifier {
    func body(content: Content) -> some View {
        content.font(.subheadline.monospacedDigit().weight(.bold)).foregroundStyle(.white)
            .padding(.horizontal, 5).padding(.vertical, 3).background(.black, in: RoundedRectangle(cornerRadius: 5))
    }
}

struct LingHome: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    @State private var q = ""
    @State private var note: LingNote?
    @State private var showPlus = false
    let cats: [(String, String)] = [("Phones", "iphone"), ("Audio", "headphones"), ("Kitchen", "frying.pan.fill"),
                                    ("Lighting", "lightbulb.fill"), ("Toys", "teddybear.fill"), ("Bags", "bag.fill")]
    var body: some View {
        let pricing = LingPricing(account: state.lingAccount)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Header
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        HStack(spacing: 6) {
                            Image(systemName: "tag.fill")
                            Text("lingbuy").font(.system(size: 28, weight: .heavy, design: .rounded))
                        }
                        Spacer()
                        Button { note = LingNote(title: "Free returns*", message: "Free returns within 30 days on most items. *Terms, conditions and a 40-minute hold queue may apply.") } label: {
                            Text("Free returns*").font(.caption.weight(.bold)).padding(.horizontal, 8).padding(.vertical, 5)
                                .background(.white.opacity(0.2), in: Capsule())
                        }.buttonStyle(.plain)
                        NavigationLink(value: LingRoute.favourites) {
                            Image(systemName: "heart.fill").font(.system(size: 16, weight: .bold))
                                .frame(width: 36, height: 36).background(.white.opacity(0.2), in: Circle())
                        }.buttonStyle(.plain).accessibilityLabel("Favourites")
                    }
                    SearchField(placeholder: "Search Lingbuy", text: $q).foregroundStyle(.primary)
                    HStack(spacing: 14) {
                        Button { note = LingNote(title: "Fast-ish UK delivery", message: "Most orders arrive in 5–9 working days via Big Package. Some take the scenic route.") } label: {
                            Label("Fast-ish UK delivery", systemImage: "shippingbox.fill")
                        }.buttonStyle(.plain)
                        Button { note = LingNote(title: "Price promise*", message: "If you find it cheaper, we'll be very surprised. *Promise is emotional, not financial.") } label: {
                            Label("Price promise*", systemImage: "checkmark.shield.fill")
                        }.buttonStyle(.plain)
                    }
                    .font(.caption.weight(.semibold)).opacity(0.95)
                }
                .foregroundStyle(.white).padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16)
                .background(LinearGradient(colors: [brand.primary, Color(hex: 0xC4202A)], startPoint: .top, endPoint: .bottom))

                if !q.trimmingCharacters(in: .whitespaces).isEmpty {
                    LingSearchResults(query: q)
                }

                // Your order is on its way
                NavigationLink(value: LingRoute.transit) {
                    HStack(spacing: 12) {
                        LingThumb(name: LingParcel.item.image, size: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Your order is on its way").font(.subheadline.weight(.bold)).foregroundStyle(.primary)
                            Text("Delayed · Estimated delivery \(LingParcel.eta)").font(.subheadline).foregroundStyle(Color.orange)
                            Text("Order \(LingParcel.order) · \(LingParcel.carrier)").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
                    }
                    .padding(12)
                    .background(.white, in: RoundedRectangle(cornerRadius: 14))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12)

                // Categories
                HStack(spacing: 0) {
                    ForEach(cats, id: \.0) { c in
                        NavigationLink(value: LingRoute.category(c.0)) {
                            VStack(spacing: 6) {
                                Image(systemName: c.1).font(.system(size: 20, weight: .semibold)).foregroundStyle(brand.primary)
                                    .frame(width: 46, height: 46).background(brand.primary.opacity(0.1), in: Circle())
                                Text(c.0).font(.caption2.weight(.semibold)).lineLimit(1).foregroundStyle(.primary)
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 12)
                .background(.white, in: RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal, 12)

                // Hero banner
                NavigationLink(value: LingRoute.category("Mega Sale")) {
                ZStack(alignment: .bottomLeading) {
                    Color.black.frame(height: 150)
                        .overlay(Image("backpack").resizable().scaledToFill())
                        .overlay(LinearGradient(colors: [.black.opacity(0.75), .clear], startPoint: .leading, endPoint: .trailing))
                        .clipped()
                    VStack(alignment: .leading, spacing: 4) {
                        Text("MEGA SALE · UP TO 70% OFF").font(.caption.weight(.heavy)).foregroundStyle(brand.accent)
                        Text("Black Friday-ish Week").font(.title2.weight(.heavy)).foregroundStyle(.white)
                        Text("Ends Sunday. Again.").font(.subheadline).foregroundStyle(.white.opacity(0.85))
                    }
                    .padding(16)
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .contentShape(RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12)

                // Flash sale
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: "bolt.fill").foregroundStyle(brand.primary)
                        Text("Flash Sale").font(.title3.weight(.heavy))
                        Text("ends in").font(.subheadline).foregroundStyle(.secondary)
                        Countdown()
                        Spacer(minLength: 0)
                        NavigationLink(value: LingRoute.category("Flash Sale")) {
                            Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
                                .frame(width: 32, height: 32).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel("See all flash deals")
                    }
                    .padding(.horizontal, 16)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(products) { p in
                                NavigationLink(value: LingRoute.product(p.id)) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        ZStack(alignment: .topLeading) {
                                            LingThumb(name: p.image, size: 112)
                                            Badge(text: "-\(lingOff(p))%", color: brand.primary, filled: true).padding(5)
                                        }
                                        Text(gbp(p.price)).font(.headline.weight(.heavy)).foregroundStyle(brand.primary)
                                        Text(gbp(p.was)).font(.caption).strikethrough().foregroundStyle(.secondary)
                                        Text(p.sold).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                                    }
                                    .frame(width: 112, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.vertical, 12)
                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 12)

                // Plus banner
                HStack(spacing: 10) {
                    Image(systemName: "crown.fill").font(.title2).foregroundStyle(brand.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Lingbuy Plus member prices").font(.subheadline.weight(.bold)).foregroundStyle(.white)
                        Text("\(Int(pricing.plusRate * 100))% off for \(state.lingAccount.rawValue.lowercased()) members · shipping \(gbp(pricing.shipping))")
                            .font(.caption).foregroundStyle(.white.opacity(0.8))
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.white.opacity(0.6))
                }
                .padding(14)
                .background(lingDark, in: RoundedRectangle(cornerRadius: 14))
                .contentShape(Rectangle())
                .onTapGesture { showPlus = true }
                .accessibilityAddTraits(.isButton)
                .padding(.horizontal, 12)

                // Recommended grid
                NavigationLink(value: LingRoute.category("Recommended")) {
                    LingSectionTitle(title: "Recommended for you", trailing: "More").foregroundStyle(.primary).contentShape(Rectangle())
                }.buttonStyle(.plain)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(products.prefix(6)) { p in
                        NavigationLink(value: LingRoute.product(p.id)) {
                            VStack(alignment: .leading, spacing: 5) {
                                ZStack(alignment: .topLeading) {
                                    LingPhoto(name: p.image)
                                    Badge(text: "-\(lingOff(p))%", color: brand.primary, filled: true).padding(6)
                                }
                                Text(p.name).font(.subheadline).lineLimit(2).foregroundStyle(.primary)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, minHeight: 40, alignment: .topLeading)
                                HStack(alignment: .firstTextBaseline, spacing: 5) {
                                    Text(gbp(p.price)).font(.headline.weight(.heavy)).foregroundStyle(brand.primary)
                                    Text("was \(gbp(p.was))").font(.caption).strikethrough().foregroundStyle(.secondary)
                                }
                                PlusTag(price: pricing.memberPrice(p.price))
                                HStack(spacing: 4) {
                                    Image(systemName: "star.fill").font(.caption2).foregroundStyle(brand.accent)
                                    Text("\(String(format: "%.1f", p.rating)) · \(p.sold)").font(.caption).foregroundStyle(.secondary)
                                }
                                if p.freeShip {
                                    Text("Free shipping").font(.caption2.weight(.bold)).foregroundStyle(Color(hex: 0x1E8E3E))
                                }
                            }
                            .padding(8)
                            .frame(maxHeight: .infinity, alignment: .top)
                            .background(.white, in: RoundedRectangle(cornerRadius: 14))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .toolbar(.hidden, for: .navigationBar)
        .lingNote($note)
        .sheet(isPresented: $showPlus) { LingPlusSheet() }
    }
}

struct ProductView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var cart: LingCart
    @EnvironmentObject var state: DemoState
    var p: Product
    @State private var added = false
    @State private var note: LingNote?
    var body: some View {
        let pricing = LingPricing(account: state.lingAccount)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                LingPhoto(name: p.image, corner: 0)
                // Flash sale strip
                HStack(spacing: 6) {
                    Image(systemName: "bolt.fill")
                    Text("Flash sale").font(.subheadline.weight(.heavy))
                    Spacer()
                    Text("ends in").font(.caption.weight(.semibold))
                    Countdown()
                }
                .foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 8)
                .background(LinearGradient(colors: [brand.primary, Color(hex: 0xFF5A36)], startPoint: .leading, endPoint: .trailing))
                .padding(.top, -12)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(gbp(p.price)).font(.system(size: 34, weight: .heavy)).foregroundStyle(brand.primary)
                    Text("was \(gbp(p.was))").strikethrough().foregroundStyle(.secondary)
                    Badge(text: "-\(lingOff(p))%", color: brand.primary, filled: true)
                }
                .padding(.horizontal, 16)
                HStack {
                    Image(systemName: "crown.fill").foregroundStyle(brand.accent)
                    Text("Lingbuy Plus price \(gbp(pricing.memberPrice(p.price))) (\(Int(pricing.plusRate * 100))% member discount)")
                        .font(.subheadline.weight(.semibold))
                }
                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(brand.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 10)).padding(.horizontal, 16)
                Text(p.name).font(.title3.weight(.bold)).padding(.horizontal, 16)
                HStack(spacing: 4) {
                    ForEach(0..<5) { i in
                        Image(systemName: Double(i) + 0.5 <= p.rating ? "star.fill" : "star.leadinghalf.filled")
                            .font(.caption).foregroundStyle(brand.accent)
                    }
                    Text("\(String(format: "%.1f", p.rating)) (\(p.reviews) reviews) · \(p.sold)").font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                Text(p.blurb).padding(.horizontal, 16)
                Card(padding: 0) {
                    Button { note = LingNote(title: "Delivery", message: "Ships with Big Package standard. Arrives in 5–9 working days, tracked all the way (mostly).") } label: {
                        RowCell(icon: "shippingbox.fill", title: "Delivery",
                                subtitle: "\(p.freeShip ? "Free" : gbp(pricing.shipping)) · Arrives in 5–9 working days via Big Package", chevron: false)
                    }.buttonStyle(.plain)
                    Divider()
                    Button { note = LingNote(title: "Returns", message: "Free returns within 30 days of delivery. *Drop off at any Big Package ParcelNook.") } label: {
                        RowCell(icon: "arrow.uturn.left.circle.fill", title: "Returns", subtitle: "Free returns within 30 days*", chevron: false)
                    }.buttonStyle(.plain)
                    Divider()
                    NavigationLink(value: LingRoute.category("LingTech Official Store")) {
                        RowCell(icon: "storefront.fill", title: "Sold by LingTech Official Store", subtitle: "98% positive · ships from Shenzhen", chevron: false)
                    }.buttonStyle(.plain)
                }
            }
            .padding(.bottom, 20)
        }
        .background(Color.white)
        .navigationTitle("Product")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { state.setFlag("fav.\(p.id)", !state.flag("fav.\(p.id)")) } label: {
                    Image(systemName: state.flag("fav.\(p.id)") ? "heart.fill" : "heart")
                        .foregroundStyle(brand.primary).frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel(state.flag("fav.\(p.id)") ? "Remove from favourites" : "Add to favourites")
            }
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: "\(p.name) for \(gbp(p.price)) on Lingbuy (parody)") {
                    Image(systemName: "square.and.arrow.up").frame(minWidth: 44, minHeight: 44)
                }
            }
        }
        .lingNote($note)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                if added { Text("Added to basket ✓ · \(cart.count) in basket").font(.subheadline.weight(.semibold)).foregroundStyle(.green) }
                PrimaryButton("Add to basket") {
                    cart.qty[p.id, default: 0] += 1
                    added = true
                }
            }
        }
    }
}

// MARK: - Basket + checkout

struct LingTotals: View {
    @EnvironmentObject var cart: LingCart
    @EnvironmentObject var state: DemoState
    var body: some View {
        let pr = LingPricing(account: state.lingAccount)
        let discount = ((cart.subtotal * pr.plusRate) * 100).rounded() / 100
        VStack(spacing: 0) {
            PriceLine(label: "Items subtotal", value: gbp(cart.subtotal))
            PriceLine(label: "Shipping fee", value: gbp(pr.shipping), info: "Standard international-ish shipping")
            PriceLine(label: "Lingbuy Plus member discount", value: "-" + gbp(discount),
                      info: "\(Int(pr.plusRate * 100))% off for \(state.lingAccount.rawValue.lowercased()) members")
            Divider().padding(.vertical, 4)
            PriceLine(label: "Total", value: gbp(cart.subtotal + pr.shipping - discount), bold: true)
        }
    }
}

struct LingBasket: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var cart: LingCart
    @EnvironmentObject var nav: LingNav
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if cart.count == 0 {
                    VStack(spacing: 10) {
                        Image(systemName: "cart").font(.system(size: 60)).foregroundStyle(.secondary)
                        Text("Your basket is empty").font(.headline)
                        Text("Go to Home and grab a flash deal.").foregroundStyle(.secondary)
                        SecondaryButton("Start shopping") { nav.tab = 0 }.padding(.horizontal, 40).padding(.top, 8)
                    }
                    .padding(.top, 80)
                } else {
                    Card {
                        ForEach(cart.lines, id: \.0.id) { p, q in
                            HStack(spacing: 12) {
                                NavigationLink(value: LingRoute.product(p.id)) {
                                    HStack(spacing: 12) {
                                        LingThumb(name: p.image, size: 64)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(p.name).font(.subheadline).lineLimit(2).foregroundStyle(.primary).multilineTextAlignment(.leading)
                                            HStack(spacing: 6) {
                                                Text("\(q)× \(gbp(p.price))").font(.subheadline.weight(.bold)).foregroundStyle(brand.primary)
                                                Text(gbp(p.was)).font(.caption).strikethrough().foregroundStyle(.secondary)
                                            }
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                Button {
                                    cart.qty[p.id, default: 0] += 1
                                } label: { Image(systemName: "plus.circle").font(.title2).frame(width: 40, height: 44) }
                                    .accessibilityLabel("Add one")
                                Button {
                                    cart.qty[p.id] = q > 1 ? q - 1 : nil
                                } label: { Image(systemName: "minus.circle").font(.title2).frame(width: 44, height: 44) }
                                    .accessibilityLabel("Remove one")
                            }
                            .padding(.vertical, 6)
                        }
                    }
                    .padding(.top, 10)
                    Card { LingTotals() }
                }
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Basket")
        .safeAreaInset(edge: .bottom) {
            if cart.count > 0 {
                BottomBar {
                    NavigationLink(value: LingRoute.checkout) {
                        Text("Checkout").font(.headline).frame(maxWidth: .infinity, minHeight: 56)
                            .foregroundStyle(.white).background(brand.primary, in: RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}

struct LingCheckout: View {
    @Environment(\.brand) var brand
    @Environment(\.popToRoot) var popToRoot
    @EnvironmentObject var cart: LingCart
    @State private var ref: String?
    @State private var note: LingNote?
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Card(padding: 0) {
                    Button { note = LingNote(title: "Ship to", message: "Tom E. Rowe, 12 Old Street, London EC1V. This is your only saved address.") } label: {
                        RowCell(icon: "mappin.circle.fill", title: "Ship to", subtitle: "Tom E. Rowe, 12 Old Street, London EC1V", chevron: false)
                    }.buttonStyle(.plain)
                    Divider()
                    Button { note = LingNote(title: "Payment", message: "Visa •••• 4242 (pretend card). No real money moves in this demo.") } label: {
                        RowCell(icon: "creditcard.fill", title: "Payment", subtitle: "Visa •••• 4242 (pretend card)", chevron: false)
                    }.buttonStyle(.plain)
                    Divider()
                    Button { note = LingNote(title: "Delivery", message: "Big Package standard · 5–9 working days. It's the only option. It's always the only option.") } label: {
                        RowCell(icon: "shippingbox.fill", title: "Delivery", subtitle: "Big Package standard · 5–9 working days", chevron: false)
                    }.buttonStyle(.plain)
                }
                .padding(.top, 10)
                Card {
                    ForEach(cart.lines, id: \.0.id) { p, q in
                        HStack(spacing: 10) {
                            LingThumb(name: p.image, size: 44)
                            Text(p.name).font(.subheadline).lineLimit(1)
                            Spacer()
                            Text("\(q)×").font(.subheadline.weight(.semibold))
                        }
                        .padding(.vertical, 4)
                    }
                }
                Card { LingTotals() }
            }
        }
        .background(brand.background)
        .navigationTitle("Checkout")
        .navigationBarTitleDisplayMode(.inline)
        .lingNote($note)
        .safeAreaInset(edge: .bottom) {
            BottomBar { PrimaryButton("Place order") { ref = "LB-" + String(Int.random(in: 60000..<99999)) } }
        }
        .fullScreenCover(isPresented: Binding(get: { ref != nil }, set: { if !$0 { ref = nil } })) {
            ConfirmationView(title: "Order placed!", message: "Your items will arrive in 5–9 working days. Probably in one box. Maybe four.",
                             reference: ref) {
                ref = nil
                cart.qty = [:]
                popToRoot()
            }
        }
    }
}

// MARK: - Account, orders, tracking, returns

struct LingAccountView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    @State private var showCoupons = false
    @State private var showPlus = false
    @State private var showReview = false
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    Image(systemName: "person.crop.circle.fill").font(.system(size: 56)).foregroundStyle(.white)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Tom E. Rowe").font(.title3.weight(.bold)).foregroundStyle(.white)
                        HStack(spacing: 4) {
                            Image(systemName: "crown.fill").font(.caption)
                            Text("Lingbuy Plus · \(state.lingAccount.rawValue) member").font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(brand.accent)
                    }
                    Spacer()
                }
                .padding(18)
                .background(LinearGradient(colors: [brand.primary, Color(hex: 0x9E1820)], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 18))
                .padding(.horizontal, 16).padding(.top, 8)

                // Orders summary
                VStack(spacing: 0) {
                    NavigationLink(value: LingRoute.orders) {
                        RowCell(icon: "shippingbox.fill", title: "My orders", subtitle: "Track, return or refund", trailing: "3")
                    }
                    .buttonStyle(.plain)
                    Divider().padding(.horizontal, 16)
                    HStack(spacing: 0) {
                        statLink("creditcard", "Unpaid", nil)
                        statLink("archivebox", "To ship", nil)
                        statLink("truck.box", "Shipped", "1")
                        Button { showReview = true } label: { stat("star.bubble", "To review", state.flag("ling.reviewed") ? nil : "2") }
                            .buttonStyle(.plain)
                        statLink("arrow.uturn.left", "Returns", state["return.ref"] == nil ? nil : "1")
                    }
                    .padding(.vertical, 12)
                }
                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 16)

                Card(padding: 0) {
                    Button { showCoupons = true } label: {
                        RowCell(icon: "ticket.fill", title: "Coupons", subtitle: "3 available · all expire tonight", chevron: false)
                    }.buttonStyle(.plain)
                    Divider()
                    Button { showPlus = true } label: {
                        RowCell(icon: "crown.fill", iconColor: lingGold, title: "Lingbuy Plus", subtitle: "Member since 2023", chevron: false)
                    }.buttonStyle(.plain)
                    Divider()
                    NavigationLink(value: LingRoute.favourites) {
                        RowCell(icon: "heart.fill", title: "Favourites", subtitle: "Items you've hearted")
                    }.buttonStyle(.plain)
                    Divider()
                    NavigationLink(value: LingRoute.support) {
                        RowCell(icon: "message.fill", title: "Customer service", subtitle: "Chat with Ling, our assistant")
                    }.buttonStyle(.plain)
                    Divider()
                    NavigationLink(value: LingRoute.settings) { RowCell(icon: "gearshape.fill", title: "Settings") }.buttonStyle(.plain)
                }
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Account")
        .sheet(isPresented: $showCoupons) { LingCouponsSheet() }
        .sheet(isPresented: $showPlus) { LingPlusSheet() }
        .sheet(isPresented: $showReview) { LingReviewSheet() }
    }

    func statLink(_ icon: String, _ label: String, _ badge: String?) -> some View {
        NavigationLink(value: LingRoute.ordersFilter(label)) { stat(icon, label, badge).contentShape(Rectangle()) }
            .buttonStyle(.plain)
    }

    func stat(_ icon: String, _ label: String, _ badge: String?) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 20)).foregroundStyle(.primary)
                .overlay(alignment: .topTrailing) {
                    if let badge {
                        Text(badge).font(.caption2.weight(.bold)).foregroundStyle(.white)
                            .frame(minWidth: 16, minHeight: 16).background(lingBrand.primary, in: Circle()).offset(x: 10, y: -8)
                    }
                }
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct LingOrders: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    @State private var filter: String
    init(initialFilter: String = "All") { _filter = State(initialValue: initialFilter) }
    func shows(_ status: String) -> Bool { filter == "All" || filter == status }
    var body: some View {
        let earbudsStatus = state["return.ref"] == nil ? "Delivered" : "Returns"
        ScrollView {
            VStack(spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(["All", "Unpaid", "To ship", "Shipped", "Delivered", "Returns"], id: \.self) { f in
                            Button { filter = f } label: {
                                Text(f).font(.subheadline.weight(.semibold))
                                    .foregroundStyle(f == filter ? Color.white : Color.primary)
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .background(f == filter ? brand.primary : Color.white, in: Capsule())
                                    .frame(minHeight: 44)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.top, 8)

                if !shows("Shipped") && !shows(earbudsStatus) && !shows("Delivered") {
                    VStack(spacing: 8) {
                        Image(systemName: "tray").font(.system(size: 44)).foregroundStyle(.secondary)
                        Text("No orders here").font(.headline)
                        Text("Nothing is \(filter.lowercased()) right now.").font(.subheadline).foregroundStyle(.secondary)
                        Button("Show all orders") { filter = "All" }.font(.subheadline.weight(.bold)).frame(minHeight: 44)
                    }
                    .frame(maxWidth: .infinity).padding(.top, 50)
                }

                // 1. Most recent: in transit, delayed
                if shows("Shipped") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Order \(LingParcel.order) · Placed \(LingParcel.placed)").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text("Shipped").font(.caption.weight(.bold)).foregroundStyle(brand.primary)
                    }
                    NavigationLink(value: LingRoute.transit) {
                        HStack(alignment: .top, spacing: 12) {
                            LingThumb(name: LingParcel.item.image, size: 76)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Retro 2-Slice Toaster").font(.headline).foregroundStyle(.primary)
                                LingEtaBlock()
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary).padding(.top, 4)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    NavigationLink(value: LingRoute.tracking) {
                        HStack(spacing: 8) {
                            Image(systemName: "moon.zzz.fill").foregroundStyle(Color.orange)
                            Text(LingParcel.latest).font(.subheadline).lineLimit(2).foregroundStyle(.primary)
                            Spacer(minLength: 0)
                        }
                        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    HStack {
                        Text("Total \(gbp(LingParcel.total))").font(.subheadline.weight(.semibold))
                        Spacer()
                        NavigationLink(value: LingRoute.tracking) {
                            Text("Track package").font(.subheadline.weight(.bold)).foregroundStyle(.white)
                                .padding(.horizontal, 18).frame(minHeight: 44)
                                .background(brand.primary, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(14)
                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 16)
                }

                // 2. Earbuds: delivered (return flow)
                if shows(earbudsStatus) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Order LB-20931 · Placed Mon 16 Nov").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text(state["return.ref"] == nil ? "Delivered" : "Return requested").font(.caption.weight(.bold))
                            .foregroundStyle(state["return.ref"] == nil ? Color.green : brand.primary)
                    }
                    NavigationLink(value: LingRoute.order) {
                        HStack(alignment: .top, spacing: 12) {
                            LingThumb(name: "earbuds", size: 76)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Wireless earbuds").font(.headline).foregroundStyle(.primary)
                                Text("Order LB-20931 · £24.99").font(.subheadline).foregroundStyle(.secondary)
                                Text(state["return.ref"].map { "Return requested · \($0)" } ?? "Delivered Mon 23 Nov")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(state["return.ref"] == nil ? Color.green : brand.primary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary).padding(.top, 4)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)
                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 16)
                }

                // 3. LED strip: delivered (opens the product to buy again)
                if shows("Delivered") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Order LB-19544 · Placed Sat 24 Oct").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text("Delivered").font(.caption.weight(.bold)).foregroundStyle(.green)
                    }
                    NavigationLink(value: LingRoute.product("led")) {
                    HStack(alignment: .top, spacing: 12) {
                        LingThumb(name: "led-strip", size: 76)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Smart LED Strip 5m").font(.headline).foregroundStyle(.primary)
                            Text("Order LB-19544 · £11.99").font(.subheadline).foregroundStyle(.secondary)
                            Text("Delivered 3 Nov").font(.subheadline.weight(.semibold)).foregroundStyle(.green)
                        }
                        Spacer(minLength: 0)
                        Text("Buy again").font(.caption.weight(.bold)).foregroundStyle(brand.primary)
                            .padding(.horizontal, 10).padding(.vertical, 6).overlay(Capsule().stroke(brand.primary))
                    }
                    .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)
                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 16)
                }
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("My orders")
    }
}

/// Order detail for the delayed, in-transit toaster.
struct LingTransitDetail: View {
    @Environment(\.brand) var brand
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Status hero
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "truck.box.fill").font(.title2)
                        Text("In transit · Delayed").font(.title3.weight(.heavy))
                    }
                    Text("Estimated delivery \(LingParcel.eta)").font(.title2.weight(.heavy))
                    Text("Originally \(LingParcel.originalEta). Shipped with \(LingParcel.carrier).").font(.subheadline).opacity(0.9)
                    LingProgress(reached: 2, dark: true).padding(.top, 4)
                }
                .foregroundStyle(.white)
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [brand.primary, Color(hex: 0x9E1820)], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 18))
                .padding(.horizontal, 16).padding(.top, 8)

                // Latest update, links to tracking
                NavigationLink(value: LingRoute.tracking) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "moon.zzz.fill").font(.title3).foregroundStyle(Color.orange)
                                .frame(width: 40, height: 40).background(Color.orange.opacity(0.12), in: Circle())
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Latest update").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                Text(LingParcel.latest).font(.body.weight(.bold)).foregroundStyle(.primary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(LingParcel.latestTime).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        HStack {
                            Text("\(LingParcel.carrier) · \(LingParcel.tracking)").font(.subheadline).foregroundStyle(.secondary)
                            Spacer()
                            Text("Track package").font(.subheadline.weight(.bold)).foregroundStyle(.white)
                                .padding(.horizontal, 16).frame(minHeight: 44).background(brand.primary, in: Capsule())
                        }
                    }
                    .padding(14)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal, 16)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                // Item
                Card {
                    NavigationLink(value: LingRoute.product(LingParcel.item.id)) {
                    HStack(spacing: 12) {
                        LingThumb(name: LingParcel.item.image, size: 72)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(LingParcel.item.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                            Text("Qty 1 · Colour: Cream").font(.caption).foregroundStyle(.secondary)
                            HStack(spacing: 6) {
                                Text(gbp(LingParcel.item.price)).font(.subheadline.weight(.bold)).foregroundStyle(brand.primary)
                                Text(gbp(LingParcel.item.was)).font(.caption).strikethrough().foregroundStyle(.secondary)
                            }
                        }
                        .foregroundStyle(.primary)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Divider().padding(.vertical, 10)
                    PriceLine(label: "Item", value: gbp(LingParcel.item.price))
                    PriceLine(label: "Shipping fee", value: gbp(LingParcel.shipping))
                    PriceLine(label: "Lingbuy Plus member discount", value: "-" + gbp(LingParcel.discount))
                    Divider().padding(.vertical, 4)
                    PriceLine(label: "Total paid", value: gbp(LingParcel.total), bold: true)
                    PriceLine(label: "Order number", value: LingParcel.order)
                    PriceLine(label: "Placed", value: LingParcel.placed)
                }

                Card(padding: 0) {
                    RowCell(icon: "mappin.circle.fill", title: "Delivering to", subtitle: "Tom E. Rowe, 12 Old Street, London EC1V", chevron: false)
                    Divider()
                    NavigationLink(value: LingRoute.support) {
                        RowCell(icon: "message.fill", title: "Contact support", subtitle: "Ask about this delay")
                    }.buttonStyle(.plain)
                }
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Order details")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct LingTracking: View {
    @Environment(\.brand) var brand
    @State private var copied = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Carrier + number
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        Image(systemName: "shippingbox.fill").font(.title2).foregroundStyle(.white)
                            .frame(width: 48, height: 48).background(Color(hex: 0x5B2A86), in: RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Carrier").font(.caption).foregroundStyle(.secondary)
                            Text(LingParcel.carrier).font(.headline)
                        }
                        Spacer()
                    }
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tracking number").font(.caption).foregroundStyle(.secondary)
                            Text(LingParcel.tracking).font(.body.monospaced().weight(.semibold))
                        }
                        Spacer()
                        Button {
                            UIPasteboard.general.string = LingParcel.tracking
                            copied = true
                        } label: {
                            Text(copied ? "Copied" : "Copy").font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14).frame(minHeight: 36)
                                .overlay(Capsule().stroke(Color.gray.opacity(0.4)))
                        }
                        .buttonStyle(.plain)
                    }
                    Divider()
                    LingEtaBlock(big: true)
                    LingProgress(reached: 2).padding(.top, 4)
                }
                .padding(16)
                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 16).padding(.top, 8)

                // Latest event
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "moon.zzz.fill").font(.title3).foregroundStyle(Color.orange)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(LingParcel.latest).font(.headline).fixedSize(horizontal: false, vertical: true)
                        Text(LingParcel.latestDetail).font(.subheadline).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(LingParcel.latestTime).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.orange.opacity(0.35)))
                .padding(.horizontal, 16)

                // History
                VStack(alignment: .leading, spacing: 12) {
                    Text("Tracking history").font(.title3.weight(.heavy))
                    LingTimeline(events: lingEvents)
                }
                .padding(16)
                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 16)

                Text("Order \(LingParcel.order) · Retro 2-Slice Toaster · \(gbp(LingParcel.total))")
                    .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 20)
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Track package")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                NavigationLink(value: LingRoute.support) {
                    Label("Contact support", systemImage: "message.fill").font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .foregroundStyle(.white).background(brand.primary, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct LingTimeline: View {
    var events: [LingEvent]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(events.enumerated()), id: \.offset) { i, e in
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 0) {
                        Circle()
                            .fill(e.warning ? Color.orange : (e.done ? lingBrand.primary : Color.gray.opacity(0.35)))
                            .frame(width: 14, height: 14)
                            .overlay(Circle().stroke(Color.white, lineWidth: 2))
                            .padding(.top, 3)
                        if i < events.count - 1 {
                            Rectangle().fill(Color.gray.opacity(0.25)).frame(width: 2).frame(maxHeight: .infinity)
                        }
                    }
                    .frame(width: 14)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(e.title).font(.body.weight(e.warning && i == 1 ? .bold : .medium))
                            .foregroundStyle(e.done ? Color.primary : Color.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let d = e.detail {
                            Text(d).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        Text(e.time).font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 16)
                    Spacer(minLength: 0)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct LingSupport: View {
    var body: some View {
        ChatView(key: "chat.ling.support", title: "Customer service", subtitle: "Ling · virtual assistant", seed: [
            ChatMessage(text: "Hi Tom, I'm Ling, your Lingbuy assistant.", mine: false, time: "Today 09:14"),
            ChatMessage(text: "I can see order \(LingParcel.order) (Retro 2-Slice Toaster) is with \(LingParcel.carrier). Latest update: \"\(LingParcel.latest)\". Estimated delivery is now \(LingParcel.eta), originally \(LingParcel.originalEta).",
                        mine: false, time: "Today 09:14"),
            ChatMessage(text: "How can I help with this order?", mine: false, time: "Today 09:14"),
        ], header: AnyView(
            HStack(spacing: 10) {
                LingThumb(name: LingParcel.item.image, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Order \(LingParcel.order)").font(.subheadline.weight(.semibold))
                    Text("In transit · Delayed · Est. \(LingParcel.eta)").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(.white)
            .overlay(alignment: .bottom) { Divider() }
        ))
    }
}

struct LingOrderDetail: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                NavigationLink(value: LingRoute.product("buds")) {
                HStack(spacing: 14) {
                    LingThumb(name: "earbuds", size: 88)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Wireless earbuds").font(.title3.weight(.bold)).foregroundStyle(.primary)
                        Text("Wireless Earbuds Pro-ish, Noise Cancelling").font(.subheadline).foregroundStyle(.secondary)
                        Text("Delivered · Mon 23 Nov").font(.subheadline.weight(.semibold)).foregroundStyle(.green)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16).padding(.top, 12)
                if let ref = state["return.ref"] {
                    InfoBanner(icon: "checkmark.seal.fill", title: "Return requested · \(ref)",
                               message: "Drop the parcel at any Big Package ParcelNook within 14 days. Refund of £24.99 after we receive it.",
                               color: brand.primary)
                }
                Card {
                    PriceLine(label: "Item", value: gbp(24.99))
                    PriceLine(label: "Shipping fee", value: gbp(4.49))
                    PriceLine(label: "Lingbuy Plus member discount", value: "-" + gbp(0.75))
                    Divider().padding(.vertical, 4)
                    PriceLine(label: "Total paid", value: gbp(28.73), bold: true)
                    PriceLine(label: "Order number", value: "LB-20931")
                }
                Card(padding: 0) {
                    NavigationLink(value: LingRoute.returns) {
                        RowCell(icon: "arrow.uturn.left.circle.fill", title: "Return or refund", subtitle: "Within 30 days of delivery")
                    }.buttonStyle(.plain)
                    Divider()
                    NavigationLink(value: LingRoute.support) {
                        RowCell(icon: "message.fill", title: "Contact customer service")
                    }.buttonStyle(.plain)
                }
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Order details")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ReturnView: View {
    @Environment(\.brand) var brand
    @Environment(\.popToRoot) var popToRoot
    @EnvironmentObject var state: DemoState
    @State private var reason: String?
    @State private var kind = "Refund"
    @State private var details = ""
    @State private var done = false
    let reasons = ["Item not as described", "Item is faulty or damaged", "Wrong item received", "Changed my mind", "Arrived too late"]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    LingThumb(name: "earbuds", size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Wireless earbuds").font(.subheadline.weight(.semibold))
                        Text("Order LB-20931 · £24.99").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16).padding(.top, 12)
                Text("What would you like?").font(.headline).padding(.horizontal, 16).padding(.top, 4)
                Card(padding: 0) {
                    ChoiceRow(title: "Refund", subtitle: "Return the item, get £24.99 back", selected: kind == "Refund") { kind = "Refund" }
                    Divider().padding(.leading, 56)
                    ChoiceRow(title: "Replacement", subtitle: "Same item, hopefully working this time", selected: kind == "Replacement") { kind = "Replacement" }
                }
                Text("Why are you returning it?").font(.headline).padding(.horizontal, 16).padding(.top, 6)
                Card(padding: 0) {
                    ForEach(reasons, id: \.self) { r in
                        ChoiceRow(title: r, selected: reason == r) { reason = r }
                        Divider().padding(.leading, 56)
                    }
                }
                Text("Details (optional)").font(.headline).padding(.horizontal, 16).padding(.top, 6)
                TextBox(placeholder: "e.g. Advertised 40h battery, lasts 40 minutes.", text: $details)
                PhotoPlaceholder()
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Return or refund")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                PrimaryButton("Submit request", disabled: reason == nil) {
                    state["return.ref"] = state.ref("return", prefix: "LB-", digits: 5)
                    done = true
                }
            }
        }
        .fullScreenCover(isPresented: $done) {
            ConfirmationView(title: "Request submitted",
                             message: "\(kind) request for Wireless earbuds received. Drop it at any Big Package ParcelNook within 14 days.",
                             reference: state["return.ref"], amount: kind == "Refund" ? gbp(24.99) : nil, amountLabel: "Refund amount") {
                done = false
                popToRoot()
            }
        }
    }
}

struct LingSettings: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        DemoSettingsView {
            Section {
                Picker("Account type", selection: Binding(get: { state.lingAccount.rawValue }, set: { state["accountType"] = $0 })) {
                    ForEach(LingAccount.allCases, id: \.self) { Text($0.rawValue).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .frame(minHeight: 44)
                let pr = LingPricing(account: state.lingAccount)
                Text("Member discount \(Int(pr.plusRate * 100))%, shipping \(gbp(pr.shipping)). Earbuds member price \(gbp(pr.memberPrice(24.99))).")
                    .font(.footnote).foregroundStyle(.secondary)
            } header: {
                Text("Pricing experiment (demo)")
            } footer: {
                Text("Account type: New / Loyal / Lapsed. Loyal members get the smallest discount. Totally fictional.")
            }
        }
    }
}

// MARK: - Small info popups, browse lists and sheets (so nothing tappable is dead)

struct LingNote: Identifiable {
    var id: String { title + message }
    var title: String
    var message: String
}

extension View {
    func lingNote(_ note: Binding<LingNote?>) -> some View {
        alert(note.wrappedValue?.title ?? "", isPresented: Binding(get: { note.wrappedValue != nil }, set: { if !$0 { note.wrappedValue = nil } })) {
            Button("OK", role: .cancel) { note.wrappedValue = nil }
        } message: {
            Text(note.wrappedValue?.message ?? "")
        }
    }
}

func lingCategoryProducts(_ c: String, favs: (String) -> Bool = { _ in false }) -> [Product] {
    switch c {
    case "Phones": return products.filter { ["case", "buds"].contains($0.id) }
    case "Audio": return products.filter { $0.id == "buds" }
    case "Kitchen": return products.filter { ["toaster", "brushes"].contains($0.id) }
    case "Lighting": return products.filter { $0.id == "led" }
    case "Toys": return products.filter { $0.id == "robot" }
    case "Bags": return products.filter { $0.id == "backpack" }
    case "Mega Sale": return products.sorted { lingOff($0) > lingOff($1) }
    case "Favourites": return products.filter { favs($0.id) }
    default: return products
    }
}

func lingMatches(_ p: Product, _ q: String) -> Bool {
    let t = q.trimmingCharacters(in: .whitespaces).lowercased()
    return t.isEmpty || p.name.lowercased().contains(t) || p.blurb.lowercased().contains(t) || p.id.contains(t)
}

/// One product row used by search results and browse lists.
struct LingProductRow: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var p: Product
    var body: some View {
        HStack(spacing: 12) {
            NavigationLink(value: LingRoute.product(p.id)) {
                HStack(spacing: 12) {
                    LingThumb(name: p.image, size: 76)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(p.name).font(.subheadline).lineLimit(2).foregroundStyle(.primary).multilineTextAlignment(.leading)
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(gbp(p.price)).font(.headline.weight(.heavy)).foregroundStyle(brand.primary)
                            Text(gbp(p.was)).font(.caption).strikethrough().foregroundStyle(.secondary)
                            Badge(text: "-\(lingOff(p))%", color: brand.primary)
                        }
                        Text("\(String(format: "%.1f", p.rating))★ · \(p.sold)\(p.freeShip ? " · Free shipping" : "")")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { state.setFlag("fav.\(p.id)", !state.flag("fav.\(p.id)")) } label: {
                Image(systemName: state.flag("fav.\(p.id)") ? "heart.fill" : "heart").font(.title3)
                    .foregroundStyle(brand.primary).frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(state.flag("fav.\(p.id)") ? "Remove from favourites" : "Add to favourites")
        }
        .padding(10)
        .background(.white, in: RoundedRectangle(cornerRadius: 14))
    }
}

struct LingSearchResults: View {
    var query: String
    var body: some View {
        let hits = products.filter { lingMatches($0, query) }
        VStack(alignment: .leading, spacing: 8) {
            Text(hits.isEmpty ? "No results for \"\(query)\"" : "\(hits.count) result\(hits.count == 1 ? "" : "s") for \"\(query)\"")
                .font(.subheadline.weight(.bold)).padding(.horizontal, 4)
            if hits.isEmpty {
                Text("Try earbuds, toaster, LED, case, robot, brush or backpack.").font(.caption).foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            ForEach(hits) { LingProductRow(p: $0) }
        }
        .padding(.horizontal, 12)
    }
}

struct LingCategoryView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var category: String
    @State private var q = ""
    @State private var sort = "Best match"
    @State private var freeOnly = false
    var body: some View {
        var list = lingCategoryProducts(category, favs: { state.flag("fav.\($0)") }).filter { lingMatches($0, q) }
        if freeOnly { list = list.filter { $0.freeShip } }
        switch sort {
        case "Price: low": list.sort { $0.price < $1.price }
        case "Top rated": list.sort { $0.rating > $1.rating }
        default: break
        }
        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                SearchField(placeholder: "Search \(category)", text: $q).padding(.horizontal, 12).padding(.top, 8)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(["Best match", "Price: low", "Top rated"], id: \.self) { s in
                            pill(s, on: sort == s) { sort = s }
                        }
                        pill("Free shipping", on: freeOnly) { freeOnly.toggle() }
                    }
                    .padding(.horizontal, 12)
                }
                if list.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: category == "Favourites" ? "heart" : "magnifyingglass").font(.system(size: 44)).foregroundStyle(.secondary)
                        Text(category == "Favourites" && q.isEmpty && !freeOnly ? "No favourites yet" : "Nothing matches").font(.headline)
                        Text(category == "Favourites" ? "Tap the heart on any product to save it here." : "Try clearing the search or filters.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity).padding(.top, 50)
                }
                ForEach(list) { LingProductRow(p: $0).padding(.horizontal, 12) }
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle(category)
        .navigationBarTitleDisplayMode(.inline)
    }

    func pill(_ t: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(.subheadline.weight(.semibold))
                .foregroundStyle(on ? Color.white : Color.primary)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(on ? brand.primary : Color.white, in: Capsule())
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }
}

struct LingPlusSheet: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var body: some View {
        let pr = LingPricing(account: state.lingAccount)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Image(systemName: "crown.fill").font(.largeTitle).foregroundStyle(brand.accent)
                        VStack(alignment: .leading) {
                            Text("Lingbuy Plus").font(.title2.weight(.heavy))
                            Text("\(state.lingAccount.rawValue) member · since 2023").foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 16).padding(.top, 8)
                    Card {
                        PriceLine(label: "Your member discount", value: "\(Int(pr.plusRate * 100))%")
                        PriceLine(label: "Your shipping fee", value: gbp(pr.shipping))
                        PriceLine(label: "Membership", value: "£0.00 (for now)")
                    }
                    InfoBanner(icon: "lightbulb.fill", title: "Loyalty pays*",
                               message: "*Loyal members get the smallest discount. New and lapsed members get more. That's personalised pricing!",
                               color: lingGold)
                    Toggle("Plus deal notifications", isOn: Binding(get: { state.flag("ling.plusAlerts") }, set: { state.setFlag("ling.plusAlerts", $0) }))
                        .padding(.horizontal, 20).frame(minHeight: 44)
                }
                .padding(.bottom, 20)
            }
            .background(lingBrand.background)
            .navigationTitle("Lingbuy Plus")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct LingCouponsSheet: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    let coupons = [("coupon.5off", "£5 off £60+", "Spend £60 on a single toaster"),
                   ("coupon.ship", "Free shipping", "On orders that arrive eventually"),
                   ("coupon.10pc", "10% off kitchen", "Max saving £0.50")]
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(coupons, id: \.0) { c in
                        HStack(spacing: 12) {
                            Image(systemName: "ticket.fill").font(.title2).foregroundStyle(brand.primary)
                                .frame(width: 48, height: 48).background(brand.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.1).font(.headline)
                                Text(c.2).font(.caption).foregroundStyle(.secondary)
                                Text("Expires tonight 23:59").font(.caption2.weight(.bold)).foregroundStyle(Color.orange)
                            }
                            Spacer()
                            Button(state.flag(c.0) ? "Claimed" : "Claim") { state.setFlag(c.0, !state.flag(c.0)) }
                                .font(.subheadline.weight(.bold)).foregroundStyle(state.flag(c.0) ? Color.green : .white)
                                .padding(.horizontal, 14).frame(minHeight: 40)
                                .background(state.flag(c.0) ? Color.green.opacity(0.12) : brand.primary, in: Capsule())
                                .buttonStyle(.plain)
                        }
                        .padding(12)
                        .background(.white, in: RoundedRectangle(cornerRadius: 14))
                    }
                }
                .padding(16)
            }
            .background(lingBrand.background)
            .navigationTitle("Coupons")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct LingReviewSheet: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var state: DemoState
    @State private var stars = 0
    @State private var text = ""
    @State private var sent = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(["earbuds", "led-strip"], id: \.self) { img in
                        HStack(spacing: 12) {
                            LingThumb(name: img, size: 52)
                            Text(img == "earbuds" ? "Wireless earbuds" : "Smart LED Strip 5m").font(.subheadline.weight(.semibold))
                        }
                    }
                    .padding(.horizontal, 16)
                    Text("How were they?").font(.headline).padding(.horizontal, 16)
                    HStack(spacing: 8) {
                        ForEach(1...5, id: \.self) { i in
                            Button { stars = i } label: {
                                Image(systemName: i <= stars ? "star.fill" : "star").font(.title).foregroundStyle(lingBrand.accent)
                                    .frame(width: 44, height: 44)
                            }.buttonStyle(.plain).accessibilityLabel("\(i) stars")
                        }
                    }
                    .padding(.horizontal, 16)
                    TextBox(placeholder: "Tell other shoppers what you think", text: $text)
                }
                .padding(.vertical, 12)
            }
            .background(lingBrand.background)
            .navigationTitle("To review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                BottomBar { PrimaryButton("Post review", disabled: stars == 0) { state.setFlag("ling.reviewed"); sent = true } }
            }
            .fullScreenCover(isPresented: $sent) {
                ConfirmationView(title: "Thanks for your review!", message: "Your \(stars)-star review will appear once our team has checked it isn't too honest.") {
                    sent = false
                    dismiss()
                }
            }
        }
    }
}
