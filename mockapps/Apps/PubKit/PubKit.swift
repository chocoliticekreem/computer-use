// Shared engine for the two pub-chain parody apps (WetHerSpoons, Greene Kink): order at your table, today's deals,
// menu, item page with "Make it a deal", "Your order" basket with "Place order". Everything is fake and local.
// Each target adds one config file (Apps/<Target>/<Target>Config.swift) that defines `pubConfig`.
import SwiftUI

// MARK: - Config types

struct Pub: Identifiable, Hashable {
    var id: String
    var name: String
    var area: String
    var distance: String
    var address: String
    var hours: String = "Open today 08:00–23:00"
}

enum PubCat: String, CaseIterable, Hashable {
    case mains = "Mains", burgers = "Burgers", classics = "Pub classics", drinks = "Drinks"
}

struct PubItem: Identifiable, Hashable {
    var id: String
    var name: String
    var desc: String
    var price: Double
    var cat: PubCat
    var photo: String? = nil
    var symbol: String = "fork.knife"
    var note: String? = nil
    var kcal: Int = 650
}

struct PubDeal: Identifiable, Hashable {
    var id: String
    var name: String
    /// Big price label, e.g. "£9.25" or "from £7.49".
    var priceText: String
    /// Price charged when ordered as a deal.
    var price: Double
    /// Calendar weekdays: 1 = Sunday ... 7 = Saturday.
    var days: [Int]
    var includesPint: Bool
    var includes: String
    var notIncluded: String? = nil
    var terms: String
    /// Menu items this deal can be ordered with.
    var itemIDs: [String]
    /// Drink choices included in the deal (empty = no drink included).
    var drinkChoices: [String] = []
    var photo: String? = nil
    var symbol: String = "tag.fill"
}

struct PubConfig {
    var brand: Brand
    var wordmark: String
    var tagline: String
    var refPrefix: String
    var pubs: [Pub]
    var items: [PubItem]
    var deals: [PubDeal]
    var memberName: String
    var loyalty: String
    var homeBlurb: String
}

