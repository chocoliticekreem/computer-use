// Strippd: a parody second-hand clothes marketplace. Pre-loved, post-lost.
import SwiftUI

let ventBrand = Brand(name: "Strippd", primary: Color(hex: 0x0E8A93), accent: Color(hex: 0xF26B5B),
                      background: Color(hex: 0xF5F6F6))

@main struct VentedApp: App {
    @StateObject var state = DemoState()
    var body: some Scene {
        WindowGroup {
            VentRoot()
                .environmentObject(state)
                .environment(\.brand, ventBrand)
                .tint(ventBrand.primary)
        }
    }
}

struct VentItem: Identifiable, Hashable {
    var id: String { title }
    var title: String
    var brand: String
    var size: String
    var price: Double
    var symbol: String
    var color: Color
    var likes: Int
    var protection: Double { ((price * 0.05 + 0.70) * 100).rounded() / 100 }
}

let feed: [VentItem] = [
    VentItem(title: "Oversized hoodie, worn twice", brand: "Nike-ish", size: "L", price: 14.00, symbol: "tshirt.fill", color: .gray, likes: 31),
    VentItem(title: "Mom jeans, very mom", brand: "Levi-ish", size: "W28", price: 18.50, symbol: "figure.stand", color: .blue, likes: 12),
    VentItem(title: "Puffer jacket (puffs)", brand: "North Face-ish", size: "M", price: 45.00, symbol: "snowflake", color: .black, likes: 58),
    VentItem(title: "Trainers, mild crease", brand: "New Balance-ish", size: "UK 9", price: 32.00, symbol: "shoeprints.fill", color: .orange, likes: 22),
    VentItem(title: "Linen shirt, summer vibes", brand: "Zara-ish", size: "S", price: 9.00, symbol: "sun.max.fill", color: .yellow, likes: 7),
    VentItem(title: "Bucket hat, bucket included", brand: "Kangol-ish", size: "One size", price: 6.00, symbol: "cloud.sun.fill", color: .green, likes: 19),
]

enum VentRoute: Hashable { case purchases, order, issue, notReceived, settings, chat }

final class VentNav: ObservableObject { @Published var profile: [VentRoute] = []; @Published var inbox: [VentRoute] = [] }

struct VentRoot: View {
    @StateObject var nav = VentNav()
    @State private var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { VentHome() }
                .tabItem { Label("Home", systemImage: "house.fill") }.tag(0)
            NavigationStack { VentSell() }
                .tabItem { Label("Sell", systemImage: "plus.circle.fill") }.tag(1)
            NavigationStack(path: $nav.inbox) { VentInbox().navigationDestination(for: VentRoute.self, destination: dest) }
                .tabItem { Label("Inbox", systemImage: "envelope.fill") }.tag(2)
            NavigationStack(path: $nav.profile) { VentProfile().navigationDestination(for: VentRoute.self, destination: dest) }
                .environment(\.popToRoot, { nav.profile = [.purchases] })
                .tabItem { Label("Profile", systemImage: "person.fill") }.tag(3)
        }
    }

    @ViewBuilder func dest(_ r: VentRoute) -> some View {
        switch r {
        case .purchases: VentPurchases()
        case .order: VentOrderDetail()
        case .issue: IssueView()
        case .notReceived: NotReceivedForm()
        case .settings: DemoSettingsView()
        case .chat:
            ChatView(key: "chat.seller", title: "vintage_vibes_ldn", seed: [
                ChatMessage(text: "Hiya! Jacket's posted with Big Package today 💚", mine: false, time: "Mon 23 Nov 14:02"),
                ChatMessage(text: "Amazing, thank you!", mine: true, time: "Mon 23 Nov 14:10"),
            ])
        }
    }
}

// MARK: - Home + sell

