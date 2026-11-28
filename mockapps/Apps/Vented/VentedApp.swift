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
    var photo: String
    var condition: String
    var seller: String
    var avatar: String
    var likes: Int
    var protection: Double { ((price * 0.05 + 0.70) * 100).rounded() / 100 }
}

let feed: [VentItem] = [
    VentItem(title: "Workwear jacket, proper vintage", brand: "Carhartt-ish", size: "M", price: 38.00, photo: "workwear-jacket",
             condition: "Very good", seller: "vintage_vibes_ldn", avatar: "avatar-2", likes: 58),
    VentItem(title: "Straight leg jeans, faded", brand: "Levi-ish", size: "W30 L32", price: 18.50, photo: "denim-jeans",
             condition: "Good", seller: "denim.doctor", avatar: "avatar-3", likes: 31),
    VentItem(title: "Fair-isle knit jumper", brand: "Hand-knitted by Nan", size: "L", price: 22.00, photo: "knit-jumper",
             condition: "New without tags", seller: "cosy.club", avatar: "avatar-4", likes: 44),
    VentItem(title: "Boutique summer dress", brand: "Zara-ish", size: "S / UK 8", price: 15.00, photo: "dress",
             condition: "New with tags", seller: "rails_and_rails", avatar: "avatar-2", likes: 27),
    VentItem(title: "Canvas trainers, mild grass", brand: "Converse-ish", size: "UK 9", price: 24.00, photo: "trainers",
             condition: "Good", seller: "sole.searcher", avatar: "avatar-1", likes: 19),
    VentItem(title: "Red canvas tote, beach-tested", brand: "Unbranded", size: "One size", price: 6.00, photo: "tote-bag",
             condition: "Satisfactory", seller: "tote.ally", avatar: "avatar-3", likes: 12),
]

/// A real photo, cropped to fill a fixed frame. (Strippd's own copy, not the shared kit.)
struct VentPhoto: View {
    var name: String
    var width: CGFloat? = nil
    var height: CGFloat
    var corner: CGFloat = 10
    var body: some View {
        Color.gray.opacity(0.15)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .overlay(Image(name).resizable().scaledToFill())
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: corner))
    }
}

struct VentAvatar: View {
    var name: String
    var size: CGFloat = 40
    var body: some View {
        Image(name).resizable().scaledToFill().frame(width: size, height: size).clipShape(Circle())
            .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
    }
}

enum VentRoute: Hashable {
    case purchases, order, issue, notReceived, settings, chat
    case item(String), favourites, balance, help, pastOrder(String), otherIssue(String), team, sellerChat(String)
}

final class VentNav: ObservableObject {
    @Published var profile: [VentRoute] = []; @Published var inbox: [VentRoute] = []
    @Published var home: [VentRoute] = []; @Published var tab = 0
}

/// Favourites persist in DemoState ("fav.<title>" = "1"/"0"); the jumper starts favourited.
func ventIsFav(_ s: DemoState, _ t: String) -> Bool {
    if let v = s["fav." + t] { return v == "1" }
    return t == "Fair-isle knit jumper"
}
func ventToggleFav(_ s: DemoState, _ t: String) { s["fav." + t] = ventIsFav(s, t) ? "0" : "1" }

func ventCategory(_ i: VentItem) -> String {
    switch i.photo {
    case "knit-jumper", "dress": return "Women"
    case "tote-bag": return "Home"
    default: return "Men"
    }
}