let dayNames = ["", "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
let dayShort = ["", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

func daysLabel(_ days: [Int]) -> String {
    let s = Set(days)
    if s.count == 7 { return "Every day" }
    if s == Set([2, 3, 4, 5]) { return "Mon–Thu only" }
    if s == Set([2, 3, 4, 5, 6]) { return "Mon–Fri only" }
    if s == Set([1, 7]) { return "Weekends only" }
    let order = [2, 3, 4, 5, 6, 7, 1]
    return order.filter { s.contains($0) }.map { dayShort[$0] }.joined(separator: ", ") + " only"
}

func pubItem(_ id: String) -> PubItem? { pubConfig.items.first { $0.id == id } }
func pubDeal(_ id: String) -> PubDeal? { pubConfig.deals.first { $0.id == id } }

// MARK: - State

extension DemoState {
    /// Weekday used for deals: the real day unless overridden in Settings (demo/testing aid).
    var weekday: Int {
        if let s = self["dayOverride"], let d = Int(s), (1...7).contains(d) { return d }
        return Calendar.current.component(.weekday, from: Date())
    }
    var todayName: String { dayNames[weekday] }
    func available(_ d: PubDeal) -> Bool { d.days.contains(weekday) }
    var todaysDeals: [PubDeal] { pubConfig.deals.filter { available($0) } }
    var otherDeals: [PubDeal] { pubConfig.deals.filter { !available($0) } }
    var placedOrders: [PlacedOrder] { decode("placedOrders", as: [PlacedOrder].self) ?? [] }
}

struct OrderLine: Identifiable, Hashable, Codable {
    var id = UUID()
    var name: String
    var detail: String?
    var unit: Double
    var qty: Int
    var photo: String?
    var symbol: String
    var total: Double { unit * Double(qty) }
}

struct PlacedOrder: Identifiable, Hashable, Codable {
    var id: String
    var pub: String
    var table: String
    var time: String
    var lines: [OrderLine]
    var total: Double { lines.reduce(0) { $0 + $1.total } }
}

final class TableOrder: ObservableObject {
    @Published var pub: Pub?
    @Published var table: String = ""
    @Published var lines: [OrderLine] = []

    func start(_ p: Pub, table t: String) {
        if pub?.id != p.id { lines = [] }
        pub = p
        table = t
    }
    func add(_ l: OrderLine) {
        if let i = lines.firstIndex(where: { $0.name == l.name && $0.detail == l.detail && $0.unit == l.unit }) {
            lines[i].qty += l.qty
        } else { lines.append(l) }
    }
    func change(_ l: OrderLine, by d: Int) {
        guard let i = lines.firstIndex(where: { $0.id == l.id }) else { return }
        lines[i].qty += d
        if lines[i].qty <= 0 { lines.remove(at: i) }
    }
    var count: Int { lines.reduce(0) { $0 + $1.qty } }
    var total: Double { lines.reduce(0) { $0 + $1.total } }
    func clear() { lines = [] }
}

// MARK: - App + routing

@main struct PubApp: App {
    @StateObject var state = DemoState()
    @StateObject var order = TableOrder()
    var body: some Scene {
        WindowGroup {
            PubRoot()
                .environmentObject(state)
                .environmentObject(order)
                .environment(\.brand, pubConfig.brand)
                .tint(pubConfig.brand.primary)
        }
    }
}

enum PubRoute: Hashable {
    case pubs, table(String), menu, item(String, String?), deal(String), deals, basket, orders, order(String)
    case settings, info(String)
}

struct PubRoot: View {
    @State private var tab = 0
    @State private var homePath: [PubRoute] = []
    @State private var dealsPath: [PubRoute] = []
    @State private var accountPath: [PubRoute] = []

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $homePath) {
                PubHome().navigationDestination(for: PubRoute.self, destination: pubDestination)
            }
            .environment(\.popToRoot, { homePath = [] })
            .tabItem { Label("Order", systemImage: "fork.knife") }.tag(0)

            NavigationStack(path: $dealsPath) {
                DealsView().navigationDestination(for: PubRoute.self, destination: pubDestination)
            }
            .environment(\.popToRoot, { dealsPath = [] })
            .tabItem { Label("Deals", systemImage: "tag.fill") }.tag(1)

            NavigationStack(path: $accountPath) {
                PubAccount().navigationDestination(for: PubRoute.self, destination: pubDestination)
            }
            .environment(\.popToRoot, { accountPath = [] })
            .tabItem { Label("Account", systemImage: "person.crop.circle") }.tag(2)
        }
    }
}

@ViewBuilder func pubDestination(_ r: PubRoute) -> some View {
    switch r {
    case .pubs: PubPicker()
    case .table(let id): TableEntry(pub: pubConfig.pubs.first { $0.id == id }!)
    case .menu: PubMenu()
    case .item(let id, let deal): ItemView(item: pubItem(id)!, preselect: deal)
    case .deal(let id): DealDetail(deal: pubDeal(id)!)
    case .deals: DealsView()
    case .basket: YourOrder()
    case .orders: OrdersView()
    case .order(let id): OrderDetailView(orderID: id)
    case .settings: PubSettings()
    case .info(let key): InfoPage(key: key)
    }
}

// MARK: - Photos

struct PubPhoto: View {
    @Environment(\.brand) var brand
    var name: String?
    var symbol: String = "fork.knife"
    var width: CGFloat? = nil
    var height: CGFloat
    var corner: CGFloat = 12
    var body: some View {
        Group {
            if let name {
                Color.clear.overlay(Image(name).resizable().scaledToFill())
            } else {
                LinearGradient(colors: [brand.accent, brand.accent.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay(Image(systemName: symbol).font(.system(size: height * 0.4)).foregroundStyle(.white.opacity(0.92)))
            }
        }
        .frame(width: width, height: height)
        .frame(maxWidth: width == nil ? .infinity : nil)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .accessibilityHidden(true)
    }
}

// MARK: - Home

struct PubHome: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    @EnvironmentObject var order: TableOrder

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(pubConfig.wordmark).font(.system(size: 32, weight: .heavy, design: .rounded))
                    Text(pubConfig.tagline).font(.subheadline.weight(.semibold)).opacity(0.85)
                }
                .foregroundStyle(brand.onPrimary)
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(brand.primary)

