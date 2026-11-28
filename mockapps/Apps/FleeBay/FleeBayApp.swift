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

/// Real listing photo, cropped to fill a fixed rounded frame.
struct FleePhoto: View {
    var name: String
    var width: CGFloat? = nil
    var height: CGFloat
    var radius: CGFloat = 12
    var body: some View {
        Color(hex: 0xEDEEF0)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .overlay(Image(name).resizable().scaledToFill())
            .clipShape(RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(Color.black.opacity(0.06)))
    }
}

struct FleeStars: View {
    var rating: Double
    var count: Int
    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<5) { i in
                Image(systemName: Double(i) + 0.5 <= rating ? "star.fill" : (Double(i) < rating ? "star.leadinghalf.filled" : "star"))
            }
            Text("(\(count))").foregroundStyle(.secondary).padding(.leading, 2)
        }
        .font(.caption2).foregroundStyle(Color(hex: 0x191919))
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
    var photo: String
    var stuck = false
}

let purchases: [Purchase] = [
    Purchase(id: "16-11823-49021", title: "Apple iPhone SE (3rd Gen) 64GB Black - Unlocked - Good condition",
             price: 189.00, postage: 3.49, seller: "phonez4less_99", feedback: "97.1% positive (1,204)",
             date: "Paid 14 Nov", status: "Not delivered — tracking stuck", symbol: "iphone.gen3", color: .black, photo: "black-smartphone", stuck: true),
    Purchase(id: "16-11650-20334", title: "Vintage Rangefinder Film Camera - Untested, Probably Works",
             price: 24.99, postage: 2.99, seller: "retro_rob_uk", feedback: "100% positive (88)",
             date: "Paid 2 Nov", status: "Delivered 6 Nov", symbol: "camera.fill", color: .gray, photo: "vintage-camera"),
    Purchase(id: "16-11402-88811", title: "Retro On-Ear Headphones - Wired, Very Loud, Slightly Squeaky",
             price: 17.49, postage: 0, seller: "cablekingdom", feedback: "99.4% positive (52,310)",
             date: "Paid 21 Oct", status: "Delivered 23 Oct", symbol: "headphones", color: .blue, photo: "headphones"),
    Purchase(id: "16-11291-10027", title: "White Leather Trainers UK 9 - Worn Twice, Once Indoors",
             price: 64.00, postage: 5.99, seller: "brickbybrick_ltd", feedback: "99.8% positive (3,221)",
             date: "Paid 9 Oct", status: "Delivered 13 Oct", symbol: "shoe.fill", color: .orange, photo: "trainers"),
]

let stuckTracking: [TrackingEvent] = [
    TrackingEvent(title: "Tracking hasn't updated in 9 days", detail: "Estimated delivery was Tue 18 – Thu 20 Nov", time: "Today", done: true, warning: true),
    TrackingEvent(title: "Parcel is having a little rest at our hub", detail: "Big Package Hub, Hinckley-ish", time: "Wed 19 Nov, 03:12"),
    TrackingEvent(title: "In transit to local depot", time: "Mon 17 Nov, 21:40"),
    TrackingEvent(title: "Parcel received by Big Package", detail: "Dropped off at ParcelNook, Croydon", time: "Sat 15 Nov, 16:05"),
    TrackingEvent(title: "Seller dispatched your item", detail: "Sent with FondleBay Simple Delivery via Big Package · NV4826 1193 0057", time: "Sat 15 Nov, 10:22"),
    TrackingEvent(title: "Order paid", time: "Fri 14 Nov, 22:47"),
]

// MARK: - Listings (shop items)

struct Spec: Hashable { var k: String; var v: String }

struct Listing: Identifiable, Hashable {
    var id: String
    var title: String
    var short: String
    var price: Double
    var rrp: Double? = nil
    var postage: Double = 0
    var condition: String
    var photo: String
    var category: String
    var seller: String
    var feedback: String
    var feedbackCount: Int
    var format: String = "Buy it now"
    var note: String? = nil
    var noteRed = false
    var rating: Double? = nil
    var reviews: Int = 0
    var sold: String? = nil
    var specs: [Spec]
    var desc: String
}

