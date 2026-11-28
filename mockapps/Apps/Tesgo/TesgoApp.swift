// Tease-co: a parody supermarket. Every little helps (us).
import SwiftUI

let tesBrand = Brand(name: "Tease-co", primary: Color(hex: 0x1F4FA8), accent: Color(hex: 0xE23B3B),
                     background: Color(hex: 0xF2F4F8))
let crudYellow = Color(hex: 0xFFD500)

@main struct TesgoApp: App {
    @StateObject var state = DemoState()
    @StateObject var trolley = Trolley()
    var body: some Scene {
        WindowGroup {
            TesRoot()
                .environmentObject(state)
                .environmentObject(trolley)
                .environment(\.brand, tesBrand)
                .tint(tesBrand.primary)
        }
    }
}

struct Grocery: Identifiable, Hashable {
    var id: String { name }
    var name: String
    var price: Double
    var crud: Double?
    var unit: String
    var symbol: String
    var color: Color
    var photo: String? = nil
}

/// Product photo, or a soft tile for items we have no photo of. (Tease-co's own copy.)
struct TesThumb: View {
    var g: Grocery
    var height: CGFloat
    var width: CGFloat? = nil
    var body: some View {
        ZStack {
            Color.white
            if let p = g.photo {
                Image(p).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [g.color.opacity(0.18), g.color.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: g.symbol).font(.system(size: height * 0.38, weight: .semibold)).foregroundStyle(g.color)
            }
        }
        .frame(width: width, height: height).frame(maxWidth: width == nil ? .infinity : nil)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

let groceries: [Grocery] = [
    Grocery(name: "Semi-Skimmed Milk 4 Pints", price: 1.65, crud: 1.45, unit: "41p/litre", symbol: "drop.fill", color: .blue, photo: "milk"),
    Grocery(name: "Finest-ish Bakery Bag (Rolls + Baguette)", price: 2.20, crud: 1.60, unit: "55p/100g", symbol: "birthday.cake.fill", color: .brown, photo: "bread"),
    Grocery(name: "Free Range Eggs x12", price: 3.75, crud: 2.50, unit: "31p each", symbol: "oval.fill", color: .orange, photo: "eggs"),
    Grocery(name: "Bananas Loose (each)", price: 0.18, crud: nil, unit: "Just a banana", symbol: "moon.fill", color: .yellow, photo: "bananas"),
    Grocery(name: "Mature Cheddar 400g", price: 3.90, crud: 2.75, unit: "69p/100g", symbol: "triangle.fill", color: Color(hex: 0xE0A100), photo: "cheese"),
    Grocery(name: "Sea Salt Crisps 6 Pack", price: 2.10, crud: 1.25, unit: "21p/bag", symbol: "circle.hexagongrid.fill", color: .orange, photo: "crisps"),
    Grocery(name: "Instant Coffee 200g", price: 6.50, crud: 4.00, unit: "£2.00/100g", symbol: "cup.and.saucer.fill", color: .brown),
    Grocery(name: "Toilet Roll 9 Pack", price: 4.95, crud: 4.25, unit: "47p/roll", symbol: "scroll.fill", color: .gray),
]

final class Trolley: ObservableObject {
    @Published var qty: [String: Int] = [:]
    var lines: [(Grocery, Int)] { groceries.compactMap { g in qty[g.name].map { (g, $0) } } }
    var count: Int { qty.values.reduce(0, +) }
    var full: Double { lines.reduce(0) { $0 + $1.0.price * Double($1.1) } }
    var withCrud: Double { lines.reduce(0) { $0 + ($1.0.crud ?? $1.0.price) * Double($1.1) } }
}

enum TesRoute: Hashable { case slot, settings, product(String), vouchers, favourites }

final class TesNav: ObservableObject {
    @Published var trolley: [TesRoute] = []; @Published var acct: [TesRoute] = []
    @Published var shop: [TesRoute] = []; @Published var tab = 0
}

/// Favourites persist in DemoState ("fav.<name>").
func tesIsFav(_ s: DemoState, _ n: String) -> Bool { s.flag("fav." + n) }
func tesToggleFav(_ s: DemoState, _ n: String) { s.setFlag("fav." + n, !s.flag("fav." + n)) }

struct TesRoot: View {
    @StateObject var nav = TesNav()
    @EnvironmentObject var trolley: Trolley
    var body: some View {
        TabView(selection: $nav.tab) {
            NavigationStack(path: $nav.shop) { TesHome().navigationDestination(for: TesRoute.self, destination: dest) }
                .tabItem { Label("Shop", systemImage: "basket.fill") }.tag(0)
            NavigationStack(path: $nav.trolley) { TrolleyView().navigationDestination(for: TesRoute.self, destination: dest) }
                .environment(\.popToRoot, { nav.trolley = [] })
                .tabItem { Label("Trolley", systemImage: "cart.fill") }.tag(1)
                .badge(trolley.count)
            NavigationStack(path: $nav.acct) { TesAccount().navigationDestination(for: TesRoute.self, destination: dest) }
                .tabItem { Label("Clubcrud", systemImage: "creditcard.fill") }.tag(2)
        }
        .environmentObject(nav)
    }

    @ViewBuilder func dest(_ r: TesRoute) -> some View {
        switch r {
        case .slot: SlotView()
        case .settings: DemoSettingsView()
        case .product(let n): TesProductDetail(g: groceries.first { $0.name == n } ?? groceries[0])
        case .vouchers: TesVouchers()
        case .favourites: TesFavourites()
        }
    }
}

struct CrudPrice: View {
    var g: Grocery
    var body: some View {
        if let c = g.crud {
            HStack(spacing: 6) {
                Text("\(gbp(c)) Clubcrud Price").font(.caption.weight(.heavy)).foregroundStyle(.black)
                    .padding(.horizontal, 6).padding(.vertical, 3).background(crudYellow, in: RoundedRectangle(cornerRadius: 4))
                Text("Normal \(gbp(g.price))").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct TesHome: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var trolley: Trolley
    @EnvironmentObject var nav: TesNav
    @State private var q = ""
    var filtered: [Grocery] { q.isEmpty ? groceries : groceries.filter { $0.name.lowercased().contains(q.lowercased()) } }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("TEASE-CO").font(.system(size: 28, weight: .heavy)).foregroundStyle(.white)
                        Spacer()
                        Text("Every little helps (us)").font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.9))
                    }
                    SearchField(placeholder: "Search Tease-co", text: $q)
                }
                .padding(16).background(brand.primary)
                Button { nav.tab = 2 } label: {
                HStack(spacing: 12) {
                    Image(systemName: "creditcard.fill").font(.title)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Clubcrud Prices").font(.headline)
                        Text("Big savings*, if you let us watch everything you buy.").font(.subheadline)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold))
                }
                .foregroundStyle(.black)
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(crudYellow, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain).padding(.horizontal, 16)
                HStack {
                    Text("Clubcrud Prices this week").font(.title3.weight(.bold))
                    Spacer()
                    Text("\(filtered.count) items").font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16).padding(.top, 4)
                if filtered.isEmpty {
                    Text("No products match \"\(q)\".").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 30)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(filtered) { g in TesTile(g: g) }
                }
                .padding(.horizontal, 12)
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct TesTile: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var trolley: Trolley
    var g: Grocery
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            NavigationLink(value: TesRoute.product(g.name)) {
            VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topLeading) {
                TesThumb(g: g, height: 130)
                if let c = g.crud {
                    Text("Save \(Int(((g.price - c) / g.price * 100).rounded()))%").font(.caption2.weight(.heavy)).foregroundStyle(.black)
                        .padding(.horizontal, 6).padding(.vertical, 3).background(crudYellow, in: RoundedRectangle(cornerRadius: 4)).padding(6)
                }
            }
            Text(g.name).font(.subheadline.weight(.semibold)).lineLimit(2).frame(height: 40, alignment: .topLeading)
            if let c = g.crud {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(gbp(c)).font(.headline.weight(.heavy)).foregroundStyle(.black)
                        .padding(.horizontal, 6).padding(.vertical, 2).background(crudYellow, in: RoundedRectangle(cornerRadius: 4))
                    Text("Clubcrud Price").font(.caption2.weight(.bold))
                }
                Text("Normal \(gbp(g.price))").font(.caption).foregroundStyle(.secondary)
            } else {
                Text(gbp(g.price)).font(.headline)
                Text("Low price, no card needed").font(.caption).foregroundStyle(.secondary)
            }
            Text(g.unit).font(.caption2).foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            let q = trolley.qty[g.name] ?? 0
            if q == 0 {
                Button { trolley.qty[g.name] = 1 } label: {
                    Text("Add").font(.headline).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 44)
                        .background(brand.primary, in: RoundedRectangle(cornerRadius: 10))
                }
                .accessibilityLabel("Add \(g.name)")
            } else {
                HStack(spacing: 0) {
                    Button { trolley.qty[g.name] = q > 1 ? q - 1 : nil } label: { Image(systemName: "minus").frame(width: 44, height: 44) }
                    Spacer()
                    Text("\(q) in trolley").font(.subheadline.weight(.semibold))
                    Spacer()
                    Button { trolley.qty[g.name] = q + 1 } label: { Image(systemName: "plus").frame(width: 44, height: 44) }
                }
                .background(brand.primary.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(10).background(.white, in: RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.04), radius: 4, y: 1)
    }
}