                if let p = order.pub, order.count > 0 {
                    NavigationLink(value: PubRoute.basket) {
                        HStack {
                            Image(systemName: "bag.fill")
                            Text("Your order · \(p.name) · Table \(order.table)").lineLimit(1)
                            Spacer()
                            Text(gbp(order.total)).bold()
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(brand.onPrimary)
                        .padding(14)
                        .background(brand.accent, in: RoundedRectangle(cornerRadius: 12))
                        .padding(.horizontal, 16).padding(.top, 14)
                    }
                    .buttonStyle(.plain)
                }

                // Order at your table
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        Image(systemName: "table.furniture.fill").font(.title2).foregroundStyle(brand.primary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Order at your table").font(.title3.weight(.bold))
                            Text("Pick your pub, enter your table number, we bring it over.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.bottom, 10)
                    Text("Nearest pubs").font(.caption.weight(.bold)).foregroundStyle(.secondary).textCase(.uppercase)
                        .padding(.bottom, 2)
                    ForEach(Array(pubConfig.pubs.prefix(3).enumerated()), id: \.1.id) { i, p in
                        if i > 0 { Divider() }
                        NavigationLink(value: PubRoute.table(p.id)) { PubRow(pub: p, nearest: i == 0) }
                            .buttonStyle(.plain)
                    }
                    Divider()
                    NavigationLink(value: PubRoute.pubs) {
                        HStack {
                            Text("See all pubs").font(.subheadline.weight(.semibold)).foregroundStyle(brand.primary)
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 12).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                .shadow(color: .black.opacity(0.05), radius: 6, y: 2)
                .padding(.horizontal, 16).padding(.top, 16)

                // Today's deals
                HStack {
                    Text("Today's deals · \(state.todayName)").font(.title3.weight(.bold))
                    Spacer()
                    NavigationLink(value: PubRoute.deals) {
                        Text("All deals").font(.subheadline.weight(.semibold)).foregroundStyle(brand.primary)
                    }
                }
                .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 8)
                VStack(spacing: 12) {
                    ForEach(state.todaysDeals) { d in
                        NavigationLink(value: PubRoute.deal(d.id)) { DealCard(deal: d) }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)

                Text(pubConfig.homeBlurb)
                    .font(.footnote).foregroundStyle(.secondary)
                    .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 24)
            }
        }
        .background(brand.background)
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct PubRow: View {
    @Environment(\.brand) var brand
    var pub: Pub
    var nearest = false
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "mappin.circle.fill").font(.title2).foregroundStyle(brand.primary)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(pub.name), \(pub.area) · \(pub.distance)").font(.body.weight(.semibold))
                    .foregroundStyle(.primary).multilineTextAlignment(.leading)
                Text(pub.hours).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 6)
            if nearest { Badge(text: "Nearest", color: brand.primary) }
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 10)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

struct DealCard: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var deal: PubDeal
    var body: some View {
        let on = state.available(deal)
        HStack(spacing: 14) {
            PubPhoto(name: deal.photo, symbol: deal.symbol, width: 84, height: 84)
                .saturation(on ? 1 : 0)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(deal.name).font(.headline).foregroundStyle(.primary).multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    Text(deal.priceText).font(.headline.weight(.heavy)).foregroundStyle(on ? brand.primary : .secondary)
                }
                Text(deal.includes).font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if let n = deal.notIncluded {
                    Text(n).font(.caption.weight(.semibold)).foregroundStyle(Color(hex: 0xB3261E))
                        .multilineTextAlignment(.leading)
                }
                Badge(text: on ? "Available today" : "\(daysLabel(deal.days)) · not today",
                      color: on ? Color(hex: 0x1E8E3E) : .orange)
            }
        }
        .padding(12)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(on ? brand.accent.opacity(0.6) : Color.clear, lineWidth: 2))
        .shadow(color: .black.opacity(0.05), radius: 6, y: 2)
        .opacity(on ? 1 : 0.75)
        .contentShape(Rectangle())
    }
}

// MARK: - Pub picker + table number