struct VentRoot: View {
    @StateObject var nav = VentNav()
    var body: some View {
        TabView(selection: $nav.tab) {
            NavigationStack(path: $nav.home) { VentHome().navigationDestination(for: VentRoute.self, destination: dest) }
                .tabItem { Label("Home", systemImage: "house.fill") }.tag(0)
            NavigationStack { VentSell() }
                .tabItem { Label("Sell", systemImage: "plus.circle.fill") }.tag(1)
            NavigationStack(path: $nav.inbox) { VentInbox().navigationDestination(for: VentRoute.self, destination: dest) }
                .tabItem { Label("Inbox", systemImage: "envelope.fill") }.tag(2)
            NavigationStack(path: $nav.profile) { VentProfile().navigationDestination(for: VentRoute.self, destination: dest) }
                .environment(\.popToRoot, { nav.profile = [.purchases] })
                .tabItem { Label("Profile", systemImage: "person.fill") }.tag(3)
        }
        .environmentObject(nav)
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
        case .item(let t): VentItemDetail(item: feed.first { $0.title == t } ?? feed[0])
        case .favourites: VentFavourites()
        case .balance: VentBalance()
        case .help: VentHelp()
        case .pastOrder(let t): VentPastOrder(item: feed.first { $0.photo == t } ?? feed[0])
        case .otherIssue(let k): VentOtherIssue(kind: k)
        case .team: VentTeamMessage()
        case .sellerChat(let s):
            ChatView(key: "chat.item." + s, title: s, seed: [
                ChatMessage(text: "Hi! Still available, ask me anything 🙂", mine: false, time: "Today 09:12"),
            ])
        }
    }
}

// MARK: - Home + sell

struct VentHome: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    @EnvironmentObject var nav: VentNav
    @State private var q = ""
    @State private var cat = "All"
    @State private var showBell = false
    let cats = ["All", "Women", "Men", "Designer", "Kids", "Home"]
    var filtered: [VentItem] {
        let byCat = cat == "All" ? feed : feed.filter { ventCategory($0) == cat }
        return q.isEmpty ? byCat : byCat.filter { ($0.title + " " + $0.brand + " " + $0.seller).lowercased().contains(q.lowercased()) }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Strippd").font(.system(size: 32, weight: .heavy, design: .serif)).foregroundStyle(brand.primary)
                    Spacer()
                    Button { showBell = true } label: {
                        Image(systemName: "bell").font(.title3).foregroundStyle(.primary).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Notifications")
                }
                .padding(.horizontal, 16).padding(.top, 6)
                SearchField(placeholder: "Search for items or members", text: $q).padding(.horizontal, 16)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(cats, id: \.self) { c in
                            Button { cat = (cat == c && c != "All") ? "All" : c } label: {
                                Text(c).font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 16).frame(height: 36)
                                    .foregroundStyle(cat == c ? .white : .primary)
                                    .background(cat == c ? brand.primary : Color.white, in: Capsule())
                                    .overlay(Capsule().stroke(Color.gray.opacity(cat == c ? 0 : 0.3)))
                            }.buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                Button { nav.tab = 1 } label: {
                ZStack(alignment: .bottomLeading) {
                    VentPhoto(name: "dress", height: 170, corner: 16)
                    LinearGradient(colors: [.black.opacity(0.65), .clear], startPoint: .bottom, endPoint: .top)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Sell the clothes off your back.").font(.title3.weight(.bold))
                        Text("No selling fees. We take it from the buyer instead.").font(.subheadline)
                        Text("Start selling").font(.subheadline.weight(.bold)).foregroundStyle(brand.primary)
                            .padding(.horizontal, 14).padding(.vertical, 7).background(.white, in: Capsule()).padding(.top, 2)
                    }
                    .foregroundStyle(.white).padding(16)
                }
                .multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                HStack {
                    Text("Newsfeed").font(.title3.weight(.bold))
                    Spacer()
                    Text("\(filtered.count) items").font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                if filtered.isEmpty {
                    Text(q.isEmpty ? "Nothing in \(cat) right now. Check back soon." : "No items match \"\(q)\".")
                        .foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 30)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 18) {
                    ForEach(filtered) { i in
                        NavigationLink(value: VentRoute.item(i.title)) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                VentAvatar(name: i.avatar, size: 22)
                                Text(i.seller).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            ZStack(alignment: .bottomTrailing) {
                                VentPhoto(name: i.photo, height: 220, corner: 8)
                                let on = ventIsFav(state, i.title)
                                Button {
                                    ventToggleFav(state, i.title)
                                } label: {
                                    HStack(spacing: 3) {
                                        Image(systemName: on ? "heart.fill" : "heart").foregroundStyle(on ? brand.accent : .primary)
                                        Text("\(i.likes + (on ? 1 : 0))")
                                    }
                                    .font(.caption.weight(.semibold)).padding(.horizontal, 8).frame(height: 28)
                                    .background(.white, in: Capsule()).shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                                }
                                .buttonStyle(.plain).padding(8)
                                .accessibilityLabel("Favourite \(i.title)")
                            }
                            Text(gbp(i.price)).font(.subheadline).foregroundStyle(.secondary).padding(.top, 2)
                            Text(gbp(i.price + i.protection)).font(.headline).foregroundStyle(brand.primary)
                            + Text("  incl. protection").font(.caption).foregroundStyle(brand.primary)
                            Text("\(i.size) · \(i.condition)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            Text(i.brand).font(.caption.weight(.semibold)).lineLimit(1)
                        }
                        .foregroundStyle(.primary)
                        .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 20)
        }
        .background(Color.white)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showBell) { VentNotifications() }
    }
}