/// Description copy for the product page.
func tesBlurb(_ g: Grocery) -> String {
    switch g.photo {
    case "milk": return "Fresh British semi-skimmed. From cows who also have a Clubcrud card."
    case "bread": return "Baked in store this morning (ish). Rolls plus one baguette for hitting people."
    case "eggs": return "Twelve free range eggs from hens with a strong union."
    case "bananas": return "One banana. Yellow. Curved. Does what it says."
    case "cheese": return "Aged until it developed opinions. Strong, crumbly, 400g."
    case "crisps": return "Six bags of sea salt crisps, each 60% air for freshness."
    default: return "A household staple, priced to make you sign up for Clubcrud."
    }
}

struct TesProductDetail: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var trolley: Trolley
    @EnvironmentObject var state: DemoState
    @EnvironmentObject var nav: TesNav
    var g: Grocery
    var body: some View {
        let q = trolley.qty[g.name] ?? 0
        let fav = tesIsFav(state, g.name)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                TesThumb(g: g, height: 300).padding(.horizontal, 16).padding(.top, 12)
                HStack(alignment: .top) {
                    Text(g.name).font(.title2.weight(.bold))
                    Spacer()
                    Button { tesToggleFav(state, g.name) } label: {
                        Image(systemName: fav ? "heart.fill" : "heart").font(.title2)
                            .foregroundStyle(fav ? brand.accent : .primary).frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(fav ? "Remove from favourites" : "Add to favourites")
                }
                .padding(.horizontal, 16)
                VStack(alignment: .leading, spacing: 6) {
                    if g.crud != nil { CrudPrice(g: g) } else { Text(gbp(g.price)).font(.title3.weight(.bold)) }
                    Text(g.unit).font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                Card {
                    Text("About this product").font(.headline).padding(.bottom, 6)
                    Text(tesBlurb(g)).foregroundStyle(.secondary)
                }
                if q > 0 {
                    InfoBanner(icon: "cart.fill", title: "\(q) in your trolley", message: "Checkout from the Trolley tab when you're ready.", color: brand.primary)
                }
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Product")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                if q == 0 {
                    PrimaryButton("Add to trolley") { trolley.qty[g.name] = 1 }
                } else {
                    HStack(spacing: 0) {
                        Button { trolley.qty[g.name] = q > 1 ? q - 1 : nil } label: { Image(systemName: "minus").font(.headline).frame(width: 56, height: 52) }
                            .accessibilityLabel("Remove one")
                        Spacer()
                        Text("\(q) in trolley").font(.headline)
                        Spacer()
                        Button { trolley.qty[g.name] = q + 1 } label: { Image(systemName: "plus").font(.headline).frame(width: 56, height: 52) }
                            .accessibilityLabel("Add one more")
                    }
                    .background(brand.primary.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    SecondaryButton("View trolley") { nav.tab = 1 }
                }
            }
        }
    }
}

