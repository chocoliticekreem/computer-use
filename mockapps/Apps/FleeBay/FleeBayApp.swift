// FondleBay: a parody online marketplace. Buy it now, receive it eventually (maybe).
import SwiftUI

let fleeBrand = Brand(name: "FondleBay", primary: Color(hex: 0x2F5FD0), accent: Color(hex: 0xE8A202),
                      background: Color(hex: 0xF5F6F8))
let fleeRainbow: [Color] = [Color(hex: 0xD93A3F), Color(hex: 0x2F5FD0), Color(hex: 0xE8A202), Color(hex: 0x7BAA1E)]

@main struct FleeBayApp: App {
    @StateObject var state = DemoState()
    var body: some Scene {
        WindowGroup {
            FleeRoot()
                .environmentObject(state)
                .environment(\.brand, fleeBrand)
                .tint(fleeBrand.primary)
        }
    }
}

struct FleeLogo: View {
    var size: CGFloat = 30
    var body: some View {
        HStack(spacing: -1) {
            ForEach(Array("fondleBay".enumerated()), id: \.offset) { i, ch in
                Text(String(ch)).foregroundStyle(fleeRainbow[min(i, 6) % 4])
            }
        }
        .font(.system(size: size, weight: .heavy, design: .rounded))
    }
}

struct Purchase: Identifiable, Hashable {
    var id: String
    var title: String
    var price: Double
    var postage: Double
    var seller: String
    var feedback: String
    var date: String
    var status: String
    var symbol: String
    var color: Color
    var stuck = false
}

let purchases: [Purchase] = [
    Purchase(id: "16-11823-49021", title: "Apple iPhone SE (3rd Gen) 64GB Black - Unlocked - Good condition",
             price: 189.00, postage: 3.49, seller: "phonez4less_99", feedback: "97.1% positive (1,204)",
             date: "Paid 14 Nov", status: "Not delivered — tracking stuck", symbol: "iphone.gen3", color: .black, stuck: true),
    Purchase(id: "16-11650-20334", title: "Vintage Nokia-ish 3310 Brick Phone - Indestructible",
             price: 24.99, postage: 2.99, seller: "retro_rob_uk", feedback: "100% positive (88)",
             date: "Paid 2 Nov", status: "Delivered 6 Nov", symbol: "candybarphone", color: .gray),
    Purchase(id: "16-11402-88811", title: "USB-C Cable 2m Braided (Pack of 3)",
             price: 7.49, postage: 0, seller: "cablekingdom", feedback: "99.4% positive (52,310)",
             date: "Paid 21 Oct", status: "Delivered 23 Oct", symbol: "cable.connector", color: .blue),
    Purchase(id: "16-11291-10027", title: "Lego-ish Millennium Pigeon Set - Complete, box slightly sad",
             price: 64.00, postage: 5.99, seller: "brickbybrick_ltd", feedback: "99.8% positive (3,221)",
             date: "Paid 9 Oct", status: "Delivered 13 Oct", symbol: "bird.fill", color: .orange),
]

let stuckTracking: [TrackingEvent] = [
    TrackingEvent(title: "Tracking hasn't updated in 9 days", detail: "Estimated delivery was Tue 18 – Thu 20 Nov", time: "Today", done: true, warning: true),
    TrackingEvent(title: "Parcel is having a little rest at our hub", detail: "Big Package Hub, Hinckley-ish", time: "Wed 19 Nov, 03:12"),
    TrackingEvent(title: "In transit to local depot", time: "Mon 17 Nov, 21:40"),
    TrackingEvent(title: "Parcel received by Big Package", detail: "Dropped off at ParcelNook, Croydon", time: "Sat 15 Nov, 16:05"),
    TrackingEvent(title: "Seller dispatched your item", detail: "Sent with FondleBay Simple Delivery via Big Package · NV4826 1193 0057", time: "Sat 15 Nov, 10:22"),
    TrackingEvent(title: "Order paid", time: "Fri 14 Nov, 22:47"),
]

enum FleeRoute: Hashable { case purchases, purchase(String), chat, inr(String), settings, watchlist }

final class FleeNav: ObservableObject {
    @Published var home: [FleeRoute] = []
    @Published var my: [FleeRoute] = []
    @Published var inbox: [FleeRoute] = []
}

