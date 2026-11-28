// Amazin: a parody everything-store. Returns made amazin'ly easy.
import SwiftUI
import CoreImage.CIFilterBuiltins

let amzBrand = Brand(name: "Amazin", primary: Color(hex: 0x1F2A37), accent: Color(hex: 0xFF9F1C),
                     background: Color(hex: 0xEEF0F2))
let amzButton = Color(hex: 0xFFC83D)

@main struct AmazinApp: App {
    @StateObject var state = DemoState()
    var body: some Scene {
        WindowGroup {
            AmzRoot()
                .environmentObject(state)
                .environment(\.brand, amzBrand)
                .tint(Color(hex: 0x0B6E99))
        }
    }
}

struct AmzOrder: Identifiable, Hashable {
    var id: String
    var title: String
    var price: Double
    var delivered: String
    var symbol: String
    var color: Color
    var returnBy: String
    var photo: String? = nil
    var rating: Double = 4.4
    var reviews: Int = 1_203
}

/// Product photo when we have one, otherwise a soft product-style tile. (Amazin's own copy.)
struct AmzThumb: View {
    var o: AmzOrder
    var size: CGFloat
    var body: some View {
        ZStack {
            Color.white
            if let p = o.photo {
                Image(p).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [Color(hex: 0xF4F5F7), Color(hex: 0xE3E6EA)], startPoint: .top, endPoint: .bottom)
                Image(systemName: o.symbol).font(.system(size: size * 0.5, weight: .regular)).foregroundStyle(o.color)
            }
        }
        .frame(width: size, height: size).clipped()
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.2)))
    }
}

struct AmzStars: View {
    var rating: Double
    var count: Int
    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<5) { i in
                Image(systemName: Double(i) + 0.5 <= rating ? "star.fill" : (Double(i) < rating ? "star.leadinghalf.filled" : "star"))
            }
            Text(" \(count.formatted())").foregroundStyle(Color(hex: 0x0B6E99))
        }
        .font(.caption2).foregroundStyle(amzBrand.accent)
    }
}

let amzOrders: [AmzOrder] = [
    AmzOrder(id: "204-7731942-1185", title: "Echo-ish Smart Speaker (3rd Gen-ish), Charcoal", price: 49.99, delivered: "Delivered Tue 24 Nov",
             symbol: "hifispeaker.fill", color: Color(hex: 0x3A4652), returnBy: "Return window closes 24 Dec", rating: 4.6, reviews: 48_211),
    AmzOrder(id: "204-7731942-1186", title: "USB-C Charging Cable 2m, Frays by Christmas", price: 8.99, delivered: "Delivered Tue 24 Nov",
             symbol: "cable.connector", color: Color(hex: 0x6C7A89), returnBy: "Return window closes 24 Dec", photo: "phone-charger", rating: 4.1, reviews: 9_874),
    AmzOrder(id: "204-3318044-2290", title: "Retro Copper Kettle 1.7L, Whistles Judgementally", price: 34.99, delivered: "Delivered Thu 19 Nov",
             symbol: "cup.and.saucer.fill", color: .brown, returnBy: "Return window closes 19 Dec", photo: "kettle", rating: 4.3, reviews: 2_560),
    AmzOrder(id: "204-1180736-5512", title: "Book Bundle: 3 Novels You'll Definitely Read", price: 17.97, delivered: "Delivered Mon 16 Nov",
             symbol: "book.fill", color: .indigo, returnBy: "Return window closes 16 Dec", photo: "book", rating: 4.7, reviews: 12_044),
    AmzOrder(id: "204-5521880-0071", title: "Bulk Toilet Roll, 48 Pack (You Know Why)", price: 21.49, delivered: "Delivered Fri 13 Nov",
             symbol: "shippingbox.fill", color: Color(hex: 0x8D6E63), returnBy: "Not returnable (please)", photo: "delivery-box", rating: 4.8, reviews: 88_310),
]

enum AmzRoute: Hashable { case orders, order(String), returnItems(String), returnMethod(String, String), settings,
                           product(String), deals, returns, prim, review(String) }

final class AmzNav: ObservableObject { @Published var home: [AmzRoute] = []; @Published var you: [AmzRoute] = []; @Published var basket: [AmzRoute] = [] }

/// A browsable product (deals + things you bought before).
struct AmzProduct: Identifiable, Hashable {
    var id: String
    var title: String
    var price: Double
    var rrp: Double? = nil
    var photo: String? = nil
    var symbol: String = "shippingbox.fill"
    var color: Color = .gray
    var rating: Double = 4.4
    var reviews: Int = 1_203
    var blurb: String = "Ships from and sold by Amazin. Arrives tomorrow-ish."
    var thumb: AmzOrder {
        AmzOrder(id: id, title: title, price: price, delivered: "", symbol: symbol, color: color, returnBy: "",
                 photo: photo, rating: rating, reviews: reviews)
    }
}

