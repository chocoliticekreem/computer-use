// Lingbuy: a parody cross-border shopping app. Flash sales that never end, prices that depend on who you are.
import SwiftUI

let lingBrand = Brand(name: "Lingbuy", primary: Color(hex: 0xE0313A), accent: Color(hex: 0xFFB400),
                      background: Color(hex: 0xF6F4F4))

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
    var symbol: String
    var color: Color
    var sold: String
    var rating: Double
    var blurb: String
}

let products: [Product] = [
    Product(id: "buds", name: "Wireless Earbuds Pro-ish, Noise Cancelling, 40h Battery", price: 24.99, was: 59.99, symbol: "airpods",
            color: Color(hex: 0x333A45), sold: "12k+ sold", rating: 4.6, blurb: "Bluetooth 5.3. Cancels noise, and occasionally the left earbud."),
    Product(id: "kettle", name: "Smart Kettle with App Control (App Sold Separately)", price: 19.49, was: 44.00, symbol: "cup.and.saucer.fill",
            color: Color(hex: 0x2F80ED), sold: "5k+ sold", rating: 4.3, blurb: "Boils water. Sends you a notification about it."),
    Product(id: "lamp", name: "Sunset Lamp, 16 Colours, Instagram-Ready", price: 9.99, was: 29.99, symbol: "lamp.desk.fill",
            color: Color(hex: 0xF2994A), sold: "30k+ sold", rating: 4.7, blurb: "Turns any bedroom into golden hour. Any hour."),
    Product(id: "watch", name: "Fitness Watch Ultra-ish, 2-Week Battery", price: 32.00, was: 89.00, symbol: "applewatch",
            color: Color(hex: 0x27AE60), sold: "8k+ sold", rating: 4.4, blurb: "Counts your steps, judges your sleep."),
    Product(id: "drone", name: "Mini Drone with 4K-ish Camera", price: 45.90, was: 129.00, symbol: "airplane",
            color: Color(hex: 0x9B51E0), sold: "2k+ sold", rating: 4.1, blurb: "Flies. Mostly upwards. Returns home sometimes."),
    Product(id: "charger", name: "65W GaN Charger, 3 Ports", price: 14.99, was: 34.99, symbol: "bolt.fill",
            color: Color(hex: 0xEB5757), sold: "40k+ sold", rating: 4.8, blurb: "Charges your laptop, phone and existential dread."),
]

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

// MARK: - Routing

enum LingRoute: Hashable { case product(String), checkout, orders, order, returns, settings }

final class LingNav: ObservableObject {
    @Published var home: [LingRoute] = []
    @Published var cart: [LingRoute] = []
    @Published var account: [LingRoute] = []
}

struct LingRoot: View {
    @StateObject var nav = LingNav()
    @EnvironmentObject var cart: LingCart
    @State private var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $nav.home) { LingHome().navigationDestination(for: LingRoute.self, destination: dest) }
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
        case .product(let id): ProductView(p: products.first { $0.id == id }!)
        case .checkout: LingCheckout()
        case .orders: LingOrders()
        case .order: LingOrderDetail()
        case .returns: ReturnView()
        case .settings: LingSettings()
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
    var body: some View {
        let pricing = LingPricing(account: state.lingAccount)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        HStack(spacing: 6) {
                            Image(systemName: "tag.fill")
                            Text("lingbuy").font(.system(size: 28, weight: .heavy, design: .rounded))
                        }
                        Spacer()
                        Text("Free returns*").font(.caption.weight(.bold)).padding(6).background(.white.opacity(0.2), in: Capsule())
                    }
                    SearchField(placeholder: "Search Lingbuy", text: $q).foregroundStyle(.primary)
                }
                .foregroundStyle(.white).padding(16).background(brand.primary)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "bolt.fill").foregroundStyle(brand.primary)
                        Text("Flash Sale").font(.title3.weight(.heavy))
                        Text("ends in").foregroundStyle(.secondary)
                        Countdown()
                        Spacer()
                    }
                    Text("Every hour, forever. Hurry!").font(.caption).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                    ForEach(products) { p in
                        NavigationLink(value: LingRoute.product(p.id)) {
                            VStack(alignment: .leading, spacing: 5) {
                                ZStack(alignment: .topLeading) {
                                    SymbolTile(symbol: p.symbol, color: p.color, size: 160).frame(maxWidth: .infinity)
                                    Badge(text: "-\(Int(((1 - p.price / p.was) * 100).rounded()))%", color: brand.primary, filled: true).padding(8)
                                }
                                Text(p.name).font(.subheadline).lineLimit(2).foregroundStyle(.primary)
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Text(gbp(p.price)).font(.headline).foregroundStyle(brand.primary)
                                    Text("was \(gbp(p.was))").font(.caption).strikethrough().foregroundStyle(.secondary)
                                }
                                Text("Plus \(gbp(pricing.memberPrice(p.price))) · \(p.sold)").font(.caption).foregroundStyle(Color(hex: 0xB07800))
                            }
                            .padding(10).background(.white, in: RoundedRectangle(cornerRadius: 14))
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
    }
}