let listings: [Listing] = [
    Listing(id: "L-1001", title: "Noise Cancelling Headphones (Cancels Most Noise)", short: "Headphones", price: 59.00, rrp: 129.00,
            condition: "New (other)", photo: "headphones", category: "Electronics", seller: "cablekingdom", feedback: "99.4%", feedbackCount: 52310,
            rating: 4.5, reviews: 2381, sold: "1.2K sold",
            specs: [Spec(k: "Brand", v: "Unbranded"), Spec(k: "Connectivity", v: "Bluetooth 5.0 / 3.5mm"), Spec(k: "Battery", v: "Up to 30 hours"), Spec(k: "Colour", v: "Black")],
            desc: "Over-ear headphones that cancel most noise, some of the time. Includes carry pouch and a cable nobody will ever use. Open box, never worn."),
    Listing(id: "L-1002", title: "Minimal Wristwatch - Tells Time, Judges You", short: "Wristwatch", price: 24.99, rrp: 79.99,
            condition: "New", photo: "watch", category: "Fashion", seller: "tick_tock_shop", feedback: "98.7%", feedbackCount: 4120,
            rating: 4.0, reviews: 612, sold: "840 sold",
            specs: [Spec(k: "Case size", v: "40mm"), Spec(k: "Strap", v: "Leather, brown"), Spec(k: "Movement", v: "Quartz"), Spec(k: "Water resistance", v: "Splashes only")],
            desc: "A clean, minimal watch for people who want to know the time and feel slightly judged about it. Boxed, with spare battery."),
    Listing(id: "L-1003", title: "Desk Lamp With Mild Personality", short: "Desk Lamp", price: 18.50, rrp: 39.99,
            condition: "New", photo: "desk-lamp", category: "Home & Garden", seller: "brightideas_uk", feedback: "99.1%", feedbackCount: 1877,
            rating: 4.5, reviews: 194, sold: "320 sold",
            specs: [Spec(k: "Bulb", v: "E27, LED included"), Spec(k: "Height", v: "45cm adjustable"), Spec(k: "Colour", v: "Matte black"), Spec(k: "Mood", v: "Mostly cheerful")],
            desc: "Adjustable desk lamp with a sturdy base and a slightly opinionated hinge. Bulb included. Lights things."),
    Listing(id: "L-1004", title: "Acoustic Guitar - Comes With 5 Strings", short: "Acoustic Guitar", price: 89.00, rrp: 199.00,
            condition: "Used", photo: "guitar", category: "Collectables", seller: "strum_and_drang", feedback: "97.9%", feedbackCount: 302,
            rating: 3.5, reviews: 77, sold: "Almost gone",
            specs: [Spec(k: "Type", v: "Dreadnought"), Spec(k: "Strings", v: "5 (of 6)"), Spec(k: "Body", v: "Spruce top"), Spec(k: "Handedness", v: "Right-handed")],
            desc: "Full-size acoustic guitar in good used condition. One string has left the band to pursue a solo career. Gig bag included."),
    Listing(id: "L-2001", title: "Vintage Film Camera, Untested, Probably Works", short: "Film Camera", price: 45.00, postage: 3.20,
            condition: "Used", photo: "vintage-camera", category: "Collectables", seller: "retro_rob_uk", feedback: "100%", feedbackCount: 88,
            format: "Auction · 2 bids", note: "1h 12m left", noteRed: true,
            specs: [Spec(k: "Format", v: "35mm film"), Spec(k: "Lens", v: "50mm f/2.8"), Spec(k: "Tested", v: "No (vibes only)"), Spec(k: "Era", v: "1970s")],
            desc: "Lovely old rangefinder from a loft clearance. Shutter clicks, lens is clear-ish. Sold as seen, untested. Smells like history."),
    Listing(id: "L-2002", title: "Road Bike 54cm (One Careful Owner)", short: "Road Bike 54cm", price: 210.00, postage: 25.00,
            condition: "Used", photo: "bicycle", category: "Motors", seller: "pedal_pusher_88", feedback: "99.6%", feedbackCount: 640,
            format: "Buy it now · or Best offer", note: "11 watchers",
            specs: [Spec(k: "Frame size", v: "54cm"), Spec(k: "Gears", v: "16-speed"), Spec(k: "Frame", v: "Aluminium"), Spec(k: "Owners", v: "One (careful)")],
            desc: "Well-maintained road bike, recently serviced. New brake pads, slightly used enthusiasm. Collection preferred, can post in a very large box."),
    Listing(id: "L-2003", title: "White Leather Trainers UK 9 - Barely Worn", short: "White Trainers", price: 32.00, postage: 4.50,
            condition: "Pre-owned", photo: "trainers", category: "Fashion", seller: "solemates_ldn", feedback: "99.0%", feedbackCount: 911,
            specs: [Spec(k: "UK size", v: "9"), Spec(k: "Upper", v: "Leather"), Spec(k: "Colour", v: "White"), Spec(k: "Worn", v: "Twice")],
            desc: "Crisp white leather trainers, worn twice and cleaned. Original box not included because the dog ate it."),
    Listing(id: "L-2004", title: "Smartphone, Black, 128GB - Unlocked", short: "Phone, Black", price: 119.00, postage: 3.49,
            condition: "Refurbished - Good", photo: "black-smartphone", category: "Electronics", seller: "phonez4less_99", feedback: "97.1%", feedbackCount: 1204,
            specs: [Spec(k: "Storage", v: "128GB"), Spec(k: "Network", v: "Unlocked"), Spec(k: "Battery health", v: "86%"), Spec(k: "Colour", v: "Black")],
            desc: "Refurbished smartphone in good condition. Light marks on the frame, screen is fine. Charger cable included. Dispatched within 2 days."),
    Listing(id: "L-2005", title: "Acoustic Guitar, Some Strings Included", short: "Acoustic Guitar", price: 80.00,
            condition: "Used", photo: "guitar", category: "Collectables", seller: "folk_off_music", feedback: "99.3%", feedbackCount: 215,
            note: "Free postage",
            specs: [Spec(k: "Type", v: "Parlour"), Spec(k: "Strings", v: "Some"), Spec(k: "Body", v: "Mahogany"), Spec(k: "Case", v: "Soft case")],
            desc: "Small-bodied parlour guitar with a warm sound. Strings are included, in a quantity we'd describe as 'some'."),
]

func listing(_ id: String) -> Listing { listings.first { $0.id == id } ?? listings[0] }

let fleeDefaultWatch: Set<String> = ["L-2001", "L-2005", "L-2002"]

struct MyListing: Identifiable, Hashable {
    var id: String; var title: String; var price: Double; var photo: String
    var views: Int; var watchers: Int; var timeLeft: String; var format: String
}

let myListings: [MyListing] = [
    MyListing(id: "S-301", title: "Old Wristwatch - Still Ticking (Mostly)", price: 30.00, photo: "watch",
              views: 143, watchers: 6, timeLeft: "3d 4h left", format: "Buy it now"),
    MyListing(id: "S-302", title: "Wobbly Desk Lamp - Great Conversation Piece", price: 12.00, photo: "desk-lamp",
              views: 58, watchers: 2, timeLeft: "6d 11h left", format: "Auction · 0 bids"),
]

extension DemoState {
    func fleeWatched(_ id: String) -> Bool {
        if let v = self["flee.watch." + id] { return v == "1" }
        return fleeDefaultWatch.contains(id)
    }
    func fleeToggleWatch(_ id: String) { self["flee.watch." + id] = fleeWatched(id) ? "0" : "1" }
    var fleeWatchlist: [Listing] { listings.filter { fleeWatched($0.id) } }
    var fleeBasket: [String] { decode("flee.basket", as: [String].self) ?? [] }
    func fleeAddToBasket(_ id: String) { var b = fleeBasket; if !b.contains(id) { b.append(id) }; encode("flee.basket", b) }
    func fleeRemoveFromBasket(_ id: String) { encode("flee.basket", fleeBasket.filter { $0 != id }) }
}

enum FleeRoute: Hashable {
    case purchases, purchase(String), chat, inr(String), settings, watchlist
    case item(String), checkout([String]), offer(String), basket, results(String), myListing(String)
    case orderInfo(String), feedback, info(String)
}