let amzDealProducts: [AmzProduct] = [
    AmzProduct(id: "deal-kettle", title: "Copper Kettle", price: 34.99, rrp: 59.99, photo: "kettle", symbol: "cup.and.saucer.fill", color: .brown,
               rating: 4.3, reviews: 2_560, blurb: "1.7L retro copper kettle. Boils water, judges you quietly."),
    AmzProduct(id: "deal-book", title: "Bestseller Books", price: 5.99, rrp: 9.99, photo: "book", symbol: "book.fill", color: .indigo,
               rating: 4.7, reviews: 12_044, blurb: "Paperback bestsellers. Smell included, reading optional."),
    AmzProduct(id: "deal-phone-charger", title: "Fast Charge Cable", price: 8.99, rrp: 14.99, photo: "phone-charger", symbol: "cable.connector",
               color: Color(hex: 0x6C7A89), rating: 4.1, reviews: 9_874, blurb: "2m braided USB-C cable. Charges fast, frays slowly."),
    AmzProduct(id: "deal-delivery-box", title: "Mystery Box (it's a box)", price: 12.00, rrp: 15.00, photo: "delivery-box", symbol: "shippingbox.fill",
               color: Color(hex: 0x8D6E63), rating: 3.9, reviews: 640, blurb: "A cardboard box. Contents: also box."),
]

let amzAllProducts: [AmzProduct] = amzDealProducts + amzOrders.map {
    AmzProduct(id: "item-" + $0.id, title: $0.title, price: $0.price, photo: $0.photo, symbol: $0.symbol, color: $0.color,
               rating: $0.rating, reviews: $0.reviews)
}

func amzProduct(_ id: String) -> AmzProduct { amzAllProducts.first { $0.id == id } ?? amzAllProducts[0] }

extension DemoState {
    var amzBasket: [String] { decode("amz.basket", as: [String].self) ?? [] }
    func amzAddToBasket(_ id: String) { encode("amz.basket", amzBasket + [id]) }
    func amzRemoveFromBasket(_ id: String) {
        var b = amzBasket
        if let i = b.firstIndex(of: id) { b.remove(at: i) }
        encode("amz.basket", b)
    }
}

struct AmzRoot: View {
    @StateObject var nav = AmzNav()
    @EnvironmentObject var state: DemoState
    @State private var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $nav.home) { AmzHome().navigationDestination(for: AmzRoute.self, destination: dest) }
                .tabItem { Label("Home", systemImage: "house.fill") }.tag(0)
            NavigationStack(path: $nav.you) { AmzYou().navigationDestination(for: AmzRoute.self, destination: dest) }
                .environment(\.popToRoot, { nav.you = [.orders] })
                .tabItem { Label("You", systemImage: "person.fill") }.tag(1)
            NavigationStack(path: $nav.basket) { AmzBasket().navigationDestination(for: AmzRoute.self, destination: dest) }
                .tabItem { Label("Basket", systemImage: "cart.fill") }.tag(2)
                .badge(state.amzBasket.count)
        }
        .environmentObject(nav)
    }

    @ViewBuilder func dest(_ r: AmzRoute) -> some View {
        switch r {
        case .orders: AmzOrders()
        case .order(let id): AmzOrderDetail(o: amzOrders.first { $0.id == id }!)
        case .returnItems(let id): ReturnItemsView(o: amzOrders.first { $0.id == id }!)
        case .returnMethod(let id, let reason): ReturnMethodView(o: amzOrders.first { $0.id == id }!, reason: reason)
        case .settings: DemoSettingsView()
        case .product(let id): AmzProductDetail(p: amzProduct(id))
        case .deals: AmzDealsList()
        case .returns: AmzReturnsList()
        case .prim: AmzPrimView()
        case .review(let id): AmzReviewView(o: amzOrders.first { $0.id == id }!)
        }
    }
}

struct AmzHeader: View {
    @Binding var q: String
    @State private var showAddress = false
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("amazin").font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                Image(systemName: "face.smiling").foregroundStyle(amzBrand.accent).font(.title2)
                Spacer()
            }
            SearchField(placeholder: "Search Amazin", text: $q)
            Button { showAddress = true } label: {
                HStack {
                    Image(systemName: "mappin.and.ellipse")
                    Text("Deliver to Tom - London EC1V").font(.subheadline)
                    Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                    Spacer()
                }
                .foregroundStyle(.white.opacity(0.9))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .sheet(isPresented: $showAddress) { AmzAddressSheet() }
        .padding(16)
        .background(LinearGradient(colors: [amzBrand.primary, Color(hex: 0x2E4A5C)], startPoint: .leading, endPoint: .trailing))
    }
}