struct TesVouchers: View {
    @EnvironmentObject var state: DemoState
    let vouchers = [("£1.50 off when you spend £60", "Valid until 31 Dec"),
                    ("Double points on bananas", "Valid this week"),
                    ("20p off one Meal Deal (any)", "Valid until 14 Dec")]
    var body: some View {
        List {
            ForEach(vouchers, id: \.0) { v in
                let on = state.flag("voucher." + v.0)
                Button { state.setFlag("voucher." + v.0, !on) } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "ticket.fill").font(.title2).foregroundStyle(tesBrand.primary)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(v.0).font(.body.weight(.semibold)).foregroundStyle(.primary)
                            Text(v.1).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(on ? "Added ✓" : "Add to card").font(.subheadline.weight(.bold))
                            .foregroundStyle(on ? Color.green : tesBrand.primary)
                    }
                    .padding(.vertical, 8).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle("Vouchers")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct TesFavourites: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        let favs = groceries.filter { tesIsFav(state, $0.name) }
        List {
            if favs.isEmpty { Text("No favourites yet. Tap the heart on a product to save it here.").foregroundStyle(.secondary) }
            ForEach(favs) { g in
                NavigationLink(value: TesRoute.product(g.name)) {
                    HStack(spacing: 12) {
                        TesThumb(g: g, height: 54, width: 54)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(g.name).font(.subheadline.weight(.semibold))
                            Text(gbp(g.crud ?? g.price)).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                .swipeActions { Button("Remove", role: .destructive) { tesToggleFav(state, g.name) } }
            }
        }
        .navigationTitle("Favourites")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct TrolleyView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var trolley: Trolley
    @EnvironmentObject var nav: TesNav
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if trolley.count == 0 {
                    Text("Your trolley is empty. Add some bits from Shop.").foregroundStyle(.secondary).padding(.top, 80)
                    PrimaryButton("Start shopping") { nav.tab = 0 }.padding(.horizontal, 40)
                } else {
                    Card {
                        ForEach(trolley.lines, id: \.0.name) { g, q in
                            NavigationLink(value: TesRoute.product(g.name)) {
                            HStack(spacing: 12) {
                                TesThumb(g: g, height: 54, width: 54)
                                VStack(alignment: .leading, spacing: 4) {
                                    PriceLine(label: "\(q)× \(g.name)", value: gbp((g.crud ?? g.price) * Double(q)))
                                    CrudPrice(g: g)
                                }
                            }
                            .padding(.vertical, 4)
                            .foregroundStyle(.primary)
                            .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 10)
                    Card {
                        PriceLine(label: "Guide price", value: gbp(trolley.full))
                        PriceLine(label: "Clubcrud savings", value: "-" + gbp(trolley.full - trolley.withCrud))
                        PriceLine(label: "Bag charge", value: gbp(0.40), info: "Bags for life (of the bag)")
                        Divider().padding(.vertical, 4)
                        PriceLine(label: "Total (excl. slot)", value: gbp(trolley.withCrud + 0.40), bold: true)
                    }
                }
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Trolley")
        .safeAreaInset(edge: .bottom) {
            if trolley.count > 0 {
                BottomBar {
                    NavigationLink(value: TesRoute.slot) {
                        Text("Checkout").font(.headline).frame(maxWidth: .infinity, minHeight: 56)
                            .foregroundStyle(.white).background(brand.primary, in: RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}

struct SlotView: View {
    @Environment(\.brand) var brand
    @Environment(\.popToRoot) var popToRoot
    @EnvironmentObject var trolley: Trolley
    @EnvironmentObject var state: DemoState
    @State private var day = "Sun 29"
    @State private var slot: String?
    @State private var done = false
    @State private var ref = ""
    let days = ["Sun 29", "Mon 30", "Tue 1", "Wed 2"]
    let slots: [(String, Double, Bool)] = [("07:00–08:00", 1.50, true), ("09:00–10:00", 4.50, true), ("12:00–13:00", 5.50, false),
                                          ("15:00–16:00", 3.00, true), ("18:00–19:00", 7.00, true), ("21:00–22:00", 1.00, true)]
    var body: some View {
        let fee = slots.first { $0.0 == slot }?.1 ?? 0
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Choose a delivery slot").font(.title2.weight(.bold)).padding(.horizontal, 16).padding(.top, 12)
                Picker("Day", selection: $day) { ForEach(days, id: \.self) { Text($0).tag($0) } }
                    .pickerStyle(.segmented).padding(.horizontal, 16)
                Card(padding: 0) {
                    ForEach(slots, id: \.0) { s in
                        Button { if s.2 { slot = s.0 } } label: {
                            HStack {
                                Image(systemName: slot == s.0 ? "largecircle.fill.circle" : "circle")
                                    .font(.title2).foregroundStyle(slot == s.0 ? brand.primary : .secondary)
                                Text(s.0).font(.body.weight(.medium))
                                Spacer()
                                Text(s.2 ? gbp(s.1) : "Full").foregroundStyle(s.2 ? Color.primary : Color.secondary)
                            }
                            .padding(16).frame(minHeight: 56).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).disabled(!s.2)
                        Divider()
                    }
                }
                Card {
                    PriceLine(label: "Groceries (Clubcrud prices)", value: gbp(trolley.withCrud))
                    PriceLine(label: "Bag charge", value: gbp(0.40))
                    PriceLine(label: "Slot fee", value: slot == nil ? "—" : gbp(fee))
                    Divider().padding(.vertical, 4)
                    PriceLine(label: "Total", value: gbp(trolley.withCrud + 0.40 + fee), bold: true)
                }
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Book a slot")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                PrimaryButton("Book a slot", disabled: slot == nil) {
                    ref = state.ref("slot.\(day).\(slot ?? "")", prefix: "TC-", digits: 6)
                    done = true
                }
            }
        }
        .fullScreenCover(isPresented: $done) {
            ConfirmationView(title: "Slot booked!", message: "Your shop arrives \(day) Nov/Dec, \(slot ?? ""). Substitutions will be chosen by a mischievous picker.",
                             reference: ref,
                             amount: gbp(trolley.withCrud + 0.40 + fee), amountLabel: "Total") {
                done = false
                trolley.qty = [:]
                popToRoot()
            }
        }
    }
}

struct TesAccount: View {
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Clubcrud").font(.title.weight(.heavy))
                    Text("TOM E ROWE").font(.headline.monospaced())
                    Text("6340 1234 5678 9012").font(.title3.monospaced())
                    Image(systemName: "barcode").resizable().frame(height: 60)
                    Text("Points: 1,204 (worth about £12.04, or one sandwich)").font(.subheadline)
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(crudYellow, in: RoundedRectangle(cornerRadius: 14))
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
            }
            Section {
                NavigationLink(value: TesRoute.vouchers) {
                    RowCell(icon: "ticket.fill", title: "Vouchers", subtitle: "£1.50 off when you spend £60", chevron: false)
                }
                NavigationLink(value: TesRoute.favourites) { RowCell(icon: "list.bullet", title: "Favourites", chevron: false) }
                NavigationLink(value: TesRoute.settings) { RowCell(icon: "gearshape.fill", title: "Settings", chevron: false) }
            }
        }
        .navigationTitle("Clubcrud")
    }
}