struct ProductView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var cart: LingCart
    @EnvironmentObject var state: DemoState
    var p: Product
    @State private var added = false
    var body: some View {
        let pricing = LingPricing(account: state.lingAccount)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                SymbolTile(symbol: p.symbol, color: p.color, size: 300).frame(maxWidth: .infinity).padding(.top, 10)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(gbp(p.price)).font(.system(size: 34, weight: .heavy)).foregroundStyle(brand.primary)
                    Text("was \(gbp(p.was))").strikethrough().foregroundStyle(.secondary)
                    Badge(text: "-\(Int(((1 - p.price / p.was) * 100).rounded()))%", color: brand.primary, filled: true)
                }
                .padding(.horizontal, 16)
                HStack {
                    Image(systemName: "crown.fill").foregroundStyle(brand.accent)
                    Text("Lingbuy Plus price \(gbp(pricing.memberPrice(p.price))) (\(Int(pricing.plusRate * 100))% member discount)")
                        .font(.subheadline.weight(.semibold))
                }
                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(brand.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 10)).padding(.horizontal, 16)
                HStack(spacing: 6) {
                    Image(systemName: "bolt.fill").foregroundStyle(brand.primary)
                    Text("Flash sale ends in").font(.subheadline)
                    Countdown()
                }
                .padding(.horizontal, 16)
                Text(p.name).font(.title3.weight(.bold)).padding(.horizontal, 16)
                Text("★ \(String(format: "%.1f", p.rating)) · \(p.sold)").foregroundStyle(.secondary).padding(.horizontal, 16)
                Text(p.blurb).padding(.horizontal, 16)
                Card(padding: 0) {
                    RowCell(icon: "shippingbox.fill", title: "Delivery", subtitle: "\(gbp(pricing.shipping)) · Arrives in 5–9 working days", chevron: false)
                    Divider()
                    RowCell(icon: "arrow.uturn.left.circle.fill", title: "Returns", subtitle: "Free returns within 30 days*", chevron: false)
                }
            }
            .padding(.bottom, 20)
        }
        .background(Color.white)
        .navigationTitle("Product")
        .navigationBarTitleDisplayMode(.inline)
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
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if cart.count == 0 {
                    VStack(spacing: 10) {
                        Image(systemName: "cart").font(.system(size: 60)).foregroundStyle(.secondary)
                        Text("Your basket is empty").font(.headline)
                        Text("Go to Home and grab a flash deal.").foregroundStyle(.secondary)
                    }
                    .padding(.top, 80)
                } else {
                    Card {
                        ForEach(cart.lines, id: \.0.id) { p, q in
                            HStack(spacing: 12) {
                                SymbolTile(symbol: p.symbol, color: p.color, size: 56)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(p.name).font(.subheadline).lineLimit(2)
                                    Text("\(q)× \(gbp(p.price))").font(.subheadline.weight(.bold)).foregroundStyle(brand.primary)
                                }
                                Spacer()
                                Button {
                                    cart.qty[p.id] = q > 1 ? q - 1 : nil
                                } label: { Image(systemName: "minus.circle").font(.title2) }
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
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Card(padding: 0) {
                    RowCell(icon: "mappin.circle.fill", title: "Ship to", subtitle: "Tom E. Rowe, 12 Old Street, London EC1V", chevron: false)
                    Divider()
                    RowCell(icon: "creditcard.fill", title: "Payment", subtitle: "Visa •••• 4242 (pretend card)", chevron: false)
                }
                .padding(.top, 10)
                Card { LingTotals() }
            }
        }
        .background(brand.background)
        .navigationTitle("Checkout")
        .navigationBarTitleDisplayMode(.inline)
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

// MARK: - Account, orders, returns

struct LingAccountView: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "person.crop.circle.fill").font(.system(size: 54)).foregroundStyle(lingBrand.primary)
                    VStack(alignment: .leading) {
                        Text("Tom E. Rowe").font(.title3.weight(.bold))
                        Text("Lingbuy Plus · \(state.lingAccount.rawValue) member").foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            Section {
                NavigationLink(value: LingRoute.orders) {
                    RowCell(icon: "shippingbox.fill", title: "My orders", subtitle: "Track, return or refund", chevron: false)
                }
                RowCell(icon: "ticket.fill", title: "Coupons", subtitle: "3 available · all expire tonight", chevron: false)
                RowCell(icon: "crown.fill", title: "Lingbuy Plus", subtitle: "Member since 2023", chevron: false)
                NavigationLink(value: LingRoute.settings) { RowCell(icon: "gearshape.fill", title: "Settings", chevron: false) }
            }
        }
        .navigationTitle("Account")
    }
}

struct LingOrders: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        List {
            NavigationLink(value: LingRoute.order) {
                HStack(spacing: 14) {
                    SymbolTile(symbol: "airpods", color: Color(hex: 0x333A45), size: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Wireless earbuds").font(.headline)
                        Text("Order LB-20931 · £24.99").font(.subheadline).foregroundStyle(.secondary)
                        Text(state["return.ref"].map { "Return requested · \($0)" } ?? "Delivered")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(state["return.ref"] == nil ? Color.green : lingBrand.primary)
                    }
                }
                .padding(.vertical, 6)
            }
            HStack(spacing: 14) {
                SymbolTile(symbol: "lamp.desk.fill", color: Color(hex: 0xF2994A), size: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Sunset Lamp").font(.headline)
                    Text("Order LB-19544 · £9.99").font(.subheadline).foregroundStyle(.secondary)
                    Text("Delivered 3 Nov").font(.subheadline.weight(.semibold)).foregroundStyle(.green)
                }
            }
            .padding(.vertical, 6)
        }
        .listStyle(.plain)
        .navigationTitle("My orders")
    }
}

struct LingOrderDetail: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    SymbolTile(symbol: "airpods", color: Color(hex: 0x333A45), size: 84)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Wireless earbuds").font(.title3.weight(.bold))
                        Text("Wireless Earbuds Pro-ish, Noise Cancelling").font(.subheadline).foregroundStyle(.secondary)
                        Text("Delivered · Mon 23 Nov").font(.subheadline.weight(.semibold)).foregroundStyle(.green)
                    }
                }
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
                    RowCell(icon: "message.fill", title: "Contact customer service", chevron: false)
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
                Text("What would you like?").font(.headline).padding(.horizontal, 16).padding(.top, 12)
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