struct AmzHome: View {
    @State private var q = ""
    private func matches(_ t: String) -> Bool { q.isEmpty || t.lowercased().contains(q.lowercased()) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                AmzHeader(q: $q)
                if !q.isEmpty {
                    let hits = amzAllProducts.filter { matches($0.title) }
                    Card(padding: 0) {
                        Text(hits.isEmpty ? "No results for \"\(q)\"" : "Results for \"\(q)\"")
                            .font(.headline).padding(.horizontal, 16).padding(.top, 12)
                        ForEach(hits) { p in
                            NavigationLink(value: AmzRoute.product(p.id)) {
                                HStack(spacing: 12) {
                                    AmzThumb(o: p.thumb, size: 56)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(p.title).font(.subheadline).foregroundStyle(.primary).lineLimit(2).multilineTextAlignment(.leading)
                                        Text(gbp(p.price)).font(.subheadline.weight(.bold)).foregroundStyle(.primary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                                }
                                .padding(.horizontal, 16).padding(.vertical, 8).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                NavigationLink(value: AmzRoute.deals) {
                ZStack(alignment: .leading) {
                    LinearGradient(colors: [Color(hex: 0xFFE0A3), Color(hex: 0xFFB84D)], startPoint: .top, endPoint: .bottom)
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Black Friday-ish Deals").font(.title2.weight(.heavy))
                            Text("Prices raised last week, lowered today!").font(.subheadline)
                            Text("Ends in 06:12:44").font(.caption.weight(.bold)).foregroundStyle(.white)
                                .padding(.horizontal, 8).padding(.vertical, 4).background(Color(hex: 0xCC0C39), in: Capsule())
                        }
                        .foregroundStyle(.black)
                        Spacer()
                        Image("delivery-box").resizable().scaledToFill().frame(width: 110, height: 110)
                            .clipShape(RoundedRectangle(cornerRadius: 10)).rotationEffect(.degrees(-6))
                    }
                    .padding(16)
                }
                .frame(height: 140).clipShape(RoundedRectangle(cornerRadius: 12)).padding(.horizontal, 12)
                }
                .buttonStyle(.plain)

                Card {
                    HStack {
                        Text("Today's Deals").font(.title3.weight(.bold))
                        Spacer()
                        NavigationLink(value: AmzRoute.deals) {
                            Text("See all deals").font(.subheadline).foregroundStyle(Color(hex: 0x0B6E99))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.bottom, 8)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 14) {
                        ForEach(amzDealProducts.filter { matches($0.title) }) { d in
                            NavigationLink(value: AmzRoute.product(d.id)) { AmzDealTile(d: d) }
                                .buttonStyle(.plain)
                        }
                    }
                }

                HStack {
                    Text("Buy again").font(.title3.weight(.bold))
                    Spacer()
                    NavigationLink(value: AmzRoute.orders) {
                        Text("See more").font(.subheadline).foregroundStyle(Color(hex: 0x0B6E99))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(amzOrders.filter { matches($0.title) }) { o in
                            NavigationLink(value: AmzRoute.product("item-" + o.id)) {
                            VStack(alignment: .leading, spacing: 4) {
                                AmzThumb(o: o, size: 130)
                                Text(o.title).font(.caption).foregroundStyle(.primary).lineLimit(2).multilineTextAlignment(.leading)
                                    .frame(width: 130, alignment: .leading)
                                AmzStars(rating: o.rating, count: o.reviews)
                                Text(gbp(o.price)).font(.subheadline.weight(.bold)).foregroundStyle(.primary)
                                HStack(spacing: 3) {
                                    Image(systemName: "checkmark").font(.caption2.weight(.heavy))
                                    Text("prim").font(.caption.weight(.heavy).italic())
                                }
                                .foregroundStyle(Color(hex: 0x0B6E99))
                            }
                            .padding(8).background(.white, in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                }
            }
            .padding(.bottom, 20)
        }
        .background(amzBrand.background)
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct AmzDealTile: View {
    var d: AmzProduct
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Color(hex: 0xF7F7F7).frame(height: 120)
                .overlay(Image(d.photo ?? "delivery-box").resizable().scaledToFill()).clipped()
                .clipShape(RoundedRectangle(cornerRadius: 8))
            HStack(spacing: 6) {
                Text("\(Int(((1 - d.price / (d.rrp ?? d.price)) * 100).rounded()))% off").font(.caption.weight(.bold)).foregroundStyle(.white)
                    .padding(.horizontal, 6).padding(.vertical, 3).background(Color(hex: 0xCC0C39), in: RoundedRectangle(cornerRadius: 3))
                Text("Deal").font(.caption.weight(.bold)).foregroundStyle(Color(hex: 0xCC0C39))
            }
            Text(gbp(d.price)).font(.headline).foregroundColor(.primary)
            + Text("  RRP \(gbp(d.rrp ?? d.price))").font(.caption).foregroundColor(.secondary)
            Text(d.title).font(.caption).foregroundStyle(.primary).lineLimit(1)
        }
        .contentShape(Rectangle())
    }
}

struct AmzYou: View {
    var body: some View {
        List {
            Section {
                Text("Hello, Tom").font(.title2.weight(.bold))
            }
            Section {
                NavigationLink(value: AmzRoute.orders) { RowCell(icon: "shippingbox.fill", iconColor: amzBrand.primary, title: "Your Orders", subtitle: "Track, return, or buy things again", chevron: false) }
                NavigationLink(value: AmzRoute.returns) { RowCell(icon: "arrow.uturn.left", iconColor: amzBrand.primary, title: "Your Returns", chevron: false) }
                NavigationLink(value: AmzRoute.prim) { RowCell(icon: "crown.fill", iconColor: amzBrand.primary, title: "Amazin Prim", subtitle: "Your free trial ended in 2019", chevron: false) }
                NavigationLink(value: AmzRoute.settings) { RowCell(icon: "gearshape.fill", iconColor: amzBrand.primary, title: "Settings", chevron: false) }
            }
        }
        .navigationTitle("You")
    }
}

struct AmzOrders: View {
    @EnvironmentObject var state: DemoState
    @State private var q = ""
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                SearchField(placeholder: "Search all orders", text: $q).padding(.horizontal, 12).padding(.top, 8)
                Text("Past three months").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 16)
                ForEach(amzOrders.filter { q.isEmpty || $0.title.lowercased().contains(q.lowercased()) }) { o in
                    let ret = state["return.\(o.id)"]
                    NavigationLink(value: AmzRoute.order(o.id)) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 6) {
                                Image(systemName: ret == nil ? "checkmark.circle.fill" : "arrow.uturn.left.circle.fill")
                                    .foregroundStyle(ret == nil ? Color(hex: 0x067D62) : Color(hex: 0xB12704))
                                Text(ret.map { "Return started · \($0)" } ?? o.delivered)
                                    .font(.headline).foregroundStyle(ret == nil ? Color(hex: 0x067D62) : Color(hex: 0xB12704))
                            }
                            HStack(alignment: .top, spacing: 14) {
                                AmzThumb(o: o, size: 84)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(o.title).font(.subheadline).foregroundStyle(.primary).lineLimit(2).multilineTextAlignment(.leading)
                                    Text(gbp(o.price)).font(.subheadline.weight(.bold)).foregroundStyle(.primary)
                                    Text(o.returnBy).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary).padding(.top, 30)
                            }
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                        .background(.white, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain).padding(.horizontal, 12)
                }
            }
            .padding(.bottom, 20)
        }
        .background(amzBrand.background)
        .navigationTitle("Your Orders")
    }
}