final class FleeNav: ObservableObject {
    @Published var home: [FleeRoute] = []
    @Published var my: [FleeRoute] = []
    @Published var selling: [FleeRoute] = []
    @Published var inbox: [FleeRoute] = []
    @Published var tab = 0
}

struct FleeRoot: View {
    @StateObject var nav = FleeNav()
    var body: some View {
        TabView(selection: $nav.tab) {
            NavigationStack(path: $nav.home) { FleeHome().navigationDestination(for: FleeRoute.self, destination: dest) }
                .environment(\.popToRoot, { nav.home = [] })
                .tabItem { Label("Home", systemImage: "house.fill") }.tag(0)
            NavigationStack(path: $nav.my) { MyFleeBay().navigationDestination(for: FleeRoute.self, destination: dest) }
                .environment(\.popToRoot, { nav.my = [.purchases] })
                .tabItem { Label("My FondleBay", systemImage: "person.fill") }.tag(1)
            NavigationStack(path: $nav.selling) { SellingView().navigationDestination(for: FleeRoute.self, destination: dest) }
                .environment(\.popToRoot, { nav.selling = [] })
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
        case .item(let id): FleeItemView(l: listing(id))
        case .checkout(let ids): FleeCheckoutView(ids: ids)
        case .offer(let id): FleeOfferView(l: listing(id))
        case .basket: FleeBasketView()
        case .results(let key): FleeResultsView(key: key)
        case .myListing(let id): MyListingView(m: myListings.first { $0.id == id } ?? myListings[0])
        case .orderInfo(let id): OrderInfoView(p: purchases.first { $0.id == id }!)
        case .feedback: LeaveFeedbackView()
        case .info(let key): FleeInfoView(key: key)
        }
    }
}

/// A styled NavigationLink that looks like the shared primary / secondary buttons.
struct FleeLinkButton: View {
    @Environment(\.brand) var brand
    var title: String
    var value: FleeRoute
    var filled = true
    var body: some View {
        NavigationLink(value: value) {
            Text(title).font(.headline)
                .frame(maxWidth: .infinity, minHeight: filled ? 56 : 52)
                .foregroundStyle(filled ? brand.onPrimary : brand.primary)
                .background {
                    if filled { RoundedRectangle(cornerRadius: 14).fill(brand.primary) }
                    else { RoundedRectangle(cornerRadius: 14).stroke(brand.primary, lineWidth: 2) }
                }
        }
        .buttonStyle(.plain)
    }
}

struct FleeHeart: View {
    @EnvironmentObject var state: DemoState
    var id: String
    var body: some View {
        let on = state.fleeWatched(id)
        Button { state.fleeToggleWatch(id) } label: {
            Image(systemName: on ? "heart.fill" : "heart").font(.subheadline.weight(.semibold))
                .foregroundStyle(on ? fleeBrand.primary : .black)
                .frame(width: 32, height: 32).background(.white, in: Circle()).padding(8)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(on ? "Remove from Watchlist" : "Add to Watchlist")
    }
}

/// Grid tile for a listing: tap opens the item page, heart toggles Watchlist.
struct FleeTile: View {
    var l: Listing
    var body: some View {
        ZStack(alignment: .topTrailing) {
            NavigationLink(value: FleeRoute.item(l.id)) {
                VStack(alignment: .leading, spacing: 5) {
                    FleePhoto(name: l.photo, height: 160)
                        .overlay(alignment: .topLeading) {
                            if let rrp = l.rrp {
                                Text("\(Int((1 - l.price / rrp) * 100))% OFF").font(.caption2.weight(.heavy))
                                    .padding(.horizontal, 6).padding(.vertical, 3)
                                    .background(Color.red, in: RoundedRectangle(cornerRadius: 4)).foregroundStyle(.white).padding(8)
                            }
                        }
                    Text(l.title).font(.subheadline).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                    if let r = l.rating { FleeStars(rating: r, count: l.reviews) }
                    Text(gbp(l.price)).font(.title3.weight(.bold))
                    if let rrp = l.rrp { Text("RRP \(gbp(rrp))").strikethrough().font(.caption).foregroundStyle(.secondary) }
                    Text(l.postage == 0 ? "Free postage" : "+\(gbp(l.postage)) postage").font(.caption.weight(.semibold))
                    if let s = l.sold { Text(s).font(.caption.weight(.semibold)).foregroundStyle(.red) }
                }
                .foregroundStyle(Color(hex: 0x191919))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            FleeHeart(id: l.id)
        }
    }
}

struct FleeGrid: View {
    var items: [Listing]
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], alignment: .leading, spacing: 16) {
            ForEach(items) { FleeTile(l: $0) }
        }
        .padding(.horizontal, 16)
    }
}

// MARK: - Home

