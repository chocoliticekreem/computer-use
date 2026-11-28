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
}

let amzOrders: [AmzOrder] = [
    AmzOrder(id: "204-7731942-1185", title: "Echo-ish Smart Speaker (3rd Gen-ish), Charcoal", price: 49.99, delivered: "Delivered Tue 24 Nov",
             symbol: "hifispeaker.fill", color: Color(hex: 0x3A4652), returnBy: "Return window closes 24 Dec"),
    AmzOrder(id: "204-7731942-1186", title: "Phone Case, Extremely Clear, Yellows in 2 Weeks", price: 8.99, delivered: "Delivered Tue 24 Nov",
             symbol: "iphone.case", color: Color(hex: 0x6C7A89), returnBy: "Return window closes 24 Dec"),
    AmzOrder(id: "204-5521880-0071", title: "Bulk Toilet Roll, 48 Pack (You Know Why)", price: 21.49, delivered: "Delivered Fri 13 Nov",
             symbol: "shippingbox.fill", color: Color(hex: 0x8D6E63), returnBy: "Not returnable (please)"),
]

enum AmzRoute: Hashable { case orders, order(String), returnItems(String), returnMethod(String, String), settings }

final class AmzNav: ObservableObject { @Published var home: [AmzRoute] = []; @Published var you: [AmzRoute] = [] }

struct AmzRoot: View {
    @StateObject var nav = AmzNav()
    @State private var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $nav.home) { AmzHome().navigationDestination(for: AmzRoute.self, destination: dest) }
                .tabItem { Label("Home", systemImage: "house.fill") }.tag(0)
            NavigationStack(path: $nav.you) { AmzYou().navigationDestination(for: AmzRoute.self, destination: dest) }
                .environment(\.popToRoot, { nav.you = [.orders] })
                .tabItem { Label("You", systemImage: "person.fill") }.tag(1)
            NavigationStack { AmzBasket() }
                .tabItem { Label("Basket", systemImage: "cart.fill") }.tag(2)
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
        }
    }
}

struct AmzHeader: View {
    @State private var q = ""
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("amazin").font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                Image(systemName: "face.smiling").foregroundStyle(amzBrand.accent).font(.title2)
                Spacer()
            }
            SearchField(placeholder: "Search Amazin", text: $q)
            HStack {
                Image(systemName: "mappin.and.ellipse")
                Text("Deliver to Tom - London EC1V").font(.subheadline)
                Spacer()
            }
            .foregroundStyle(.white.opacity(0.9))
        }
        .padding(16)
        .background(LinearGradient(colors: [amzBrand.primary, Color(hex: 0x2E4A5C)], startPoint: .leading, endPoint: .trailing))
    }
}

struct AmzHome: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                AmzHeader()
                ZStack(alignment: .leading) {
                    LinearGradient(colors: [Color(hex: 0xFFE0A3), Color(hex: 0xFFB84D)], startPoint: .top, endPoint: .bottom)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Black Friday-ish Deals").font(.title2.weight(.heavy))
                        Text("Prices raised last week, lowered today!").font(.subheadline)
                    }
                    .padding(18)
                }
                .frame(height: 130).clipShape(RoundedRectangle(cornerRadius: 12)).padding(.horizontal, 12)
                SectionHeader(title: "Buy again")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(amzOrders) { o in
                            VStack(alignment: .leading, spacing: 4) {
                                SymbolTile(symbol: o.symbol, color: o.color, size: 120)
                                Text(o.title).font(.caption).lineLimit(2).frame(width: 120, alignment: .leading)
                                Text(gbp(o.price)).font(.subheadline.weight(.bold))
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
            .padding(.bottom, 20)
        }
        .background(amzBrand.background)
        .toolbar(.hidden, for: .navigationBar)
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
                RowCell(icon: "arrow.uturn.left", iconColor: amzBrand.primary, title: "Your Returns", chevron: false)
                RowCell(icon: "crown.fill", iconColor: amzBrand.primary, title: "Amazin Prim", subtitle: "Your free trial ended in 2019", chevron: false)
                NavigationLink(value: AmzRoute.settings) { RowCell(icon: "gearshape.fill", iconColor: amzBrand.primary, title: "Settings", chevron: false) }
            }
        }
        .navigationTitle("You")
    }
}

struct AmzOrders: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        List {
            ForEach(amzOrders) { o in
                NavigationLink(value: AmzRoute.order(o.id)) {
                    HStack(spacing: 14) {
                        SymbolTile(symbol: o.symbol, color: o.color, size: 70)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(state["return.\(o.id)"].map { "Return started · \($0)" } ?? o.delivered)
                                .font(.headline).foregroundStyle(state["return.\(o.id)"] == nil ? Color.primary : Color(hex: 0xB12704))
                            Text(o.title).font(.subheadline).lineLimit(2)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .listStyle(.plain)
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
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(state["return.\(o.id)"].map { "Return started · \($0)" } ?? o.delivered).font(.title3.weight(.bold))
                Text("Your package was left at the front door. Or a door. A door, definitely.").foregroundStyle(.secondary)
                HStack(spacing: 14) {
                    SymbolTile(symbol: o.symbol, color: o.color, size: 90)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(o.title).font(.subheadline)
                        Text(gbp(o.price)).font(.headline)
                        Text(o.returnBy).font(.caption).foregroundStyle(.secondary)
                    }
                }
                VStack(spacing: 10) {
                    if state["return.\(o.id)"] == nil && !o.returnBy.hasPrefix("Not") {
                        AmzYellowLink(title: "Return or replace items", route: .returnItems(o.id))
                    }
                    Text("Track package").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                        .background(Capsule().stroke(Color.gray.opacity(0.5)))
                    Text("Write a product review").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                        .background(Capsule().stroke(Color.gray.opacity(0.5)))
                }
                Divider()
                Text("Order # \(o.id)").font(.footnote).foregroundStyle(.secondary)
            }
            .padding(16)
        }
        .navigationTitle("Order details")
        .navigationBarTitleDisplayMode(.inline)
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
                    SymbolTile(symbol: o.symbol, color: o.color, size: 56)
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
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "cart").font(.system(size: 60)).foregroundStyle(.secondary)
            Text("Your Amazin Basket is empty").font(.headline)
            Text("A rare and beautiful moment.").foregroundStyle(.secondary)
        }
        .navigationTitle("Basket")
    }
}