struct AmzYellowLink: View {
    var title: String
    var route: AmzRoute
    var body: some View {
        NavigationLink(value: route) {
            Text(title).font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 50)
                .background(amzButton, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct AmzOrderDetail: View {
    @EnvironmentObject var state: DemoState
    var o: AmzOrder
    @State private var tracking = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Card {
                    Text(state["return.\(o.id)"].map { "Return started · \($0)" } ?? o.delivered).font(.title3.weight(.bold))
                        .foregroundStyle(state["return.\(o.id)"] == nil ? Color(hex: 0x067D62) : Color(hex: 0xB12704))
                    Capsule().fill(Color(hex: 0x067D62)).frame(height: 6).padding(.top, 10)
                    HStack {
                        ForEach(["Ordered", "Dispatched", "Out for delivery", "Delivered"], id: \.self) { step in
                            Text(step).font(.caption2).foregroundStyle(.secondary)
                            if step != "Delivered" { Spacer(minLength: 2) }
                        }
                    }
                    .padding(.top, 4).padding(.bottom, 8)
                    Text("Your package was left at the front door. Or a door. A door, definitely.").font(.subheadline).foregroundStyle(.secondary)
                    ZStack(alignment: .topLeading) {
                        Image("delivery-box").resizable().scaledToFill().frame(height: 150).frame(maxWidth: .infinity).clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        Text("Delivery photo").font(.caption.weight(.bold)).padding(.horizontal, 8).padding(.vertical, 4)
                            .background(.ultraThinMaterial, in: Capsule()).padding(8)
                    }
                    .padding(.top, 6)
                }
                NavigationLink(value: AmzRoute.product("item-" + o.id)) {
                Card {
                    HStack(alignment: .top, spacing: 14) {
                        AmzThumb(o: o, size: 100)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(o.title).font(.subheadline).foregroundStyle(.primary).multilineTextAlignment(.leading)
                            AmzStars(rating: o.rating, count: o.reviews)
                            Text(gbp(o.price)).font(.headline).foregroundStyle(.primary)
                            Text(o.returnBy).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary).padding(.top, 40)
                    }
                }
                }
                .buttonStyle(.plain)
                VStack(spacing: 10) {
                    if state["return.\(o.id)"] == nil && !o.returnBy.hasPrefix("Not") {
                        AmzYellowLink(title: "Return or replace items", route: .returnItems(o.id))
                    }
                    Button { tracking = true } label: {
                        Text("Track package").font(.headline).foregroundStyle(.primary).frame(maxWidth: .infinity, minHeight: 50)
                            .background(Capsule().fill(.white)).background(Capsule().stroke(Color.gray.opacity(0.5)))
                    }
                    .buttonStyle(.plain)
                    NavigationLink(value: AmzRoute.review(o.id)) {
                        Text("Write a product review").font(.headline).foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Capsule().fill(.white)).background(Capsule().stroke(Color.gray.opacity(0.5)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                Card {
                    PriceLine(label: "Item(s) subtotal", value: gbp(o.price))
                    PriceLine(label: "Postage & packing", value: gbp(0))
                    PriceLine(label: "Grand total", value: gbp(o.price), bold: true)
                    Text("Order # \(o.id)").font(.footnote).foregroundStyle(.secondary).padding(.top, 4)
                }
            }
            .padding(.vertical, 12)
        }
        .background(amzBrand.background)
        .navigationTitle("Order details")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $tracking) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(o.delivered).font(.title3.weight(.bold)).foregroundStyle(Color(hex: 0x067D62))
                        TrackingTimeline(events: [
                            TrackingEvent(title: "Delivered", detail: "Left at the front door. Or a door.", time: o.delivered.replacingOccurrences(of: "Delivered ", with: "") + " · 14:02"),
                            TrackingEvent(title: "Out for delivery", detail: "With Amazin Logistics-ish", time: "07:41"),
                            TrackingEvent(title: "Arrived at local depot", detail: "London EC1", time: "Previous day · 22:10"),
                            TrackingEvent(title: "Dispatched", time: "Previous day · 09:30"),
                            TrackingEvent(title: "Ordered", time: "2 days earlier"),
                        ])
                        Text("Order # \(o.id)").font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(20)
                }
                .navigationTitle("Track package")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { tracking = false } } }
            }
        }
    }
}