struct FleeHome: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    @EnvironmentObject var nav: FleeNav
    @State private var query = ""
    @State private var chip: String?
    let chips = ["Saved", "Electronics", "Motors", "Fashion", "Collectables", "Home & Garden", "Deals"]
    let recentIDs = ["L-2001", "L-2002", "L-2003", "L-2004"]

    var filtered: [Listing] {
        listings.filter { l in
            let chipOK: Bool
            switch chip {
            case nil: chipOK = true
            case "Saved": chipOK = state.fleeWatched(l.id)
            case "Deals": chipOK = l.rrp != nil
            case let c?: chipOK = l.category == c
            }
            let q = query.trimmingCharacters(in: .whitespaces)
            let qOK = q.isEmpty || l.title.localizedCaseInsensitiveContains(q) || l.category.localizedCaseInsensitiveContains(q)
                || l.seller.localizedCaseInsensitiveContains(q)
            return chipOK && qOK
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    FleeLogo(size: 32)
                    Spacer()
                    Button { nav.tab = 3 } label: { Image(systemName: "bell").font(.title3) }
                        .buttonStyle(.plain).accessibilityLabel("Notifications")
                    NavigationLink(value: FleeRoute.basket) {
                        Image(systemName: "cart").font(.title3).padding(.leading, 14)
                            .overlay(alignment: .topTrailing) {
                                if !state.fleeBasket.isEmpty {
                                    Text("\(state.fleeBasket.count)").font(.caption2.weight(.bold)).foregroundStyle(.white)
                                        .frame(width: 16, height: 16).background(Color.red, in: Circle()).offset(x: 8, y: -6)
                                }
                            }
                    }
                    .buttonStyle(.plain).accessibilityLabel("Basket")
                }
                .padding(.horizontal, 16).padding(.top, 6)
                SearchField(placeholder: "Search for anything", text: $query).padding(.horizontal, 16)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(chips, id: \.self) { c in
                            let on = chip == c
                            Button { chip = on ? nil : c } label: {
                                Text(c).font(.subheadline.weight(.semibold)).padding(.horizontal, 14).padding(.vertical, 9)
                                    .foregroundStyle(on ? .white : Color(hex: 0x191919))
                                    .background(Capsule().fill(on ? Color(hex: 0x191919) : Color.white))
                                    .overlay(Capsule().stroke(Color.gray.opacity(on ? 0 : 0.35)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                if query.isEmpty && chip == nil {
                    feed
                } else {
                    Text("\(filtered.count) result\(filtered.count == 1 ? "" : "s")\(query.isEmpty ? "" : " for \"\(query)\"")")
                        .font(.headline).padding(.horizontal, 16).padding(.top, 4)
                    if filtered.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "magnifyingglass").font(.largeTitle).foregroundStyle(.secondary)
                            Text("No exact matches found").font(.headline)
                            Text("Try fewer words, or check the spelling.").foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity).padding(.top, 40)
                    } else {
                        FleeGrid(items: filtered)
                    }
                }
            }
            .padding(.bottom, 20)
        }
        .background(Color.white)
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder var feed: some View {
        NavigationLink(value: FleeRoute.results("refurb")) {
            ZStack(alignment: .bottomLeading) {
                Image("vintage-camera").resizable().scaledToFill().frame(height: 190).frame(maxWidth: .infinity).clipped()
                LinearGradient(colors: [.black.opacity(0.75), .black.opacity(0.0)], startPoint: .bottom, endPoint: .top)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Refurbished, for less").font(.title2.weight(.heavy))
                    Text("Like new-ish. Up to 70% off. Smells faintly of previous owner.").font(.subheadline)
                        .multilineTextAlignment(.leading)
                    Text("Shop now").font(.subheadline.weight(.bold)).padding(.horizontal, 16).padding(.vertical, 8)
                        .background(.white, in: Capsule()).foregroundStyle(.black).padding(.top, 4)
                }
                .foregroundStyle(.white)
                .padding(18)
            }
            .frame(height: 190).clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal, 16)
        }
        .buttonStyle(.plain)

        NavigationLink(value: FleeRoute.results("recent")) {
            SectionHeader(title: "Your recently viewed items", action: "See all").foregroundStyle(Color(hex: 0x191919))
        }
        .buttonStyle(.plain)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(recentIDs.map(listing)) { r in
                    NavigationLink(value: FleeRoute.item(r.id)) {
                        VStack(alignment: .leading, spacing: 4) {
                            FleePhoto(name: r.photo, width: 120, height: 120)
                            Text(r.short).font(.caption).lineLimit(1)
                            Text(gbp(r.price)).font(.subheadline.weight(.bold))
                        }
                        .foregroundStyle(Color(hex: 0x191919))
                        .frame(width: 120)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }

        NavigationLink(value: FleeRoute.results("deals")) {
            SectionHeader(title: "Daily Deals", action: "See all").foregroundStyle(Color(hex: 0x191919))
        }
        .buttonStyle(.plain)
        FleeGrid(items: listings.filter { $0.rrp != nil })
    }
}

// MARK: - Results

struct FleeResultsView: View {
    @EnvironmentObject var state: DemoState
    var key: String
    var title: String {
        switch key {
        case "refurb": return "Refurbished, for less"
        case "recent": return "Recently viewed"
        case "deals": return "Daily Deals"
        default:
            if key.hasPrefix("seller:") { return String(key.dropFirst(7)) }
            if key.hasPrefix("q:") { return "\"\(key.dropFirst(2))\"" }
            return key
        }
    }
    var items: [Listing] {
        switch key {
        case "refurb": return listings.filter { $0.condition != "New" }
        case "recent": return ["L-2001", "L-2002", "L-2003", "L-2004"].map(listing)
        case "deals": return listings.filter { $0.rrp != nil }
        default:
            if key.hasPrefix("seller:") {
                let s = String(key.dropFirst(7))
                let own = listings.filter { $0.seller == s }
                return own.isEmpty ? Array(listings.prefix(4)) : own
            }
            if key.hasPrefix("q:") {
                let q = String(key.dropFirst(2))
                let words = q.split(separator: " ").map(String.init)
                return listings.filter { l in words.contains { l.title.localizedCaseInsensitiveContains($0) || l.category.localizedCaseInsensitiveContains($0) } }
            }
            return listings
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("\(items.count) results").font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 16).padding(.top, 8)
                FleeGrid(items: items)
            }
            .padding(.bottom, 20)
        }
        .background(Color.white)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Item page

/// Same product photo framed three ways so the gallery feels like multiple shots.
struct FleeAngle: View {
    var name: String
    var variant: Int
    var body: some View {
        GeometryReader { g in
            Image(name).resizable().scaledToFill()
                .frame(width: g.size.width, height: g.size.height)
                .scaleEffect(variant == 0 ? 1 : (variant == 1 ? 1.6 : 1.9),
                             anchor: variant == 1 ? .topLeading : .bottomTrailing)
                .clipped()
        }
    }
}