struct FleeRoot: View {
    @StateObject var nav = FleeNav()
    @State private var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $nav.home) { FleeHome().navigationDestination(for: FleeRoute.self, destination: dest) }
                .environment(\.popToRoot, { nav.home = [] })
                .tabItem { Label("Home", systemImage: "house.fill") }.tag(0)
            NavigationStack(path: $nav.my) { MyFleeBay().navigationDestination(for: FleeRoute.self, destination: dest) }
                .environment(\.popToRoot, { nav.my = [.purchases] })
                .tabItem { Label("My FondleBay", systemImage: "person.fill") }.tag(1)
            NavigationStack { SellingView() }
                .tabItem { Label("Selling", systemImage: "tag.fill") }.tag(2)
            NavigationStack(path: $nav.inbox) { InboxView().navigationDestination(for: FleeRoute.self, destination: dest) }
                .environment(\.popToRoot, { nav.inbox = [] })
                .tabItem { Label("Inbox", systemImage: "envelope.fill") }.tag(3)
        }
        .environmentObject(nav)
    }

    @ViewBuilder func dest(_ r: FleeRoute) -> some View {
        switch r {
        case .purchases: PurchasesView()
        case .purchase(let id): PurchaseDetail(p: purchases.first { $0.id == id }!)
        case .chat: SellerChat()
        case .inr(let id): NotReceivedView(p: purchases.first { $0.id == id }!)
        case .settings: DemoSettingsView()
        case .watchlist: WatchlistView()
        }
    }
}

// MARK: - Home

struct FleeHome: View {
    @Environment(\.brand) var brand
    @State private var query = ""
    let deals: [(String, Double, Double, String, Color)] = [
        ("Robot Hoover That Mostly Avoids Stairs", 89.99, 219.99, "fan.fill", .teal),
        ("Noise Cancelling Headphones (Cancels Most Noise)", 59.00, 129.00, "headphones", .indigo),
        ("Air Fryer XXL - Fries Air", 39.99, 99.99, "flame.fill", .orange),
        ("Smart Watch - Tells Time, Judges Steps", 24.99, 79.99, "applewatch", .pink),
    ]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    FleeLogo(size: 32)
                    Spacer()
                    Image(systemName: "bell").font(.title3)
                    Image(systemName: "cart").font(.title3).padding(.leading, 12)
                }
                .padding(.horizontal, 16).padding(.top, 6)
                SearchField(placeholder: "Search for anything", text: $query).padding(.horizontal, 16)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(["Saved", "Electronics", "Motors", "Fashion", "Collectables", "Home & Garden", "Deals"], id: \.self) { c in
                            Text(c).font(.subheadline.weight(.semibold)).padding(.horizontal, 14).padding(.vertical, 9)
                                .background(Capsule().stroke(Color.gray.opacity(0.4)))
                        }
                    }
                    .padding(.horizontal, 16)
                }
                ZStack(alignment: .leading) {
                    LinearGradient(colors: [Color(hex: 0xFFE7A6), Color(hex: 0xFFC94D)], startPoint: .leading, endPoint: .trailing)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Refurbished, for less").font(.title2.weight(.heavy))
                        Text("Like new-ish. Up to 70% off. Smells faintly of previous owner.").font(.subheadline)
                        Text("Shop now").font(.subheadline.weight(.bold)).padding(.horizontal, 14).padding(.vertical, 8)
                            .background(.black, in: Capsule()).foregroundStyle(.white).padding(.top, 4)
                    }
                    .padding(18)
                }
                .frame(height: 160).clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal, 16)
                SectionHeader(title: "Daily Deals", action: "See all")
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                    ForEach(deals, id: \.0) { d in
                        VStack(alignment: .leading, spacing: 6) {
                            SymbolTile(symbol: d.3, color: d.4, size: 150).frame(maxWidth: .infinity)
                            Text(d.0).font(.subheadline).lineLimit(2)
                            Text(gbp(d.1)).font(.headline)
                            HStack(spacing: 4) {
                                Text("RRP \(gbp(d.2))").strikethrough().foregroundStyle(.secondary)
                                Text("\(Int((1 - d.1 / d.2) * 100))% off").foregroundStyle(.red)
                            }
                            .font(.caption)
                            Text("Free postage").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 20)
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - My FondleBay / purchases

struct MyFleeBay: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "person.crop.circle.fill").font(.system(size: 50)).foregroundStyle(fleeBrand.primary)
                    VStack(alignment: .leading) {
                        Text("tom_e_rowe").font(.title3.weight(.bold))
                        Text("(214) ★ · Member since 2014").foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            Section("Shopping") {
                NavigationLink(value: FleeRoute.purchases) {
                    RowCell(icon: "bag.fill", title: "Purchases", subtitle: state.flag("inr") ? "1 open request" : "1 item needs attention", chevron: false)
                }
                NavigationLink(value: FleeRoute.watchlist) { RowCell(icon: "heart.fill", title: "Watchlist", subtitle: "3 items", chevron: false) }
                RowCell(icon: "magnifyingglass", title: "Saved searches", chevron: false)
                RowCell(icon: "clock.arrow.circlepath", title: "Recently viewed", chevron: false)
            }
            Section("Account") {
                RowCell(icon: "creditcard.fill", title: "Payments", subtitle: "Visa •••• 4242", chevron: false)
                RowCell(icon: "questionmark.circle.fill", title: "Help & contact", chevron: false)
                NavigationLink(value: FleeRoute.settings) { RowCell(icon: "gearshape.fill", title: "Settings", chevron: false) }
            }
        }
        .navigationTitle("My FondleBay")
    }
}