struct ReturnItemsView: View {
    var o: AmzOrder
    @State private var reason: String?
    let reasons = ["No longer needed", "Item defective or doesn't work", "Bought by mistake", "Better price available",
                   "Item arrived damaged", "Speaker keeps answering questions nobody asked"]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    AmzThumb(o: o, size: 56)
                    Text(o.title).font(.subheadline)
                }
                .padding(.horizontal, 16).padding(.top, 12)
                Text("Why are you returning this?").font(.title3.weight(.bold)).padding(.horizontal, 16)
                Card(padding: 0) {
                    ForEach(reasons, id: \.self) { r in
                        ChoiceRow(title: r, selected: reason == r) { reason = r }
                        Divider().padding(.leading, 56)
                    }
                }
            }
            .padding(.bottom, 20)
        }
        .background(amzBrand.background)
        .navigationTitle("Return or replace items")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                if let reason {
                    AmzYellowLink(title: "Continue", route: .returnMethod(o.id, reason))
                } else {
                    Text("Continue").font(.headline).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 50)
                        .background(Color.gray.opacity(0.25), in: Capsule())
                }
            }
        }
    }
}

func qrImage(_ s: String) -> Image {
    let f = CIFilter.qrCodeGenerator()
    f.message = Data(s.utf8)
    if let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
       let cg = CIContext().createCGImage(out, from: out.extent) {
        return Image(decorative: cg, scale: 1).interpolation(.none)
    }
    return Image(systemName: "qrcode")
}