struct FleeItemView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var l: Listing
    @State private var page = 0
    @State private var justAdded = false

    var body: some View {
        let watched = state.fleeWatched(l.id)
        let inBasket = state.fleeBasket.contains(l.id)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                TabView(selection: $page) {
                    ForEach(0..<3, id: \.self) { i in FleeAngle(name: l.photo, variant: i).tag(i) }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .frame(height: 330)
                .background(Color(hex: 0xEDEEF0))
                .overlay(alignment: .topTrailing) {
                    Text("\(page + 1)/3").font(.caption.weight(.bold)).foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 4).background(.black.opacity(0.55), in: Capsule()).padding(12)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(l.title).font(.title3.weight(.bold))
                    if let r = l.rating { FleeStars(rating: r, count: l.reviews) }
                    Text(gbp(l.price)).font(.title.weight(.heavy)).padding(.top, 4)
                    if let rrp = l.rrp {
                        HStack(spacing: 6) {
                            Text("RRP \(gbp(rrp))").strikethrough().foregroundStyle(.secondary)
                            Text("Save \(Int((1 - l.price / rrp) * 100))%").foregroundStyle(.red).fontWeight(.semibold)
                        }.font(.subheadline)
                    }
                    Text(l.postage == 0 ? "Free postage" : "+\(gbp(l.postage)) postage").font(.subheadline.weight(.semibold))
                    Text("Condition: \(l.condition)").font(.subheadline)
                    Text(l.format).font(.subheadline).foregroundStyle(.secondary)
                    if let n = l.note { Text(n).font(.subheadline.weight(.semibold)).foregroundStyle(l.noteRed ? .red : .secondary) }
                    if let s = l.sold { Text(s).font(.subheadline.weight(.semibold)).foregroundStyle(.red) }
                }
                .padding(.horizontal, 16)

                VStack(spacing: 10) {
                    FleeLinkButton(title: "Buy it now", value: .checkout([l.id]))
                    FleeLinkButton(title: "Make offer", value: .offer(l.id), filled: false)
                    if inBasket {
                        FleeLinkButton(title: justAdded ? "Added to basket · View basket" : "In your basket · View basket", value: .basket, filled: false)
                    } else {
                        SecondaryButton("Add to basket") { state.fleeAddToBasket(l.id); justAdded = true }
                    }
                    Button { state.fleeToggleWatch(l.id) } label: {
                        Label(watched ? "Watching" : "Add to Watchlist", systemImage: watched ? "heart.fill" : "heart")
                            .font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                            .foregroundStyle(brand.primary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)

                Card(padding: 0) {
                    NavigationLink(value: FleeRoute.results("seller:" + l.seller)) {
                        HStack(spacing: 12) {
                            Image(l.seller == "phonez4less_99" ? "avatar-2" : "avatar-1").resizable().scaledToFill()
                                .frame(width: 44, height: 44).clipShape(Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(l.seller).font(.body.weight(.semibold))
                                Text("\(l.feedback) positive feedback (\(l.feedbackCount.formatted()))").font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
                        }
                        .padding(16).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Card {
                    Text("Item specifics").font(.headline).padding(.bottom, 8)
                    PriceLine(label: "Condition", value: l.condition)
                    ForEach(l.specs, id: \.self) { s in PriceLine(label: s.k, value: s.v) }
                }
                Card {
                    Text("Item description from the seller").font(.headline).padding(.bottom, 8)
                    Text(l.desc).font(.subheadline)
                }
                Card {
                    Text("Postage, returns & payments").font(.headline).padding(.bottom, 8)
                    PriceLine(label: "Postage", value: l.postage == 0 ? "Free" : gbp(l.postage))
                    PriceLine(label: "Delivery", value: "Est. Tue 2 – Thu 4 Dec")
                    PriceLine(label: "Returns", value: "30 days")
                    PriceLine(label: "Payments", value: "Visa •••• 4242")
                }
            }
            .padding(.bottom, 24)
        }
        .background(brand.background)
        .navigationTitle("Item")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { state.fleeToggleWatch(l.id) } label: { Image(systemName: watched ? "heart.fill" : "heart") }
                    .accessibilityLabel(watched ? "Remove from Watchlist" : "Add to Watchlist")
            }
        }
    }
}

// MARK: - Basket + checkout + offer

struct FleeBasketView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var body: some View {
        let items = state.fleeBasket.map(listing)
        Group {
            if items.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "cart").font(.system(size: 54)).foregroundStyle(.secondary)
                    Text("Your basket is empty").font(.title3.weight(.bold))
                    Text("Find something you like and tap Add to basket.").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    Section {
                        ForEach(items) { l in
                            NavigationLink(value: FleeRoute.item(l.id)) {
                                HStack(alignment: .top, spacing: 14) {
                                    FleePhoto(name: l.photo, width: 76, height: 76)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(l.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                                        Text(gbp(l.price)).font(.headline)
                                        Text(l.postage == 0 ? "Free postage" : "+\(gbp(l.postage)) postage").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                            .swipeActions { Button("Remove", role: .destructive) { state.fleeRemoveFromBasket(l.id) } }
                        }
                    }
                    Section {
                        ForEach(items) { l in
                            Button(role: .destructive) { state.fleeRemoveFromBasket(l.id) } label: {
                                Label("Remove \(l.short)", systemImage: "trash")
                            }
                        }
                    }
                    Section {
                        PriceLine(label: "Items (\(items.count))", value: gbp(items.reduce(0) { $0 + $1.price }))
                        PriceLine(label: "Postage", value: gbp(items.reduce(0) { $0 + $1.postage }))
                        PriceLine(label: "Subtotal", value: gbp(items.reduce(0) { $0 + $1.price + $1.postage }), bold: true)
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    BottomBar { FleeLinkButton(title: "Go to checkout", value: .checkout(items.map(\.id))) }
                }
            }
        }
        .background(brand.background)
        .navigationTitle("Basket")
    }
}