struct VentNotifications: View {
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            List {
                RowCell(icon: "heart.fill", title: "cosy.club liked your favourite", subtitle: "Fair-isle knit jumper · 2h", chevron: false)
                RowCell(icon: "tag.fill", title: "Price drop on an item you like", subtitle: "Straight leg jeans now £18.50 · 1d", chevron: false)
                RowCell(icon: "shippingbox.fill", title: "Your order has shipped", subtitle: "Carhartt jacket · Mon", chevron: false)
            }
            .navigationTitle("Notifications")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Close") { dismiss() } } }
        }
    }
}

struct VentItemDetail: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var item: VentItem
    @State private var bought = false
    @State private var offered = false
    var body: some View {
        let on = ventIsFav(state, item.title)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VentPhoto(name: item.photo, height: 360, corner: 0)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top) {
                        Text(item.title).font(.title2.weight(.bold))
                        Spacer()
                        Button { ventToggleFav(state, item.title) } label: {
                            HStack(spacing: 4) {
                                Image(systemName: on ? "heart.fill" : "heart").foregroundStyle(on ? brand.accent : .primary)
                                Text("\(item.likes + (on ? 1 : 0))")
                            }
                            .font(.subheadline.weight(.semibold)).padding(.horizontal, 12).frame(height: 36)
                            .background(Color.gray.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(on ? "Remove from favourites" : "Add to favourites")
                    }
                    Text("\(item.brand) · \(item.size) · \(item.condition)").foregroundStyle(.secondary)
                    Text(gbp(item.price)).font(.subheadline).foregroundStyle(.secondary).padding(.top, 4)
                    Text(gbp(item.price + item.protection)).font(.title3.weight(.bold)).foregroundStyle(brand.primary)
                    + Text("  incl. Buyer Protection").font(.caption).foregroundStyle(brand.primary)
                }
                .padding(.horizontal, 16)
                Card(padding: 0) {
                    NavigationLink(value: VentRoute.sellerChat(item.seller)) {
                        HStack(spacing: 12) {
                            VentAvatar(name: item.avatar, size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.seller).font(.headline)
                                Text("★★★★★ · Usually replies in 1 hour").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("Message").font(.subheadline.weight(.semibold)).foregroundStyle(brand.primary)
                        }
                        .padding(14).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                InfoBanner(icon: "shield.lefthalf.filled", title: "Buyer Protection",
                           message: "Get a refund if your item doesn't arrive or isn't as described.", color: brand.primary)
            }
            .padding(.bottom, 20)
        }
        .background(Color.white)
        .navigationTitle(item.brand)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                PrimaryButton("Buy now") { bought = true }
                SecondaryButton(offered ? "Offer sent" : "Make an offer") { offered = true }
            }
        }
        .fullScreenCover(isPresented: $bought) {
            ConfirmationView(title: "Purchase complete",
                             message: "\(item.seller) has 5 days to post your \(item.title.lowercased()).",
                             reference: state.ref("buy." + item.title, prefix: "VN-", digits: 6),
                             amount: gbp(item.price + item.protection + 2.89), amountLabel: "Total paid") { bought = false }
        }
    }
}