struct ReturnMethodView: View {
    @Environment(\.popToRoot) var popToRoot
    @EnvironmentObject var state: DemoState
    var o: AmzOrder
    var reason: String
    @State private var method = "Drop off at an Amazin Hub locker"
    @State private var done = false
    let methods = [("Drop off at an Amazin Hub locker", "Free · QR code, no box needed"),
                   ("Drop off at a Post Office-ish", "Free · QR code, bring a box"),
                   ("Courier collection", "£2.99 · Someone will maybe come")]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("How would you like to return it?").font(.title3.weight(.bold)).padding(.horizontal, 16).padding(.top, 12)
                Card(padding: 0) {
                    ForEach(methods, id: \.0) { m in
                        ChoiceRow(title: m.0, subtitle: m.1, selected: method == m.0) { method = m.0 }
                        Divider().padding(.leading, 56)
                    }
                }
                Card {
                    PriceLine(label: "Reason", value: reason)
                    PriceLine(label: "Refund", value: gbp(o.price), bold: true, info: "To Visa •••• 4242 once we receive it")
                }
            }
            .padding(.bottom, 20)
        }
        .background(amzBrand.background)
        .navigationTitle("Return method")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                PrimaryButton("Submit return", color: amzButton, textColor: .black) {
                    state["return.\(o.id)"] = state.ref("return.\(o.id)", prefix: "AZ-", digits: 6)
                    done = true
                }
            }
        }
        .fullScreenCover(isPresented: $done) {
            VStack(spacing: 18) {
                Spacer()
                Image(systemName: "checkmark.circle.fill").font(.system(size: 60)).foregroundStyle(.green)
                Text("Return started").font(.title.weight(.bold))
                Text("Show this QR code at the \(method.replacingOccurrences(of: "Drop off at ", with: "")) by 12 Dec.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary).padding(.horizontal, 30)
                qrImage("AMAZIN-RETURN-\(state["return.\(o.id)"] ?? "")").resizable().frame(width: 200, height: 200)
                Text("Return code \(state["return.\(o.id)"] ?? "")").font(.headline.monospaced())
                Text("Refund \(gbp(o.price)) once we receive it").foregroundStyle(.secondary)
                Spacer()
                PrimaryButton("Done", color: amzButton, textColor: .black) {
                    done = false
                    popToRoot()
                }
                .padding(.horizontal, 20).padding(.bottom, 12)
            }
            .background(Color.white.ignoresSafeArea())
        }
    }
}

struct AmzBasket: View {
    @EnvironmentObject var state: DemoState
    @State private var placed: String?
    var body: some View {
        let ids = state.amzBasket
        let unique = ids.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        let total = ids.map { amzProduct($0).price }.reduce(0, +)
        Group {
            if ids.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "cart").font(.system(size: 60)).foregroundStyle(.secondary)
                    Text("Your Amazin Basket is empty").font(.headline)
                    Text("A rare and beautiful moment.").foregroundStyle(.secondary)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Subtotal \(gbp(total))").font(.title3.weight(.bold)).padding(.horizontal, 16).padding(.top, 12)
                        ForEach(unique, id: \.self) { id in
                            let p = amzProduct(id)
                            let qty = ids.filter { $0 == id }.count
                            Card {
                                NavigationLink(value: AmzRoute.product(id)) {
                                    HStack(alignment: .top, spacing: 12) {
                                        AmzThumb(o: p.thumb, size: 80)
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(p.title).font(.subheadline).foregroundStyle(.primary).lineLimit(2).multilineTextAlignment(.leading)
                                            Text(gbp(p.price)).font(.headline).foregroundStyle(.primary)
                                            Text("In stock").font(.caption).foregroundStyle(Color(hex: 0x067D62))
                                        }
                                        Spacer(minLength: 0)
                                    }
                                }
                                .buttonStyle(.plain)
                                HStack(spacing: 14) {
                                    Button { state.amzRemoveFromBasket(id) } label: {
                                        Image(systemName: qty == 1 ? "trash" : "minus").frame(width: 36, height: 32)
                                    }
                                    .accessibilityLabel(qty == 1 ? "Delete" : "Decrease quantity")
                                    Text("\(qty)").font(.headline).frame(minWidth: 20)
                                    Button { state.amzAddToBasket(id) } label: {
                                        Image(systemName: "plus").frame(width: 36, height: 32)
                                    }
                                    .accessibilityLabel("Increase quantity")
                                    Spacer()
                                }
                                .buttonStyle(.bordered).tint(.primary)
                                .padding(.top, 8)
                            }
                        }
                    }
                    .padding(.bottom, 20)
                }
                .background(amzBrand.background)
                .safeAreaInset(edge: .bottom) {
                    BottomBar {
                        PrimaryButton("Proceed to checkout (\(ids.count) item\(ids.count == 1 ? "" : "s"))", color: amzButton, textColor: .black) {
                            placed = state.ref("order.\(Date().timeIntervalSince1970)", prefix: "204-", digits: 7)
                            state.encode("amz.basket", [String]())
                        }
                    }
                }
            }
        }
        .navigationTitle("Basket")
        .fullScreenCover(isPresented: Binding(get: { placed != nil }, set: { if !$0 { placed = nil } })) {
            ConfirmationView(title: "Order placed", message: "Thanks, Tom. Arriving tomorrow-ish to London EC1V.",
                             reference: placed, doneTitle: "Done") { placed = nil }
        }
    }
}