struct FleeCheckoutView: View {
    @Environment(\.brand) var brand
    @Environment(\.popToRoot) var popToRoot
    @EnvironmentObject var state: DemoState
    var ids: [String]
    @State private var done = false
    @State private var ref: String?
    var items: [Listing] { ids.map(listing) }
    var subtotal: Double { items.reduce(0) { $0 + $1.price } }
    var postage: Double { items.reduce(0) { $0 + $1.postage } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Review order").font(.title3.weight(.bold)).padding(.horizontal, 16).padding(.top, 12)
                Card(padding: 0) {
                    ForEach(items) { l in
                        HStack(alignment: .top, spacing: 12) {
                            FleePhoto(name: l.photo, width: 64, height: 64, radius: 10)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(l.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                                Text("Seller: \(l.seller)").font(.caption).foregroundStyle(.secondary)
                                Text(gbp(l.price)).font(.headline)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(14)
                        Divider()
                    }
                }
                Card(padding: 0) {
                    RowCell(icon: "house.fill", title: "Ship to", subtitle: "Tom Rowe, 12 Acacia Avenue, London SE1 4AB", chevron: false)
                    Divider()
                    RowCell(icon: "creditcard.fill", title: "Pay with", subtitle: "Visa •••• 4242", chevron: false)
                    Divider()
                    RowCell(icon: "shippingbox.fill", title: "Delivery", subtitle: "FondleBay Simple Delivery · Est. Tue 2 – Thu 4 Dec", chevron: false)
                }
                Card {
                    PriceLine(label: "Item\(items.count == 1 ? "" : "s") (\(items.count))", value: gbp(subtotal))
                    PriceLine(label: "Postage", value: postage == 0 ? "Free" : gbp(postage))
                    Divider().padding(.vertical, 4)
                    PriceLine(label: "Order total", value: gbp(subtotal + postage), bold: true)
                }
                Text("By tapping Confirm and pay you agree to buy these items. This is a demo: no money moves.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 20)
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Checkout")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                PrimaryButton("Confirm and pay") {
                    ref = "17-" + String(Int.random(in: 10000...99999)) + "-" + String(Int.random(in: 10000...99999))
                    for id in ids { state.fleeRemoveFromBasket(id) }
                    done = true
                }
            }
        }
        .sheet(isPresented: $done) {
            ConfirmationView(title: "Order confirmed",
                             message: "Thanks, tom_e_rowe. We've sent your order to the seller\(items.count == 1 ? "" : "s"). You'll get a message when it's dispatched.",
                             reference: ref, amount: gbp(subtotal + postage), amountLabel: "Paid with Visa •••• 4242") {
                done = false
                popToRoot()
            }
            .interactiveDismissDisabled()
        }
    }
}

struct FleeOfferView: View {
    @Environment(\.brand) var brand
    @Environment(\.popToRoot) var popToRoot
    var l: Listing
    @State private var amount = ""
    @State private var note = ""
    @State private var done = false
    @FocusState private var focused: Bool
    var value: Double? { Double(amount.replacingOccurrences(of: "£", with: "").replacingOccurrences(of: ",", with: ".")) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    FleePhoto(name: l.photo, width: 56, height: 56, radius: 10)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                        Text("Listed at \(gbp(l.price))").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16).padding(.top, 12)
                Text("Your offer").font(.headline).padding(.horizontal, 16)
                HStack {
                    Text("£").font(.title.weight(.bold))
                    TextField("0.00", text: $amount).keyboardType(.decimalPad).font(.title.weight(.bold)).focused($focused)
                        .accessibilityLabel("Offer amount")
                }
                .padding(.horizontal, 16).frame(height: 64)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.gray.opacity(0.3)))
                .padding(.horizontal, 16)
                HStack(spacing: 10) {
                    ForEach([0.9, 0.85, 0.8], id: \.self) { f in
                        Button { amount = String(format: "%.2f", (l.price * f).rounded()) ; focused = false } label: {
                            Text(gbp((l.price * f).rounded())).font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .background(Capsule().fill(Color.white)).overlay(Capsule().stroke(Color.gray.opacity(0.35)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                Text("Add a message (optional)").font(.headline).padding(.horizontal, 16).padding(.top, 6)
                TextBox(placeholder: "e.g. Would you take this? Can collect this week.", text: $note)
                Text("Offers are binding. If the seller accepts, you agree to pay. The seller has 48 hours to respond.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 20)
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Make offer")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar { PrimaryButton("Submit offer", disabled: (value ?? 0) <= 0) { focused = false; done = true } }
        }
        .sheet(isPresented: $done) {
            ConfirmationView(title: "Offer sent",
                             message: "We've sent your offer to \(l.seller). They have 48 hours to accept, decline or counter.",
                             amount: gbp(value ?? 0), amountLabel: "Your offer") {
                done = false
                popToRoot()
            }
            .interactiveDismissDisabled()
        }
    }
}

// MARK: - Misc info pages

struct OrderInfoView: View {
    @Environment(\.brand) var brand
    var p: Purchase
    var body: some View {
        List {
            Section("Order") {
                PriceLine(label: "Order number", value: p.id)
                PriceLine(label: "Date", value: p.date)
                PriceLine(label: "Status", value: p.status)
                PriceLine(label: "Seller", value: p.seller)
            }
            Section("Delivery address") { Text("Tom Rowe\n12 Acacia Avenue\nLondon SE1 4AB") }
            Section("Payment") {
                PriceLine(label: "Item price", value: gbp(p.price))
                PriceLine(label: "Postage", value: p.postage == 0 ? "Free" : gbp(p.postage))
                PriceLine(label: "Order total", value: gbp(p.price + p.postage), bold: true)
                PriceLine(label: "Paid with", value: "Visa •••• 4242")
            }
        }
        .navigationTitle("View order details")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct LeaveFeedbackView: View {
    @Environment(\.brand) var brand
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var state: DemoState
    @State private var stars = 0
    @State private var text = ""
    @State private var done = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    FleePhoto(name: "vintage-camera", width: 56, height: 56, radius: 10)
                    VStack(alignment: .leading) {
                        Text("Vintage Rangefinder Film Camera").font(.subheadline.weight(.semibold))
                        Text("Seller: retro_rob_uk").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16).padding(.top, 12)
                Text("How was it?").font(.headline).padding(.horizontal, 16)
                HStack(spacing: 10) {
                    ForEach(1...5, id: \.self) { i in
                        Button { stars = i } label: {
                            Image(systemName: i <= stars ? "star.fill" : "star").font(.title).foregroundStyle(fleeBrand.accent)
                        }
                        .buttonStyle(.plain).accessibilityLabel("\(i) star\(i == 1 ? "" : "s")")
                    }
                }
                .padding(.horizontal, 16)
                TextBox(placeholder: "e.g. Great seller, camera arrived well packed.", text: $text)
            }
        }
        .background(brand.background)
        .navigationTitle("Leave feedback")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar { PrimaryButton("Leave feedback", disabled: stars == 0 && !state.flag("flee.feedback")) { state.setFlag("flee.feedback"); done = true } }
        }
        .sheet(isPresented: $done) {
            ConfirmationView(title: "Feedback left", message: "Thanks! Your feedback for retro_rob_uk is now live.") { done = false; dismiss() }
        }
    }
}

struct FleeInfoView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var key: String
    @State private var alert: String?
    var body: some View {
        List {
            switch key {
            case "saved":
                Section("Saved searches") {
                    ForEach(["road bike", "film camera", "headphones"], id: \.self) { q in
                        NavigationLink(value: FleeRoute.results("q:" + q)) {
                            RowCell(icon: "magnifyingglass", title: q.capitalized, subtitle: "New listings notifications on", chevron: false)
                        }
                    }
                }
            case "payments":
                Section("Payment methods") {
                    Button { alert = "Visa •••• 4242 is your default payment method." } label: {
                        RowCell(icon: "creditcard.fill", title: "Visa •••• 4242", subtitle: "Expires 08/28 · Default", chevron: false)
                    }.buttonStyle(.plain)
                    Button { alert = "Adding new cards isn't available in this demo." } label: {
                        RowCell(icon: "plus.circle.fill", title: "Add payment method", chevron: false)
                    }.buttonStyle(.plain)
                }
            default:
                Section("Help & contact") {
                    NavigationLink(value: FleeRoute.purchases) { RowCell(icon: "shippingbox.fill", title: "Problem with an order", subtitle: "Late, missing or not as described", chevron: false) }
                    Button { alert = "Returns can be started from Purchases → View order." } label: {
                        RowCell(icon: "arrow.uturn.left", title: "Returns and refunds", chevron: false)
                    }.buttonStyle(.plain)
                    Button { alert = "A FondleBay helper will call you back within 2 working days (probably)." } label: {
                        RowCell(icon: "phone.fill", title: "Request a call back", chevron: false)
                    }.buttonStyle(.plain)
                }
            }
        }
        .navigationTitle(key == "saved" ? "Saved searches" : key == "payments" ? "Payments" : "Help & contact")
        .alert(alert ?? "", isPresented: Binding(get: { alert != nil }, set: { if !$0 { alert = nil } })) { Button("OK") {} }
    }
}