struct WatchlistView: View {
    var body: some View {
        List {
            RowCell(icon: "camera.fill", title: "Film Camera, Untested, Probably Works", subtitle: "£45.00 · 2 bids · 1h 12m left", chevron: false)
            RowCell(icon: "gamecontroller.fill", title: "GameCube-ish Console Bundle", subtitle: "£80.00 · Buy it now", chevron: false)
            RowCell(icon: "bicycle", title: "Road Bike 54cm (One Careful Owner)", subtitle: "£210.00 · 11 watchers", chevron: false)
        }
        .navigationTitle("Watchlist")
    }
}

struct PurchasesView: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        List {
            ForEach(purchases) { p in
                NavigationLink(value: FleeRoute.purchase(p.id)) {
                    HStack(alignment: .top, spacing: 14) {
                        SymbolTile(symbol: p.symbol, color: p.color, size: 72)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(p.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                            Text("\(gbp(p.price + p.postage)) · \(p.date)").font(.subheadline).foregroundStyle(.secondary)
                            if p.stuck && state.flag("inr") {
                                Text("Request open — seller has 3 business days to respond").font(.subheadline.weight(.semibold))
                                    .foregroundStyle(fleeBrand.primary)
                            } else {
                                Text(p.status).font(.subheadline.weight(.semibold))
                                    .foregroundStyle(p.stuck ? Color.red : Color.green)
                            }
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Purchases")
    }
}

struct PurchaseDetail: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var p: Purchase
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    SymbolTile(symbol: p.symbol, color: p.color, size: 90)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(p.title).font(.headline)
                        Text("\(gbp(p.price)) + \(p.postage == 0 ? "Free postage" : gbp(p.postage) + " postage")").foregroundStyle(.secondary)
                        Text("Order no. \(p.id)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16).padding(.top, 12)

                if p.stuck {
                    if let ref = state["inr.ref"] {
                        InfoBanner(icon: "checkmark.seal.fill", title: "Request open · \(ref)",
                                   message: "You told us you didn't receive this item. The seller has 3 business days to respond, then you can ask FondleBay to step in.",
                                   color: brand.primary)
                    } else {
                        InfoBanner(icon: "exclamationmark.triangle.fill", title: "Not delivered — tracking stuck",
                                   message: "Estimated delivery was Tue 18 – Thu 20 Nov. You can contact the seller or tell us you didn't receive it.",
                                   color: .red)
                    }
                    InfoBanner(icon: "shippingbox.fill", title: "Simple Delivery",
                               message: "This item was sent with FondleBay Simple Delivery via Big Package. You're covered by the FondleBay Money Back Guarantee.",
                               color: brand.primary)
                }

                Card(padding: 0) {
                    if p.stuck {
                        NavigationLink(value: FleeRoute.inr(p.id)) {
                            RowCell(icon: "shippingbox.and.arrow.backward.fill", iconColor: .red, title: "I didn't receive it",
                                    subtitle: "Open a request to get your money back")
                        }.buttonStyle(.plain)
                        Divider()
                    }
                    NavigationLink(value: FleeRoute.chat) {
                        RowCell(icon: "message.fill", title: "Contact seller", subtitle: "\(p.seller) · \(p.feedback)")
                    }.buttonStyle(.plain)
                    Divider()
                    RowCell(icon: "doc.text", title: "View order details", chevron: false)
                    Divider()
                    RowCell(icon: "arrow.uturn.left", title: "Return this item", chevron: false)
                }

                if p.stuck {
                    Card {
                        HStack {
                            Text("Tracking").font(.headline)
                            Spacer()
                            Text("Big Package · NV4826 1193 0057").font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                        .padding(.bottom, 12)
                        TrackingTimeline(events: stuckTracking)
                    }
                }
                Card {
                    PriceLine(label: "Item price", value: gbp(p.price))
                    PriceLine(label: "Postage", value: p.postage == 0 ? "Free" : gbp(p.postage))
                    Divider().padding(.vertical, 4)
                    PriceLine(label: "Order total", value: gbp(p.price + p.postage), bold: true)
                    PriceLine(label: "Paid with", value: "Visa •••• 4242")
                }
            }
            .padding(.bottom, 24)
        }
        .background(brand.background)
        .navigationTitle("Order details")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct SellerChat: View {
    var body: some View {
        ChatView(key: "chat.seller", title: "phonez4less_99", seed: [
            ChatMessage(text: "Hi, has my iPhone SE been sent? Tracking hasn't moved since the 19th.", mine: true, time: "Fri 21 Nov 09:14"),
            ChatMessage(text: "hi yes sent with nevri, they are a bit slow sometimes. give it few more days mate", mine: false, time: "Fri 21 Nov 17:52"),
            ChatMessage(text: "It's now a week late. Can you chase Big Package please?", mine: true, time: "Mon 24 Nov 08:30"),
            ChatMessage(text: "will check 👍", mine: false, time: "Tue 25 Nov 23:01"),
        ], header: AnyView(
            HStack(spacing: 12) {
                SymbolTile(symbol: "iphone.gen3", color: .black, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Apple iPhone SE (3rd Gen) 64GB Black").font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text("£192.49 · Not delivered").font(.caption).foregroundStyle(.red)
                }
                Spacer()
            }
            .padding(12).background(.white).overlay(alignment: .bottom) { Divider() }
        ))
    }
}

// MARK: - Item not received

struct NotReceivedView: View {
    @Environment(\.brand) var brand
    @Environment(\.popToRoot) var popToRoot
    @EnvironmentObject var state: DemoState
    var p: Purchase
    @State private var reason: String?
    @State private var details = ""
    @State private var done = false

    let reasons = [
        ("Tracking hasn't updated", "The parcel seems to be stuck in transit"),
        ("Tracking says delivered, but it's not here", "Checked with neighbours and the bins"),
        ("I haven't received it yet", "It's past the estimated delivery date"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    SymbolTile(symbol: p.symbol, color: p.color, size: 52)
                    Text(p.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                }
                .padding(.horizontal, 16).padding(.top, 12)
                Text("What's happening with your item?").font(.title3.weight(.bold)).padding(.horizontal, 16).padding(.top, 6)
                Card(padding: 0) {
                    ForEach(reasons, id: \.0) { r in
                        ChoiceRow(title: r.0, subtitle: r.1, selected: reason == r.0) { reason = r.0 }
                        Divider().padding(.leading, 56)
                    }
                }
                Text("Tell the seller more (optional)").font(.headline).padding(.horizontal, 16).padding(.top, 6)
                TextBox(placeholder: "e.g. Tracking has been stuck at the Big Package hub since 19 Nov.", text: $details)
                Text("What would you like?").font(.headline).padding(.horizontal, 16).padding(.top, 6)
                Card(padding: 0) { ChoiceRow(title: "Refund", subtitle: "\(gbp(p.price + p.postage)) to Visa •••• 4242", selected: true) {} }
                Text("The seller has 3 business days to resolve this. If they don't, you can ask FondleBay to step in and help. You're covered by the FondleBay Money Back Guarantee.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 20)
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("I didn't receive it")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                PrimaryButton("Submit", disabled: reason == nil) {
                    _ = state.ref("inr", prefix: "5-", digits: 10)
                    state["inr.ref"] = state["ref.inr"]
                    state.setFlag("inr")
                    done = true
                }
            }
        }
        .fullScreenCover(isPresented: $done) {
            ConfirmationView(title: "Request opened",
                             message: "We've let phonez4less_99 know you didn't receive your item. They have 3 business days to respond.",
                             reference: state["inr.ref"], amount: gbp(p.price + p.postage), amountLabel: "Requested refund") {
                done = false
                popToRoot()
            }
        }
    }
}

// MARK: - Selling + inbox

struct SellingView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "tag.circle.fill").font(.system(size: 80)).foregroundStyle(fleeBrand.primary).padding(.top, 40)
                Text("Turn clutter into cash").font(.title2.weight(.bold))
                Text("List your first item in minutes. Fees apply. Buyers may haggle aggressively.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary).padding(.horizontal, 30)
                PrimaryButton("List an item") {}.padding(.horizontal, 30)
            }
        }
        .navigationTitle("Selling")
    }
}

struct InboxView: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        List {
            Section("Messages") {
                NavigationLink(value: FleeRoute.chat) {
                    RowCell(icon: "person.crop.circle.fill", title: "phonez4less_99",
                            subtitle: (state.decode("chat.seller", as: [ChatMessage].self)?.last?.text) ?? "will check 👍", chevron: false)
                }
            }
            Section("Notifications") {
                RowCell(icon: "bell.fill", title: "Your item is running late", subtitle: "Apple iPhone SE (3rd Gen) 64GB Black", chevron: false)
                RowCell(icon: "heart.fill", title: "Price drop on your Watchlist", subtitle: "Road Bike 54cm now £210.00", chevron: false)
                RowCell(icon: "star.fill", title: "Leave feedback for retro_rob_uk", chevron: false)
            }
        }
        .navigationTitle("Inbox")
    }
}