struct AmzProductDetail: View {
    @EnvironmentObject var state: DemoState
    var p: AmzProduct
    @State private var added = false
    @State private var bought: String?
    var body: some View {
        let fav = state.flag("amz.fav.\(p.id)")
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        Color.white
                        if let ph = p.photo {
                            Image(ph).resizable().scaledToFit()
                        } else {
                            Image(systemName: p.symbol).font(.system(size: 120)).foregroundStyle(p.color)
                        }
                    }
                    .frame(height: 280).frame(maxWidth: .infinity).clipped()
                    Button { state.setFlag("amz.fav.\(p.id)", !fav) } label: {
                        Image(systemName: fav ? "heart.fill" : "heart").font(.title2)
                            .foregroundStyle(fav ? Color(hex: 0xCC0C39) : .gray)
                            .frame(width: 48, height: 48).background(.white, in: Circle())
                            .shadow(color: .black.opacity(0.1), radius: 3)
                    }
                    .accessibilityLabel(fav ? "Remove from Wish List" : "Add to Wish List")
                    .padding(12)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(p.title).font(.title3.weight(.semibold))
                    AmzStars(rating: p.rating, count: p.reviews)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if let rrp = p.rrp {
                            Text("-\(Int(((1 - p.price / rrp) * 100).rounded()))%").font(.title2).foregroundStyle(Color(hex: 0xCC0C39))
                        }
                        Text(gbp(p.price)).font(.title.weight(.bold))
                    }
                    if let rrp = p.rrp {
                        Text("RRP: \(gbp(rrp))").font(.subheadline).strikethrough().foregroundStyle(.secondary)
                    }
                    HStack(spacing: 3) {
                        Image(systemName: "checkmark").font(.caption2.weight(.heavy))
                        Text("prim").font(.caption.weight(.heavy).italic())
                        Text("FREE delivery tomorrow").font(.subheadline).foregroundStyle(.primary)
                    }
                    .foregroundStyle(Color(hex: 0x0B6E99))
                    Text("In stock").font(.headline).foregroundStyle(Color(hex: 0x067D62))
                    Text(p.blurb).font(.subheadline).foregroundStyle(.secondary)
                    if added {
                        Label("Added to Basket", systemImage: "checkmark.circle.fill").font(.headline).foregroundStyle(Color(hex: 0x067D62))
                    }
                    if fav {
                        Label("Saved to your Wish List", systemImage: "heart.fill").font(.subheadline).foregroundStyle(Color(hex: 0xCC0C39))
                    }
                }
                .padding(.horizontal, 16)
                VStack(spacing: 10) {
                    Button {
                        state.amzAddToBasket(p.id)
                        added = true
                    } label: {
                        Text("Add to Basket").font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 50)
                            .background(amzButton, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    Button {
                        bought = state.ref("buy.\(p.id).\(Date().timeIntervalSince1970)", prefix: "204-", digits: 7)
                    } label: {
                        Text("Buy Now").font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 50)
                            .background(Color(hex: 0xFFA41C), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16).padding(.top, 6)
            }
            .padding(.bottom, 20)
        }
        .background(Color.white)
        .navigationTitle(p.title)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: Binding(get: { bought != nil }, set: { if !$0 { bought = nil } })) {
            ConfirmationView(title: "Order placed", message: "\(p.title) is on its way. Arriving tomorrow-ish.",
                             reference: bought, amount: gbp(p.price), amountLabel: "Order total") { bought = nil }
        }
    }
}