struct PubPicker: View {
    @Environment(\.brand) var brand
    var body: some View {
        List {
            Section {
                ForEach(Array(pubConfig.pubs.enumerated()), id: \.1.id) { i, p in
                    NavigationLink(value: PubRoute.table(p.id)) { PubRow(pub: p, nearest: i == 0) }
                }
            } header: { Text("Nearest first") } footer: {
                Text("Distances from your current location (pretend GPS).")
            }
        }
        .navigationTitle("Choose a pub")
    }
}

struct TableEntry: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var order: TableOrder
    var pub: Pub
    @State private var table = ""
    @State private var go = false
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(pub.name).font(.title2.weight(.bold))
                    Text("\(pub.address) · \(pub.distance)").foregroundStyle(.secondary)
                    Text(pub.hours).font(.subheadline).foregroundStyle(.secondary)
                }
                Text("What's your table number?").font(.headline).padding(.top, 8)
                TextField("Table number", text: $table)
                    .keyboardType(.numberPad)
                    .focused($focused)
                    .font(.title2.weight(.semibold))
                    .padding(.horizontal, 16)
                    .frame(height: 60)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(focused ? brand.primary : Color.gray.opacity(0.3), lineWidth: 2))
                    .onChange(of: table) { table = String(table.filter(\.isNumber).prefix(3)) }
                Text("Or tap your table:").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                    ForEach(1...8, id: \.self) { n in
                        Button {
                            table = String(n)
                            focused = false
                        } label: {
                            Text("Table \(n)")
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .background(table == String(n) ? brand.primary : Color.white, in: RoundedRectangle(cornerRadius: 12))
                                .foregroundStyle(table == String(n) ? Color.white : Color.primary)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.25)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text("You'll find it on a little sign on your table. Any number works in this demo.")
                    .font(.footnote).foregroundStyle(.secondary)
                PrimaryButton("Start order", disabled: table.isEmpty) {
                    focused = false
                    order.start(pub, table: table)
                    go = true
                }
                .padding(.top, 6)
            }
            .padding(20)
        }
        .background(brand.background)
        .navigationTitle("Your table")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focused = false }
            }
        }
        .navigationDestination(isPresented: $go) { PubMenu() }
        .onAppear { if order.pub?.id == pub.id { table = order.table } }
    }
}

// MARK: - Menu

struct PubMenu: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    @EnvironmentObject var order: TableOrder
    @Environment(\.dismiss) var dismiss
    @State private var selected = "Deals"
    private let sections = ["Deals"] + PubCat.allCases.map(\.rawValue)

    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(order.pub?.name ?? "Menu").font(.headline)
                    HStack(spacing: 6) {
                        Text("Table \(order.table.isEmpty ? "–" : order.table)")
                        Text("·")
                        Button("Change table") { dismiss() }.font(.subheadline.weight(.semibold))
                    }
                    .font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(Color.white)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(sections, id: \.self) { s in
                            Button {
                                selected = s
                                withAnimation { proxy.scrollTo(s, anchor: .top) }
                            } label: {
                                Text(s).font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14).frame(height: 36)
                                    .foregroundStyle(selected == s ? brand.onPrimary : brand.primary)
                                    .background(selected == s ? brand.primary : brand.primary.opacity(0.1), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 8)
                }
                .background(Color.white)
                .overlay(alignment: .bottom) { Divider() }

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: []) {
                        Text("Deals · today (\(state.todayName))").font(.title3.weight(.bold))
                            .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 8).id("Deals")
                        VStack(spacing: 12) {
                            ForEach(state.todaysDeals) { d in
                                NavigationLink(value: PubRoute.deal(d.id)) { DealCard(deal: d) }.buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                        ForEach(PubCat.allCases, id: \.self) { c in
                            Text(c.rawValue).font(.title3.weight(.bold))
                                .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 4).id(c.rawValue)
                            VStack(spacing: 0) {
                                ForEach(pubConfig.items.filter { $0.cat == c }) { i in
                                    NavigationLink(value: PubRoute.item(i.id, nil)) { ItemRow(item: i) }.buttonStyle(.plain)
                                    Divider().padding(.leading, 16)
                                }
                            }
                            .background(Color.white)
                        }
                        Text("Prices include VAT. Adults need ID for alcohol. Allergen info: ask at the bar (or don't, it's a demo).")
                            .font(.footnote).foregroundStyle(.secondary).padding(20)
                    }
                }
            }
        }
        .background(brand.background)
        .navigationTitle("Menu")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: PubRoute.basket) {
                    Label("Your order (\(order.count))", systemImage: "bag")
                        .labelStyle(.titleAndIcon).font(.subheadline.weight(.semibold))
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if order.count > 0 {
                NavigationLink(value: PubRoute.basket) {
                    HStack {
                        Text("\(order.count)").font(.subheadline.weight(.bold))
                            .frame(width: 28, height: 28).background(.white.opacity(0.25), in: Circle())
                        Spacer()
                        Text("View your order").font(.headline)
                        Spacer()
                        Text(gbp(order.total)).font(.headline)
                    }
                    .foregroundStyle(brand.onPrimary)
                    .padding(.horizontal, 16).frame(height: 56)
                    .background(brand.primary, in: RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal, 16).padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                .background(.white)
            }
        }
    }
}