// MARK: - My FondleBay / purchases

struct MyFleeBay: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image("avatar-1").resizable().scaledToFill().frame(width: 56, height: 56).clipShape(Circle())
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
                NavigationLink(value: FleeRoute.watchlist) {
                    let n = state.fleeWatchlist.count
                    RowCell(icon: "heart.fill", title: "Watchlist", subtitle: "\(n) item\(n == 1 ? "" : "s")", chevron: false)
                }
                NavigationLink(value: FleeRoute.basket) {
                    let n = state.fleeBasket.count
                    RowCell(icon: "cart.fill", title: "Basket", subtitle: n == 0 ? "Empty" : "\(n) item\(n == 1 ? "" : "s")", chevron: false)
                }
                NavigationLink(value: FleeRoute.info("saved")) { RowCell(icon: "magnifyingglass", title: "Saved searches", chevron: false) }
                NavigationLink(value: FleeRoute.results("recent")) { RowCell(icon: "clock.arrow.circlepath", title: "Recently viewed", chevron: false) }
            }
            Section("Account") {
                NavigationLink(value: FleeRoute.info("payments")) {
                    RowCell(icon: "creditcard.fill", title: "Payments", subtitle: "Visa •••• 4242", chevron: false)
                }
                NavigationLink(value: FleeRoute.info("help")) { RowCell(icon: "questionmark.circle.fill", title: "Help & contact", chevron: false) }
                NavigationLink(value: FleeRoute.settings) { RowCell(icon: "gearshape.fill", title: "Settings", chevron: false) }
            }
        }
        .navigationTitle("My FondleBay")
    }
}