struct VentSell: View {
    @State private var showForm = false
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.on.rectangle.fill").font(.system(size: 70)).foregroundStyle(ventBrand.primary)
            Text("Sell an item").font(.title2.weight(.bold))
            Text("Snap a photo, add a description, pretend it's barely worn.").foregroundStyle(.secondary)
                .multilineTextAlignment(.center).padding(.horizontal, 30)
            PrimaryButton("Upload photos") { showForm = true }.padding(.horizontal, 30)
        }
        .navigationTitle("Sell")
        .sheet(isPresented: $showForm) { VentListingForm() }
    }
}

struct VentListingForm: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var state: DemoState
    @State private var title = ""
    @State private var price = ""
    @State private var listed = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PhotoPlaceholder(label: "Add photos").padding(.top, 12)
                    Text("Title").font(.headline).padding(.horizontal, 16)
                    TextField("e.g. Denim jacket, barely worn", text: $title)
                        .padding(12).background(Color.white, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.3))).padding(.horizontal, 16)
                    Text("Price (£)").font(.headline).padding(.horizontal, 16)
                    TextField("e.g. 12", text: $price).keyboardType(.decimalPad)
                        .padding(12).background(Color.white, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.3))).padding(.horizontal, 16)
                }
            }
            .background(ventBrand.background)
            .navigationTitle("Sell an item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                BottomBar { PrimaryButton("List item", disabled: title.trimmingCharacters(in: .whitespaces).isEmpty) { listed = true } }
            }
            .fullScreenCover(isPresented: $listed) {
                ConfirmationView(title: "Item listed", message: "\"\(title)\" is live. Now wait for someone to ask if it's still available.",
                                 reference: state.ref("listing." + title, prefix: "LS-", digits: 6)) {
                    listed = false
                    dismiss()
                }
            }
        }
    }
}

// MARK: - Profile + purchases

struct VentProfile: View {
    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    VentAvatar(name: "avatar-1", size: 58)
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
                NavigationLink(value: VentRoute.favourites) { RowCell(icon: "heart.fill", title: "Favourite items", chevron: false) }
                NavigationLink(value: VentRoute.balance) { RowCell(icon: "wallet.pass.fill", title: "Balance", subtitle: "£0.00", chevron: false) }
                NavigationLink(value: VentRoute.help) { RowCell(icon: "questionmark.circle.fill", title: "Help Centre", chevron: false) }
                NavigationLink(value: VentRoute.settings) { RowCell(icon: "gearshape.fill", title: "Settings", chevron: false) }
            }
        }
        .navigationTitle("Profile")
    }
}