struct ItemRow: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var item: PubItem
    var body: some View {
        let deals = pubConfig.deals.filter { $0.itemIDs.contains(item.id) && state.available($0) }
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name).font(.body.weight(.semibold)).foregroundStyle(.primary).multilineTextAlignment(.leading)
                Text(item.desc).font(.subheadline).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
                HStack(spacing: 8) {
                    Text(gbp(item.price)).font(.body.weight(.semibold)).foregroundStyle(.primary)
                    if let n = item.note { Badge(text: n, color: .orange) }
                    if let d = deals.first { Badge(text: "Deal: \(d.priceText)", color: brand.primary, filled: true) }
                }
            }
            Spacer(minLength: 4)
            PubPhoto(name: item.photo, symbol: item.symbol, width: 84, height: 84)
        }
        .padding(16)
        .contentShape(Rectangle())
    }
}

// MARK: - Deals

struct DealsView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Today's deals · \(state.todayName)").font(.title3.weight(.bold)).padding(.horizontal, 20).padding(.top, 12)
                ForEach(state.todaysDeals) { d in
                    NavigationLink(value: PubRoute.deal(d.id)) { DealCard(deal: d) }.buttonStyle(.plain)
                        .padding(.horizontal, 16)
                }
                Text("Other days this week").font(.title3.weight(.bold)).padding(.horizontal, 20).padding(.top, 14)
                ForEach(state.otherDeals) { d in
                    NavigationLink(value: PubRoute.deal(d.id)) { DealCard(deal: d) }.buttonStyle(.plain)
                        .padding(.horizontal, 16)
                }
                Text("Deals are ordered from the menu once you've picked a pub and table. Prices per person.")
                    .font(.footnote).foregroundStyle(.secondary).padding(20)
            }
        }
        .background(brand.background)
        .navigationTitle("Deals")
    }
}