struct VentHome: View {
    @Environment(\.brand) var brand
    @State private var q = ""
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Strippd").font(.system(size: 32, weight: .heavy, design: .serif)).foregroundStyle(brand.primary)
                    Spacer()
                    Image(systemName: "bell").font(.title3)
                }
                .padding(.horizontal, 16).padding(.top, 6)
                SearchField(placeholder: "Search for items or members", text: $q).padding(.horizontal, 16)
                ZStack(alignment: .leading) {
                    LinearGradient(colors: [brand.primary, Color(hex: 0x4FC3C9)], startPoint: .leading, endPoint: .trailing)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Sell the clothes off your back.").font(.title3.weight(.bold))
                        Text("Sell it. No selling fees. We take it from the buyer instead.").font(.subheadline)
                    }
                    .foregroundStyle(.white).padding(18)
                }
                .frame(height: 110).clipShape(RoundedRectangle(cornerRadius: 14)).padding(.horizontal, 16)
                SectionHeader(title: "Newsfeed")
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                    ForEach(feed) { i in
                        VStack(alignment: .leading, spacing: 4) {
                            ZStack(alignment: .bottomTrailing) {
                                SymbolTile(symbol: i.symbol, color: i.color, size: 170).frame(maxWidth: .infinity)
                                HStack(spacing: 3) { Image(systemName: "heart"); Text("\(i.likes)") }
                                    .font(.caption.weight(.semibold)).padding(6)
                                    .background(.white, in: Capsule()).padding(8)
                            }
                            Text(i.brand).font(.subheadline.weight(.semibold))
                            Text("\(i.size) · \(i.title)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            Text(gbp(i.price)).font(.subheadline)
                            Text("\(gbp(i.price + i.protection)) incl. Buyer Protection").font(.caption).foregroundStyle(brand.primary)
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

struct VentSell: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.on.rectangle.fill").font(.system(size: 70)).foregroundStyle(ventBrand.primary)
            Text("Sell an item").font(.title2.weight(.bold))
            Text("Snap a photo, add a description, pretend it's barely worn.").foregroundStyle(.secondary)
                .multilineTextAlignment(.center).padding(.horizontal, 30)
            PrimaryButton("Upload photos") {}.padding(.horizontal, 30)
        }
        .navigationTitle("Sell")
    }
}

// MARK: - Profile + purchases

struct VentProfile: View {
    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "person.crop.circle.fill").font(.system(size: 54)).foregroundStyle(ventBrand.primary)
                    VStack(alignment: .leading) {
                        Text("tom.e.rowe").font(.title3.weight(.bold))
                        Text("★★★★★ (23 reviews) · London").foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            Section {
                NavigationLink(value: VentRoute.purchases) {
                    RowCell(icon: "bag.fill", title: "My orders", subtitle: "Purchases and sales", chevron: false)
                }
                RowCell(icon: "heart.fill", title: "Favourite items", chevron: false)
                RowCell(icon: "wallet.pass.fill", title: "Balance", subtitle: "£0.00", chevron: false)
                RowCell(icon: "questionmark.circle.fill", title: "Help Centre", chevron: false)
                NavigationLink(value: VentRoute.settings) { RowCell(icon: "gearshape.fill", title: "Settings", chevron: false) }
            }
        }
        .navigationTitle("Profile")
    }
}

func jacketStatus(_ s: DemoState) -> (String, Color) {
    s.flag("dispute") ? ("Issue reported · We're looking into it", ventBrand.accent)
                      : ("Shipped, 2 days left to report a problem", ventBrand.primary)
}

struct VentPurchases: View {
    @EnvironmentObject var state: DemoState
    @State private var seg = "Purchased"
    var body: some View {
        VStack(spacing: 0) {
            Picker("Orders", selection: $seg) {
                Text("Purchased").tag("Purchased")
                Text("Sold").tag("Sold")
            }
            .pickerStyle(.segmented).padding(16)
            List {
                if seg == "Purchased" {
                    NavigationLink(value: VentRoute.order) {
                        orderRow("Carhartt jacket", "Detroit-style, brown, size M · £38.00", "tshirt.fill", .brown,
                                 jacketStatus(state).0, jacketStatus(state).1)
                    }
                    orderRow("Doc Martens-ish boots", "UK 7 · £42.00", "shoeprints.fill", .black, "Completed · 12 Nov", .secondary)
                    orderRow("Striped Breton top", "S · £7.50", "tshirt.fill", .indigo, "Completed · 2 Nov", .secondary)
                } else {
                    Text("You haven't sold anything yet.").foregroundStyle(.secondary)
                }
            }
            .listStyle(.plain)
        }
        .navigationTitle("My orders")
        .navigationBarTitleDisplayMode(.inline)
    }

    func orderRow(_ t: String, _ sub: String, _ sym: String, _ c: Color, _ status: String, _ sc: Color) -> some View {
        HStack(spacing: 14) {
            SymbolTile(symbol: sym, color: c, size: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(t).font(.headline)
                Text(sub).font(.subheadline).foregroundStyle(.secondary)
                Text(status).font(.subheadline.weight(.semibold)).foregroundStyle(sc)
            }
        }
        .padding(.vertical, 6)
    }
}