struct VentFavourites: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        let favs = feed.filter { ventIsFav(state, $0.title) }
        List {
            if favs.isEmpty { Text("No favourites yet. Tap a heart on any item.").foregroundStyle(.secondary) }
            ForEach(favs) { i in
                NavigationLink(value: VentRoute.item(i.title)) {
                    HStack(spacing: 14) {
                        VentPhoto(name: i.photo, width: 60, height: 76, corner: 8)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(i.title).font(.headline)
                            Text("\(i.size) · \(gbp(i.price))").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                .swipeActions { Button("Remove", role: .destructive) { ventToggleFav(state, i.title) } }
            }
        }
        .navigationTitle("Favourite items")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct VentBalance: View {
    @State private var tapped = false
    var body: some View {
        VStack(spacing: 14) {
            Text("£0.00").font(.system(size: 52, weight: .heavy, design: .rounded)).padding(.top, 40)
            Text("Available balance").foregroundStyle(.secondary)
            InfoBanner(icon: "info.circle.fill", title: "Nothing to withdraw (yet)",
                       message: "Sell something and your earnings will land here.", color: ventBrand.primary)
            Spacer()
            PrimaryButton(tapped ? "Nothing to withdraw" : "Withdraw", disabled: tapped) { tapped = true }
                .padding(.horizontal, 20).padding(.bottom, 12)
        }
        .navigationTitle("Balance")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct VentHelp: View {
    var body: some View {
        List {
            Section("Popular topics") {
                DisclosureGroup("My parcel hasn't arrived") {
                    Text("Open the order in My orders and tap \"I have an issue\" before the reporting window closes.").foregroundStyle(.secondary)
                }
                DisclosureGroup("How does Buyer Protection work?") {
                    Text("We hold the payment until you confirm everything is OK, or the reporting window ends.").foregroundStyle(.secondary)
                }
                DisclosureGroup("Selling fees") {
                    Text("Sellers pay nothing. Buyers pay a small protection fee on every order.").foregroundStyle(.secondary)
                }
            }
            Section {
                NavigationLink(value: VentRoute.purchases) { RowCell(icon: "bag.fill", title: "Go to My orders", chevron: false) }
            }
        }
        .navigationTitle("Help Centre")
        .navigationBarTitleDisplayMode(.inline)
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
                        orderRow("Carhartt jacket", "Detroit-style, brown, size M · £38.00", "workwear-jacket",
                                 jacketStatus(state).0, jacketStatus(state).1)
                    }
                    NavigationLink(value: VentRoute.pastOrder("trainers")) {
                        orderRow("Canvas trainers", "UK 9 · £24.00", "trainers", "Completed · 12 Nov", .secondary)
                    }
                    NavigationLink(value: VentRoute.pastOrder("knit-jumper")) {
                        orderRow("Fair-isle knit jumper", "L · £22.00", "knit-jumper", "Completed · 2 Nov", .secondary)
                    }
                } else {
                    Text("You haven't sold anything yet.").foregroundStyle(.secondary)
                }
            }
            .listStyle(.plain)
        }
        .navigationTitle("My orders")
        .navigationBarTitleDisplayMode(.inline)
    }

    func orderRow(_ t: String, _ sub: String, _ photo: String, _ status: String, _ sc: Color) -> some View {
        HStack(spacing: 14) {
            VentPhoto(name: photo, width: 72, height: 90, corner: 8)
            VStack(alignment: .leading, spacing: 3) {
                Text(t).font(.headline)
                Text(sub).font(.subheadline).foregroundStyle(.secondary)
                Text(status).font(.subheadline.weight(.semibold)).foregroundStyle(sc)
            }
        }
        .padding(.vertical, 6)
    }
}

struct VentPastOrder: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var item: VentItem
    var body: some View {
        let reviewed = state.flag("review." + item.photo)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VentPhoto(name: item.photo, height: 240, corner: 14).padding(.horizontal, 16).padding(.top, 12)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title).font(.title3.weight(.bold))
                    Text("\(item.size) · Seller: \(item.seller)").foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                InfoBanner(icon: "checkmark.seal.fill", title: "Order completed",
                           message: "This order is complete and the seller has been paid.", color: brand.primary)
                Card {
                    PriceLine(label: "Item", value: gbp(item.price))
                    PriceLine(label: "Buyer Protection fee", value: gbp(item.protection))
                    Divider().padding(.vertical, 4)
                    PriceLine(label: "Total paid", value: gbp(item.price + item.protection), bold: true)
                }
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Order")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                PrimaryButton(reviewed ? "Review left ★★★★★" : "Leave a review", disabled: reviewed) {
                    state.setFlag("review." + item.photo)
                }
            }
        }
    }
}