struct DealDetail: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    @EnvironmentObject var order: TableOrder
    var deal: PubDeal

    var body: some View {
        let on = state.available(deal)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PubPhoto(name: deal.photo, symbol: deal.symbol, height: 190, corner: 0).saturation(on ? 1 : 0)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(deal.name).font(.title2.weight(.bold))
                        Spacer()
                        Text(deal.priceText).font(.title2.weight(.heavy)).foregroundStyle(brand.primary)
                    }
                    Badge(text: on ? "Available today (\(state.todayName))" : "\(daysLabel(deal.days)) · not available today",
                          color: on ? Color(hex: 0x1E8E3E) : .orange, filled: true)
                    Label(deal.includes, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.primary).padding(.top, 4)
                    Label(deal.includesPint ? "Includes a pint" : "Does not include a pint",
                          systemImage: deal.includesPint ? "mug.fill" : "xmark.circle.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(deal.includesPint ? Color(hex: 0x1E8E3E) : Color(hex: 0xB3261E))
                    if let n = deal.notIncluded {
                        Label(n, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Color(hex: 0xB3261E))
                    }
                    Text(deal.terms).font(.footnote).foregroundStyle(.secondary).padding(.top, 4)
                }
                .padding(.horizontal, 20)

                Text(on ? "Choose your main" : "Included mains").font(.headline).padding(.horizontal, 20).padding(.top, 6)
                VStack(spacing: 0) {
                    ForEach(deal.itemIDs.compactMap(pubItem)) { i in
                        NavigationLink(value: order.pub == nil ? PubRoute.pubs : PubRoute.item(i.id, on ? deal.id : nil)) {
                            RowCell(title: i.name, subtitle: on ? "\(deal.name) · \(gbp(deal.price))" : "Menu price \(gbp(i.price))",
                                    trailing: nil)
                        }
                        .buttonStyle(.plain)
                        Divider().padding(.leading, 16)
                    }
                }
                .background(Color.white)
                if order.pub == nil {
                    NavigationLink(value: PubRoute.pubs) {
                        Text("Choose a pub to order")
                            .font(.headline).frame(maxWidth: .infinity, minHeight: 56)
                            .foregroundStyle(brand.onPrimary)
                            .background(brand.primary, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16).padding(.top, 8)
                } else if let p = order.pub {
                    Text("Ordering at \(p.name), table \(order.table).").font(.footnote).foregroundStyle(.secondary)
                        .padding(.horizontal, 20)
                }
            }
            .padding(.bottom, 24)
        }
        .background(brand.background)
        .navigationTitle(deal.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Item page

struct ItemView: View {
    @Environment(\.brand) var brand
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var state: DemoState
    @EnvironmentObject var order: TableOrder
    var item: PubItem
    var preselect: String?
    @State private var dealID: String? = nil
    @State private var drink: String? = nil
    @State private var qty = 1
    @State private var didInit = false
    @State private var needPub = false

    var deals: [PubDeal] { pubConfig.deals.filter { $0.itemIDs.contains(item.id) } }
    var chosen: PubDeal? { dealID.flatMap(pubDeal) }
    var unit: Double { chosen?.price ?? item.price }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                PubPhoto(name: item.photo, symbol: item.symbol, height: 230, corner: 0)
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.name).font(.title2.weight(.bold))
                    HStack(spacing: 8) {
                        Text(gbp(item.price)).font(.title3.weight(.semibold))
                        if let n = item.note { Badge(text: n, color: .orange) }
                        Text("\(item.kcal) kcal").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Text(item.desc).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 20)

                if !deals.isEmpty {
                    Text("Make it a deal").font(.headline).padding(.horizontal, 20).padding(.top, 10)
                    VStack(spacing: 0) {
                        ChoiceRow(title: "No deal, just the \(item.cat == .drinks ? "drink" : "main")",
                                  subtitle: gbp(item.price), selected: dealID == nil) { dealID = nil; drink = nil }
                        ForEach(deals) { d in
                            Divider().padding(.leading, 16)
                            if state.available(d) {
                                ChoiceRow(title: "\(d.name): \(d.includesPint ? "+ pint" : "deal") · \(gbp(d.price)) total",
                                          subtitle: d.includes + (d.notIncluded.map { " " + $0 } ?? ""),
                                          selected: dealID == d.id) {
                                    dealID = d.id
                                    drink = d.drinkChoices.first
                                }
                            } else {
                                RowCell(icon: "calendar.badge.exclamationmark", iconColor: .orange,
                                        title: "\(d.name) · \(d.priceText)", subtitle: "\(daysLabel(d.days)), not available today",
                                        chevron: false)
                            }
                        }
                    }
                    .background(Color.white)
                }

                if let d = chosen, !d.drinkChoices.isEmpty {
                    Text("Choose your drink (included)").font(.headline).padding(.horizontal, 20).padding(.top, 10)
                    VStack(spacing: 0) {
                        ForEach(d.drinkChoices, id: \.self) { c in
                            ChoiceRow(title: c, selected: drink == c) { drink = c }
                            Divider().padding(.leading, 16)
                        }
                    }
                    .background(Color.white)
                }

                HStack {
                    Text("Quantity").font(.headline)
                    Spacer()
                    Button { qty = max(1, qty - 1) } label: { Image(systemName: "minus.circle.fill").font(.title) }
                        .accessibilityLabel("Decrease quantity")
                    Text("\(qty)").font(.title3.weight(.bold)).frame(minWidth: 36)
                    Button { qty = min(9, qty + 1) } label: { Image(systemName: "plus.circle.fill").font(.title) }
                        .accessibilityLabel("Increase quantity")
                }
                .foregroundStyle(brand.primary)
                .padding(.horizontal, 20).padding(.top, 10)
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                PrimaryButton("Add to order · \(gbp(unit * Double(qty)))") {
                    guard order.pub != nil else { needPub = true; return }
                    var detail: String? = nil
                    if let d = chosen { detail = d.name + (drink.map { " with \($0)" } ?? "") }
                    order.add(OrderLine(name: item.name, detail: detail, unit: unit, qty: qty,
                                        photo: item.photo, symbol: item.symbol))
                    dismiss()
                }
                if order.pub == nil {
                    Text("Pick a pub and table first to order.").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .navigationDestination(isPresented: $needPub) { PubPicker() }
        .onAppear {
            guard !didInit else { return }
            didInit = true
            if let p = preselect, let d = pubDeal(p), state.available(d) { dealID = p; drink = d.drinkChoices.first }
        }
    }
}