struct AmzDealsList: View {
    @State private var q = ""
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                SearchField(placeholder: "Search deals", text: $q).padding(.horizontal, 12).padding(.top, 8)
                Text("Black Friday-ish Deals").font(.title2.weight(.heavy)).padding(.horizontal, 16)
                Card {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 14) {
                        ForEach(amzDealProducts.filter { q.isEmpty || $0.title.lowercased().contains(q.lowercased()) }) { d in
                            NavigationLink(value: AmzRoute.product(d.id)) { AmzDealTile(d: d) }.buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.bottom, 20)
        }
        .background(amzBrand.background)
        .navigationTitle("Today's Deals")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AmzReturnsList: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        let returned = amzOrders.filter { state["return.\($0.id)"] != nil }
        List {
            if returned.isEmpty {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "arrow.uturn.left.circle").font(.system(size: 44)).foregroundStyle(.secondary)
                        Text("No returns in progress").font(.headline)
                        Text("Start a return from Your Orders.").font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 20)
                    NavigationLink(value: AmzRoute.orders) {
                        RowCell(icon: "shippingbox.fill", iconColor: amzBrand.primary, title: "Your Orders", subtitle: "Track, return, or buy things again", chevron: false)
                    }
                }
            } else {
                Section("Returns in progress") {
                    ForEach(returned) { o in
                        NavigationLink(value: AmzRoute.order(o.id)) {
                            HStack(spacing: 12) {
                                AmzThumb(o: o, size: 56)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(o.title).font(.subheadline).lineLimit(2)
                                    Text("Return code \(state["return.\(o.id)"] ?? "")").font(.caption.monospaced()).foregroundStyle(Color(hex: 0xB12704))
                                    Text("Refund \(gbp(o.price)) once we receive it").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Your Returns")
    }
}

struct AmzPrimView: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        let member = state.flag("amz.prim")
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark").font(.title2.weight(.heavy))
                    Text("prim").font(.system(size: 36, weight: .heavy).italic())
                }
                .foregroundStyle(Color(hex: 0x0B6E99)).padding(.horizontal, 16).padding(.top, 12)
                if member {
                    InfoBanner(icon: "crown.fill", title: "You're a Prim member", message: "Free trial active. Free delivery tomorrow-ish on millions of items.",
                               color: Color(hex: 0x067D62))
                } else {
                    InfoBanner(icon: "clock.fill", title: "Your free trial ended in 2019", message: "Come back. We miss you. The parcels miss you.",
                               color: Color(hex: 0x0B6E99))
                }
                Card(padding: 0) {
                    Label { VStack(alignment: .leading, spacing: 2) { Text("FREE delivery tomorrow-ish").font(.body.weight(.semibold)); Text("On millions of eligible items").font(.subheadline).foregroundStyle(.secondary) } } icon: { Image(systemName: "shippingbox.fill").foregroundStyle(amzBrand.primary) }.padding(.vertical, 10).padding(.horizontal, 16)
                    Divider().padding(.leading, 74)
                    Label { VStack(alignment: .leading, spacing: 2) { Text("Prim Video-ish").font(.body.weight(.semibold)); Text("Films you scrolled past once").font(.subheadline).foregroundStyle(.secondary) } } icon: { Image(systemName: "play.tv.fill").foregroundStyle(amzBrand.primary) }.padding(.vertical, 10).padding(.horizontal, 16)
                    Divider().padding(.leading, 74)
                    Label { VStack(alignment: .leading, spacing: 2) { Text("Prim Music-ish").font(.body.weight(.semibold)); Text("100 songs, mostly jingles").font(.subheadline).foregroundStyle(.secondary) } } icon: { Image(systemName: "music.note").foregroundStyle(amzBrand.primary) }.padding(.vertical, 10).padding(.horizontal, 16)
                }
                Text("£8.99/month after your 30-day free trial. Cancel anytime (we'll make it a little hard).")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 16)
            }
            .padding(.bottom, 20)
        }
        .background(amzBrand.background)
        .navigationTitle("Amazin Prim")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                if member {
                    SecondaryButton("Cancel Prim trial") { state.setFlag("amz.prim", false) }
                } else {
                    PrimaryButton("Start your 30-day free trial", color: amzButton, textColor: .black) { state.setFlag("amz.prim") }
                }
            }
        }
    }
}

struct AmzReviewView: View {
    @EnvironmentObject var state: DemoState
    @Environment(\.dismiss) var dismiss
    var o: AmzOrder
    @State private var stars = 0
    @State private var text = ""
    @State private var done = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    AmzThumb(o: o, size: 56)
                    Text(o.title).font(.subheadline)
                }
                .padding(.horizontal, 16).padding(.top, 12)
                Text("Overall rating").font(.title3.weight(.bold)).padding(.horizontal, 16)
                HStack(spacing: 10) {
                    ForEach(1...5, id: \.self) { i in
                        Button { stars = i } label: {
                            Image(systemName: i <= stars ? "star.fill" : "star").font(.system(size: 34))
                                .foregroundStyle(amzBrand.accent)
                        }
                        .accessibilityLabel("\(i) star\(i == 1 ? "" : "s")")
                    }
                }
                .padding(.horizontal, 16)
                Text("Add a written review").font(.headline).padding(.horizontal, 16)
                TextBox(placeholder: "What did you like or dislike?", text: $text)
            }
            .padding(.bottom, 20)
        }
        .background(amzBrand.background)
        .navigationTitle("Write a product review")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if let s = state["amz.review.stars.\(o.id)"], let n = Int(s) { stars = n }
            text = state["amz.review.text.\(o.id)"] ?? ""
        }
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                PrimaryButton("Submit review", color: amzButton, textColor: .black, disabled: stars == 0) {
                    state["amz.review.stars.\(o.id)"] = String(stars)
                    state["amz.review.text.\(o.id)"] = text
                    state.setFlag("amz.review.\(o.id)")
                    done = true
                }
            }
        }
        .fullScreenCover(isPresented: $done) {
            ConfirmationView(title: "Review submitted", message: "Thanks! Your \(stars)-star review will appear within 72 hours, give or take a decade.") {
                done = false
                dismiss()
            }
        }
    }
}

struct AmzAddressSheet: View {
    @Environment(\.dismiss) var dismiss
    @State private var added = false
    var body: some View {
        NavigationStack {
            List {
                Section("Deliver to") {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(hex: 0x0B6E99)).font(.title2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tom").font(.headline)
                            Text("1 Old Street, London EC1V 9HL").font(.subheadline).foregroundStyle(.secondary)
                            Text("Default address").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    Button { added = true } label: { Label("Add a new address", systemImage: "plus.circle") }
                    if added { Text("Address book is full of one address. That's all of them.").foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Choose your location")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}