struct WatchlistView: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        let items = state.fleeWatchlist
        List {
            if items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "heart").font(.largeTitle).foregroundStyle(.secondary)
                    Text("Nothing on your Watchlist").font(.headline)
                    Text("Tap the heart on any item to watch it.").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 40).listRowSeparator(.hidden)
            }
            ForEach(items) { l in
                NavigationLink(value: FleeRoute.item(l.id)) {
                    HStack(alignment: .top, spacing: 14) {
                        FleePhoto(name: l.photo, width: 88, height: 88)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(l.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                            Text("\(gbp(l.price)) · \(l.format)").font(.headline)
                            Text(l.note ?? (l.postage == 0 ? "Free postage" : "+\(gbp(l.postage)) postage"))
                                .font(.caption.weight(.semibold)).foregroundStyle(l.noteRed ? .red : .secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 6)
                }
                .swipeActions { Button("Remove", role: .destructive) { state.fleeToggleWatch(l.id) } }
            }
        }
        .listStyle(.plain)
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
                        FleePhoto(name: p.photo, width: 84, height: 84)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(p.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                            Text(gbp(p.price + p.postage)).font(.headline)
                            Text("\(p.date) · Seller: \(p.seller)").font(.caption).foregroundStyle(.secondary)
                            if p.stuck && state.flag("inr") {
                                Text("Request open — seller has 3 business days to respond").font(.subheadline.weight(.semibold))
                                    .foregroundStyle(fleeBrand.primary)
                            } else {
                                Label(p.status, systemImage: p.stuck ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(p.stuck ? Color.red : Color(hex: 0x2E8540))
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
    @State private var returnAlert = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                FleePhoto(name: p.photo, height: 210, radius: 16).padding(.horizontal, 16).padding(.top, 12)
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(p.title).font(.headline)
                        Text("\(gbp(p.price)) + \(p.postage == 0 ? "Free postage" : gbp(p.postage) + " postage")").foregroundStyle(.secondary)
                        Text("Order no. \(p.id)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16)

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
                    NavigationLink(value: FleeRoute.orderInfo(p.id)) {
                        RowCell(icon: "doc.text", title: "View order details", chevron: false)
                    }.buttonStyle(.plain)
                    Divider()
                    Button { returnAlert = true } label: {
                        RowCell(icon: "arrow.uturn.left", title: "Return this item", chevron: false)
                    }.buttonStyle(.plain)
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
        .alert(p.stuck ? "This item hasn't arrived yet" : "Return started", isPresented: $returnAlert) { Button("OK") {} } message: {
            Text(p.stuck ? "You can return an item once it's delivered. If it never arrives, use \"I didn't receive it\" instead."
                         : "We've emailed you a free returns label. Drop the parcel off within 10 days.")
        }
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
                FleePhoto(name: "black-smartphone", width: 48, height: 48, radius: 8)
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
                    FleePhoto(name: p.photo, width: 56, height: 56, radius: 10)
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
    @State private var listing = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Active listings (\(myListings.count))").font(.title3.weight(.bold)).padding(.horizontal, 16).padding(.top, 12)
                VStack(spacing: 0) {
                    ForEach(myListings) { m in
                        NavigationLink(value: FleeRoute.myListing(m.id)) {
                            HStack(alignment: .top, spacing: 14) {
                                FleePhoto(name: m.photo, width: 84, height: 84)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(m.title).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                                    Text("\(gbp(m.price)) · \(m.format)").font(.headline)
                                    Text("\(m.views) views · \(m.watchers) watchers · \(m.timeLeft)").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
                            }
                            .padding(14).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider().padding(.leading, 14)
                    }
                }
                .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 16)

                VStack(spacing: 16) {
                    FleePhoto(name: "bicycle", height: 200, radius: 16).padding(.horizontal, 16)
                    Text("Turn clutter into cash").font(.title2.weight(.bold))
                    Text("List your first item in minutes. Fees apply. Buyers may haggle aggressively.")
                        .multilineTextAlignment(.center).foregroundStyle(.secondary).padding(.horizontal, 30)
                    PrimaryButton("List an item") { listing = true }.padding(.horizontal, 30)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.bottom, 24)
        }
        .background(fleeBrand.background)
        .navigationTitle("Selling")
        .sheet(isPresented: $listing) { ListItemSheet() }
    }
}

struct ListItemSheet: View {
    @Environment(\.dismiss) var dismiss
    @State private var title = ""
    @State private var price = ""
    @State private var condition = "Used"
    @State private var done = false
    var body: some View {
        NavigationStack {
            Form {
                Section("Photos") {
                    HStack { FleePhoto(name: "headphones", width: 72, height: 72); Text("1 photo added").foregroundStyle(.secondary) }
                }
                Section("Item") {
                    TextField("Title, e.g. Retro headphones", text: $title)
                    Picker("Condition", selection: $condition) {
                        ForEach(["New", "Used", "For parts"], id: \.self) { Text($0) }
                    }
                    TextField("Price (£)", text: $price).keyboardType(.decimalPad)
                }
            }
            .navigationTitle("List an item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                BottomBar { PrimaryButton("List it", disabled: title.isEmpty || price.isEmpty) { done = true } }
            }
            .fullScreenCover(isPresented: $done) {
                ConfirmationView(title: "Your item is live", message: "\"\(title)\" is now listed. We'll let you know when someone watches or buys it.",
                                 amount: "£" + price, amountLabel: "Listing price") { done = false; dismiss() }
            }
        }
    }
}

struct MyListingView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var m: MyListing
    @State private var alert: String?
    @State private var confirmEnd = false
    var ended: Bool { state.flag("flee.ended." + m.id) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                FleePhoto(name: m.photo, height: 240, radius: 16).padding(.horizontal, 16).padding(.top, 12)
                VStack(alignment: .leading, spacing: 4) {
                    Text(m.title).font(.title3.weight(.bold))
                    Text("\(gbp(m.price)) · \(m.format)").font(.headline)
                    Text(ended ? "Listing ended" : m.timeLeft).font(.subheadline.weight(.semibold)).foregroundStyle(ended ? .red : .secondary)
                }
                .padding(.horizontal, 16)
                Card {
                    HStack {
                        VStack { Text("\(m.views)").font(.title2.weight(.bold)); Text("Views").font(.caption).foregroundStyle(.secondary) }.frame(maxWidth: .infinity)
                        VStack { Text("\(m.watchers)").font(.title2.weight(.bold)); Text("Watchers").font(.caption).foregroundStyle(.secondary) }.frame(maxWidth: .infinity)
                        VStack { Text("0").font(.title2.weight(.bold)); Text("Offers").font(.caption).foregroundStyle(.secondary) }.frame(maxWidth: .infinity)
                    }
                }
                VStack(spacing: 10) {
                    PrimaryButton("Revise listing") { alert = "Changes saved. Your listing has been updated." }
                    SecondaryButton("Send offer to watchers") { alert = "Offer sent to \(m.watchers) watchers." }
                    Button(role: .destructive) { confirmEnd = true } label: {
                        Text(ended ? "Listing ended" : "End listing").font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .disabled(ended)
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 24)
        }
        .background(brand.background)
        .navigationTitle("Your listing")
        .navigationBarTitleDisplayMode(.inline)
        .alert(alert ?? "", isPresented: Binding(get: { alert != nil }, set: { if !$0 { alert = nil } })) { Button("OK") {} }
        .confirmationDialog("End this listing?", isPresented: $confirmEnd, titleVisibility: .visible) {
            Button("End listing", role: .destructive) { state.setFlag("flee.ended." + m.id) }
            Button("Keep listing", role: .cancel) {}
        }
    }
}

struct InboxView: View {
    @EnvironmentObject var state: DemoState
    var body: some View {
        List {
            Section("Messages") {
                NavigationLink(value: FleeRoute.chat) {
                    HStack(spacing: 12) {
                        Image("avatar-2").resizable().scaledToFill().frame(width: 48, height: 48).clipShape(Circle())
                        RowCell(title: "phonez4less_99",
                                subtitle: (state.decode("chat.seller", as: [ChatMessage].self)?.last?.text) ?? "will check 👍", chevron: false)
                            .padding(.leading, -16)
                    }
                }
            }
            Section("Notifications") {
                NavigationLink(value: FleeRoute.purchase(purchases[0].id)) {
                    RowCell(icon: "bell.fill", title: "Your item is running late", subtitle: "Apple iPhone SE (3rd Gen) 64GB Black", chevron: false)
                }
                NavigationLink(value: FleeRoute.item("L-2002")) {
                    RowCell(icon: "heart.fill", title: "Price drop on your Watchlist", subtitle: "Road Bike 54cm now £210.00", chevron: false)
                }
                NavigationLink(value: FleeRoute.feedback) {
                    RowCell(icon: "star.fill", title: "Leave feedback for retro_rob_uk",
                            subtitle: state.flag("flee.feedback") ? "Feedback left · thanks!" : nil, chevron: false)
                }
            }
        }
        .navigationTitle("Inbox")
    }
}