// MARK: - Your order

struct YourOrder: View {
    @Environment(\.brand) var brand
    @Environment(\.popToRoot) var popToRoot
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var state: DemoState
    @EnvironmentObject var order: TableOrder
    @State private var placed: PlacedOrder?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Card {
                    RowCell(icon: "mappin.circle.fill", title: order.pub?.name ?? "No pub selected",
                            subtitle: order.pub.map { "\($0.address)" } ?? "Choose a pub to start", chevron: false)
                    Divider()
                    RowCell(icon: "number.circle.fill", title: "Table \(order.table.isEmpty ? "–" : order.table)",
                            subtitle: "We'll bring everything to this table", chevron: false)
                    Divider()
                    RowCell(icon: "creditcard.fill", title: "Payment", subtitle: "Visa •••• 4242 (pretend card)", chevron: false)
                }
                .padding(.top, 12)

                if order.lines.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "bag").font(.system(size: 48)).foregroundStyle(.secondary)
                        Text("Your order is empty").font(.headline)
                        Text("Add something from the menu.").foregroundStyle(.secondary)
                        SecondaryButton("Back to menu") { dismiss() }.padding(.horizontal, 40)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 30)
                } else {
                    Card {
                        Text("Items").font(.headline).padding(.bottom, 6)
                        ForEach(order.lines) { l in
                            HStack(spacing: 12) {
                                PubPhoto(name: l.photo, symbol: l.symbol, width: 52, height: 52, corner: 10)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(l.name).font(.body.weight(.semibold))
                                    if let d = l.detail { Text(d).font(.caption).foregroundStyle(.secondary) }
                                    Text(gbp(l.total)).font(.subheadline.weight(.semibold))
                                }
                                Spacer()
                                Button { order.change(l, by: -1) } label: { Image(systemName: "minus.circle").font(.title2) }
                                    .accessibilityLabel("Remove one \(l.name)")
                                Text("\(l.qty)").font(.headline).frame(minWidth: 22)
                                Button { order.change(l, by: 1) } label: { Image(systemName: "plus.circle").font(.title2) }
                                    .accessibilityLabel("Add one \(l.name)")
                            }
                            .foregroundStyle(brand.primary)
                            .padding(.vertical, 8)
                            Divider()
                        }
                        PriceLine(label: "Total", value: gbp(order.total), bold: true).padding(.top, 6)
                    }
                    Text("Nothing is charged and nobody will bring you a pint. It's a demo.")
                        .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 20)
                }
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Your order")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if !order.lines.isEmpty {
                BottomBar {
                    PrimaryButton("Place order", disabled: order.pub == nil) { place() }
                    Text("Total \(gbp(order.total))").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
        }
        .fullScreenCover(item: $placed) { o in
            ConfirmationView(title: "Order placed!",
                             message: "\(o.pub) is on it. We'll bring your order to table \(o.table) shortly.",
                             reference: o.id, amount: gbp(o.total), amountLabel: "Total") {
                placed = nil
                order.clear()
                popToRoot()
            }
        }
    }

    func place() {
        guard let p = order.pub else { return }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        let o = PlacedOrder(id: pubConfig.refPrefix + String(Int.random(in: 10000..<99999)), pub: p.name,
                            table: order.table, time: "Today, " + f.string(from: Date()), lines: order.lines)
        state.encode("placedOrders", state.placedOrders + [o])
        placed = o
    }
}