struct VentOrderDetail: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    @State private var okTapped = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VentPhoto(name: "workwear-jacket", height: 240, corner: 14)
                    .padding(.horizontal, 16).padding(.top, 12)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Carhartt jacket").font(.title3.weight(.bold))
                    Text("Detroit-style, brown, size M · Very good").foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        VentAvatar(name: "avatar-2", size: 28)
                        Text("Seller: vintage_vibes_ldn").font(.subheadline).foregroundStyle(.secondary)
                        Text("★★★★★ 142").font(.caption.weight(.semibold)).foregroundStyle(.orange)
                    }
                    .padding(.top, 2)
                }
                .padding(.horizontal, 16)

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
                NavigationLink(value: VentRoute.otherIssue("Item not as described")) {
                    RowCell(icon: "exclamationmark.bubble.fill", title: "Item not as described", chevron: false)
                }
                NavigationLink(value: VentRoute.otherIssue("Item is damaged")) {
                    RowCell(icon: "bandage.fill", title: "Item is damaged", chevron: false)
                }
                NavigationLink(value: VentRoute.otherIssue("Wrong item received")) {
                    RowCell(icon: "arrow.left.arrow.right", title: "Wrong item received", chevron: false)
                }
            } header: {
                Text("What's the issue?").font(.headline).foregroundStyle(.primary).textCase(nil)
            }
        }
        .navigationTitle("I have an issue")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct VentOtherIssue: View {
    @Environment(\.brand) var brand
    @Environment(\.popToRoot) var popToRoot
    @EnvironmentObject var state: DemoState
    var kind: String
    @State private var text = ""
    @State private var done = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(kind).font(.title2.weight(.bold)).padding(.horizontal, 16).padding(.top, 12)
                Text("This option needs the parcel to have arrived. Tell us what's wrong and we'll pass it to the seller.")
                    .foregroundStyle(.secondary).padding(.horizontal, 16)
                TextBox(placeholder: "Describe the problem", text: $text)
                PhotoPlaceholder(label: "Add a photo (optional)")
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Report a problem")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                PrimaryButton("Send to seller", disabled: text.trimmingCharacters(in: .whitespaces).count < 3) { done = true }
            }
        }
        .fullScreenCover(isPresented: $done) {
            ConfirmationView(title: "Message sent", message: "We've told vintage_vibes_ldn: \(kind.lowercased()). They usually reply within a day.",
                             reference: state.ref("issue." + kind, prefix: "VQ-", digits: 6)) {
                done = false
                popToRoot()
            }
        }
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
                HStack(spacing: 12) {
                    ZStack(alignment: .bottomTrailing) {
                        VentAvatar(name: "avatar-2", size: 48)
                        VentPhoto(name: "workwear-jacket", width: 22, height: 22, corner: 4)
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(.white, lineWidth: 1.5)).offset(x: 4, y: 4)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text("vintage_vibes_ldn").font(.headline)
                            Spacer()
                            Text("Mon").font(.caption).foregroundStyle(.secondary)
                        }
                        Text(state.decode("chat.seller", as: [ChatMessage].self)?.last?.text ?? "Amazing, thank you!")
                            .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .padding(.vertical, 4)
            }
            NavigationLink(value: VentRoute.team) {
                RowCell(icon: "bell.fill", title: "Strippd Team", subtitle: "2 days left to report a problem with your order", chevron: false)
            }
        }
        .navigationTitle("Inbox")
    }
}

struct VentTeamMessage: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Strippd Team").font(.title3.weight(.bold)).padding(.horizontal, 16).padding(.top, 12)
                Text("Your order of the Carhartt jacket from vintage_vibes_ldn is marked as shipped. You have 2 days left to report a problem. If everything is fine, you don't need to do anything.")
                    .padding(.horizontal, 16)
                Card(padding: 0) {
                    NavigationLink(value: VentRoute.order) {
                        RowCell(icon: "bag.fill", title: "View order", subtitle: "Carhartt jacket · £43.49")
                    }.buttonStyle(.plain)
                }
            }
        }
        .background(ventBrand.background)
        .navigationTitle("Strippd Team")
        .navigationBarTitleDisplayMode(.inline)
    }
}