struct VentOrderDetail: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    @State private var okTapped = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    SymbolTile(symbol: "tshirt.fill", color: .brown, size: 84)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Carhartt jacket").font(.title3.weight(.bold))
                        Text("Detroit-style, brown, size M").foregroundStyle(.secondary)
                        Text("Seller: vintage_vibes_ldn").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16).padding(.top, 12)

                if let ref = state["dispute.ref"] {
                    InfoBanner(icon: "checkmark.seal.fill", title: "Issue reported · \(ref)",
                               message: "Your payment is on hold. Our team will review the case within 2 days.", color: brand.accent)
                } else {
                    InfoBanner(icon: "clock.fill", title: "Shipped, 2 days left to report a problem",
                               message: "If something's wrong, tell us before Sun 30 Nov. After that, the order completes and the seller gets paid.",
                               color: brand.primary)
                }

                Card {
                    Text("Shipping").font(.headline).padding(.bottom, 10)
                    TrackingTimeline(events: [
                        TrackingEvent(title: "Expected delivery: Wed 25 – Thu 26 Nov", time: "Overdue", warning: true),
                        TrackingEvent(title: "Out for delivery (spiritually)", detail: "Big Package driver Kev", time: "Wed 25 Nov, 07:58"),
                        TrackingEvent(title: "Parcel dropped off by seller", detail: "Big Package ParcelNook, Hackney", time: "Mon 23 Nov, 16:21"),
                        TrackingEvent(title: "Order placed", time: "Mon 23 Nov, 11:40"),
                    ])
                }

                Card {
                    PriceLine(label: "Item", value: gbp(38.00))
                    PriceLine(label: "Buyer Protection fee", value: gbp(2.60))
                    PriceLine(label: "Postage (Big Package)", value: gbp(2.89))
                    Divider().padding(.vertical, 4)
                    PriceLine(label: "Total paid", value: gbp(43.49), bold: true)
                }

                Card(padding: 0) {
                    NavigationLink(value: VentRoute.chat) {
                        RowCell(icon: "message.fill", title: "Message seller", subtitle: "vintage_vibes_ldn")
                    }.buttonStyle(.plain)
                }
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Order")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if state["dispute.ref"] == nil {
                BottomBar {
                    NavigationLink(value: VentRoute.issue) {
                        Text("I have an issue").font(.headline).frame(maxWidth: .infinity, minHeight: 54)
                            .foregroundStyle(brand.primary)
                            .background(RoundedRectangle(cornerRadius: 14).stroke(brand.primary, lineWidth: 2))
                    }.buttonStyle(.plain)
                    PrimaryButton(okTapped ? "Thanks! (demo: nothing happens)" : "Everything is OK") { okTapped = true }
                }
            }
        }
    }
}

struct IssueView: View {
    var body: some View {
        List {
            Section {
                NavigationLink(value: VentRoute.notReceived) {
                    RowCell(icon: "shippingbox.fill", title: "Parcel not received", subtitle: "It hasn't arrived or tracking is stuck", chevron: false)
                }
                RowCell(icon: "exclamationmark.bubble.fill", title: "Item not as described", chevron: false)
                RowCell(icon: "bandage.fill", title: "Item is damaged", chevron: false)
                RowCell(icon: "arrow.left.arrow.right", title: "Wrong item received", chevron: false)
            } header: {
                Text("What's the issue?").font(.headline).foregroundStyle(.primary).textCase(nil)
            }
        }
        .navigationTitle("I have an issue")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct NotReceivedForm: View {
    @Environment(\.brand) var brand
    @Environment(\.popToRoot) var popToRoot
    @EnvironmentObject var state: DemoState
    @State private var text = ""
    @State private var done = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Parcel not received").font(.title2.weight(.bold)).padding(.horizontal, 16).padding(.top, 12)
                Text("Tell us what happened. We'll pause the payment to the seller while we look into it.")
                    .foregroundStyle(.secondary).padding(.horizontal, 16)
                Text("Describe the problem").font(.headline).padding(.horizontal, 16).padding(.top, 6)
                TextBox(placeholder: "e.g. Tracking says out for delivery since 25 Nov but nothing arrived.", text: $text)
                PhotoPlaceholder(label: "Add a screenshot of tracking (optional)")
                InfoBanner(icon: "shield.lefthalf.filled", title: "Buyer Protection",
                           message: "You're covered: if the parcel is lost, you'll get a full refund of £43.49.", color: brand.primary)
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Report a problem")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                PrimaryButton("Submit", disabled: text.trimmingCharacters(in: .whitespaces).count < 3) {
                    state["dispute.ref"] = state.ref("dispute", prefix: "VN-", digits: 6)
                    state.setFlag("dispute")
                    done = true
                }
            }
        }
        .fullScreenCover(isPresented: $done) {
            ConfirmationView(title: "Dispute opened",
                             message: "We've paused the payment to vintage_vibes_ldn. Our team will get back to you within 2 days.",
                             reference: state["dispute.ref"], amount: gbp(43.49), amountLabel: "Covered amount") {
                done = false
                popToRoot()
            }
        }
    }
}

struct VentInbox: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        List {
            NavigationLink(value: VentRoute.chat) {
                RowCell(icon: "person.crop.circle.fill", title: "vintage_vibes_ldn",
                        subtitle: state.decode("chat.seller", as: [ChatMessage].self)?.last?.text ?? "Amazing, thank you!", chevron: false)
            }
            RowCell(icon: "bell.fill", title: "Strippd Team", subtitle: "2 days left to report a problem with your order", chevron: false)
        }
        .navigationTitle("Inbox")
    }
}