// MARK: - Account

struct PubAccount: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "person.crop.circle.fill").font(.system(size: 52)).foregroundStyle(brand.primary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pubConfig.memberName).font(.headline)
                        Text(pubConfig.loyalty).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 6)
            }
            Section {
                NavigationLink(value: PubRoute.orders) {
                    RowCell(icon: "bag.fill", title: "Your orders",
                            subtitle: state.placedOrders.isEmpty ? "No orders yet" : "\(state.placedOrders.count) placed in this demo",
                            chevron: false)
                }
                NavigationLink(value: PubRoute.info("allergens")) {
                    RowCell(icon: "leaf.fill", title: "Allergens & nutrition", chevron: false)
                }
                NavigationLink(value: PubRoute.info("help")) {
                    RowCell(icon: "questionmark.circle.fill", title: "Help", chevron: false)
                }
                NavigationLink(value: PubRoute.settings) {
                    RowCell(icon: "gearshape.fill", title: "Settings", chevron: false)
                }
            }
        }
        .navigationTitle("Account")
    }
}

struct OrdersView: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        List {
            if state.placedOrders.isEmpty {
                Text("No orders yet. Orders you place in this demo show up here.").foregroundStyle(.secondary)
            }
            ForEach(state.placedOrders.reversed()) { o in
                NavigationLink(value: PubRoute.order(o.id)) {
                    RowCell(title: "\(o.pub) · Table \(o.table)", subtitle: "\(o.time) · \(o.id)", trailing: gbp(o.total), chevron: false)
                }
            }
        }
        .navigationTitle("Your orders")
    }
}

struct OrderDetailView: View {
    @EnvironmentObject var state: DemoState
    var orderID: String
    var body: some View {
        List {
            if let o = state.placedOrders.first(where: { $0.id == orderID }) {
                Section {
                    PriceLine(label: "Pub", value: o.pub)
                    PriceLine(label: "Table", value: o.table)
                    PriceLine(label: "Placed", value: o.time)
                    PriceLine(label: "Reference", value: o.id)
                    PriceLine(label: "Status", value: "Brought to your table")
                }
                Section("Items") {
                    ForEach(o.lines) { l in PriceLine(label: "\(l.qty)× \(l.name)", value: gbp(l.total), info: l.detail) }
                    PriceLine(label: "Total", value: gbp(o.total), bold: true)
                }
            } else {
                Text("Order not found (demo data was reset).")
            }
        }
        .navigationTitle("Order")
    }
}

struct InfoPage: View {
    @Environment(\.brand) var brand
    var key: String
    var body: some View {
        let (title, text): (String, String) = key == "allergens"
            ? ("Allergens & nutrition", "Calories are shown on every item. Full allergen info is available from the bar staff, who will look at you blankly. This is a parody app: please don't rely on it for anything.")
            : ("Help", "Order at your table: pick your pub, type the number on your table, add items and tap Place order. Deals change by day of the week and are listed on the home screen and the Deals tab. Nothing is real, nothing is charged.")
        ScrollView {
            Text(text).padding(20).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(brand.background)
        .navigationTitle(title)
    }
}

struct PubSettings: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        DemoSettingsView {
            Section {
                Picker("Deals day", selection: Binding(get: { state["dayOverride"] ?? "auto" },
                                                       set: { state["dayOverride"] = $0 == "auto" ? nil : $0 })) {
                    Text("Today (auto)").tag("auto")
                    ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { d in Text(dayNames[d]).tag(String(d)) }
                }
                .frame(minHeight: 44)
            } header: { Text("Demo") } footer: {
                Text("Deals follow the real day of the week. Override only for testing; Reset demo data puts it back to auto.")
            }
        }
    }
}
