// Big Package: a parody parcel courier. "Your package. Eventually."
import SwiftUI

let nevriBrand = Brand(name: "Big Package", primary: Color(hex: 0x4B2BB8), onPrimary: .white, accent: Color(hex: 0xFFD23F),
                       background: Color(hex: 0xF4F2FA))

@main struct NevriApp: App {
    @StateObject var state = DemoState()
    var body: some Scene {
        WindowGroup {
            NevriRoot()
                .environmentObject(state)
                .environment(\.brand, nevriBrand)
                .tint(nevriBrand.primary)
        }
    }
}

struct Parcel: Hashable {
    var number: String
    var from: String
    var status: String
    var eta: String
    var events: [TrackingEvent]
}

let parcels: [Parcel] = [
    Parcel(number: "NV4826 1193 0057", from: "phonez4less_99 (via FondleBay)", status: "Delayed — we're on it (ish)",
           eta: "Was due Tue 18 – Thu 20 Nov", events: [
        TrackingEvent(title: "Parcel is having a little rest at our hub", detail: "Hinckley-ish Super Hub. It's had a long week.", time: "Wed 19 Nov, 03:12", warning: true),
        TrackingEvent(title: "Driver attempted to think about delivering", detail: "Thought about it. Decided against it.", time: "Tue 18 Nov, 17:46"),
        TrackingEvent(title: "Parcel went on a scenic detour", detail: "Spotted near Milton Keynes, then Milton Keynes again", time: "Mon 17 Nov, 21:40"),
        TrackingEvent(title: "We've got your parcel", detail: "Dropped off at ParcelNook, Croydon", time: "Sat 15 Nov, 16:05"),
        TrackingEvent(title: "Expecting your parcel", detail: "The sender told us it's coming", time: "Sat 15 Nov, 10:22"),
    ]),
    Parcel(number: "NV7731 0042 8815", from: "vintage_vibes_ldn (via Strippd)", status: "Out for delivery (spiritually)",
           eta: "Due Wed 25 – Thu 26 Nov", events: [
        TrackingEvent(title: "Out for delivery (spiritually)", detail: "Your driver Kev is out there somewhere", time: "Wed 25 Nov, 07:58", warning: true),
        TrackingEvent(title: "Parcel sorted by a very tired robot", time: "Tue 24 Nov, 02:30"),
        TrackingEvent(title: "We've got your parcel", detail: "Dropped off at ParcelNook, Hackney", time: "Mon 23 Nov, 16:21"),
    ]),
    Parcel(number: "NV1209 5567 3001", from: "cablekingdom", status: "Delivered — left in a safe place",
           eta: "Delivered Thu 23 Oct", events: [
        TrackingEvent(title: "Delivered — left in a safe place", detail: "Safe place: the recycling bin. Photo taken.", time: "Thu 23 Oct, 12:04"),
        TrackingEvent(title: "Out for delivery", time: "Thu 23 Oct, 07:15"),
    ]),
]

enum NevriRoute: Hashable { case track(String), problem(String), notReceived(String), settings }

final class NevriNav: ObservableObject { @Published var path: [NevriRoute] = []; @Published var acct: [NevriRoute] = [] }

struct NevriRoot: View {
    @StateObject var nav = NevriNav()
    @State private var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $nav.path) { NevriHome().navigationDestination(for: NevriRoute.self, destination: dest) }
                .environment(\.popToRoot, { nav.path = [] })
                .tabItem { Label("Track", systemImage: "shippingbox.fill") }.tag(0)
            NavigationStack { NevriSend() }
                .tabItem { Label("Send", systemImage: "paperplane.fill") }.tag(1)
            NavigationStack(path: $nav.acct) { NevriAccount().navigationDestination(for: NevriRoute.self, destination: dest) }
                .tabItem { Label("Account", systemImage: "person.fill") }.tag(2)
        }
        .environmentObject(nav)
    }

    @ViewBuilder func dest(_ r: NevriRoute) -> some View {
        switch r {
        case .track(let n): TrackView(parcel: parcels.first { $0.number == n } ?? parcels[0])
        case .problem(let n): ProblemView(number: n)
        case .notReceived(let n): ClaimForm(number: n)
        case .settings: DemoSettingsView()
        }
    }
}

struct NevriHome: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var nav: NevriNav
    @EnvironmentObject var state: DemoState
    @State private var number = parcels[0].number
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "tortoise.fill").font(.title).foregroundStyle(brand.accent)
                        Text("big package").font(.system(size: 34, weight: .heavy, design: .rounded))
                    }
                    Text("Your package. Eventually.").font(.title3.weight(.semibold)).foregroundStyle(brand.accent)
                    Text("Track a parcel").font(.headline).padding(.top, 8)
                    HStack(spacing: 10) {
                        TextField("Enter tracking number", text: $number)
                            .font(.body.monospaced())
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.characters)
                            .padding(.horizontal, 14).frame(height: 52)
                            .background(.white, in: RoundedRectangle(cornerRadius: 12))
                            .foregroundStyle(.black)
                        Button {
                            nav.path.append(.track(number))
                        } label: {
                            Text("Track").font(.headline).foregroundStyle(.black)
                                .frame(width: 86, height: 52).background(brand.accent, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
                .foregroundStyle(.white)
                .padding(20)
                .background(brand.primary)

                SectionHeader(title: "Your recent parcels")
                VStack(spacing: 10) {
                    ForEach(parcels, id: \.number) { p in
                        Button { nav.path.append(.track(p.number)) } label: {
                            Card(padding: 0) {
                                RowCell(icon: "shippingbox.fill", title: p.number, subtitle: "From \(p.from)\n\(state.flag("claim.\(p.number)") ? "Claim submitted" : p.status)")
                            }
                        }.buttonStyle(.plain)
                    }
                }
                InfoBanner(icon: "lightbulb.fill", title: "Did you know?",
                           message: "93% of our parcels arrive. The other 7% are on a journey of self-discovery.", color: brand.primary)
                    .padding(.top, 4)
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct TrackView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var parcel: Parcel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(parcel.number).font(.title3.monospaced().weight(.bold))
                    Text("From \(parcel.from)").foregroundStyle(.secondary)
                    Text(parcel.status).font(.title2.weight(.bold)).foregroundStyle(brand.primary).padding(.top, 4)
                    Text(parcel.eta).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16).padding(.top, 12)
                if let ref = state["claim.ref.\(parcel.number)"] {
                    InfoBanner(icon: "checkmark.seal.fill", title: "Claim submitted · \(ref)",
                               message: "We'll investigate within 10 working days. Or 11. Probably not 30.", color: .green)
                }
                Card {
                    Text("Parcel journey").font(.headline).padding(.bottom, 12)
                    TrackingTimeline(events: parcel.events)
                }
                Card(padding: 0) {
                    RowCell(icon: "house.fill", title: "Delivery address", subtitle: "Flat 3, 12 Old Street, EC1V", chevron: false)
                    Divider()
                    RowCell(icon: "hand.raised.fill", title: "Safe place", subtitle: "Not the bin, please", chevron: false)
                }
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Tracking")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                NavigationLink(value: NevriRoute.problem(parcel.number)) {
                    Text("Report a problem").font(.headline).frame(maxWidth: .infinity, minHeight: 56)
                        .foregroundStyle(.white).background(brand.primary, in: RoundedRectangle(cornerRadius: 14))
                }.buttonStyle(.plain)
            }
        }
    }
}

struct ProblemView: View {
    var number: String
    var body: some View {
        List {
            Section {
                NavigationLink(value: NevriRoute.notReceived(number)) {
                    RowCell(icon: "questionmark.square.dashed", title: "Not received", subtitle: "It hasn't turned up, or tracking is stuck", chevron: false)
                }
                RowCell(icon: "bandage.fill", title: "Damaged", subtitle: "It arrived looking like it fought someone", chevron: false)
                RowCell(icon: "mappin.slash", title: "Delivered to the wrong address", chevron: false)
                RowCell(icon: "trash.fill", title: "Left in a bin", subtitle: "Our signature move", chevron: false)
            } header: {
                Text("What's the problem?").font(.headline).foregroundStyle(.primary).textCase(nil)
            }
        }
        .navigationTitle("Report a problem")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ClaimForm: View {
    @Environment(\.brand) var brand
    @Environment(\.popToRoot) var popToRoot
    @EnvironmentObject var state: DemoState
    var number: String
    @State private var who: String?
    @State private var text = ""
    @State private var done = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Parcel not received").font(.title2.weight(.bold)).padding(.horizontal, 16).padding(.top, 12)
                Text("Tracking number \(number)").font(.subheadline.monospaced()).foregroundStyle(.secondary).padding(.horizontal, 16)
                Text("Are you the sender or the recipient?").font(.headline).padding(.horizontal, 16).padding(.top, 6)
                Card(padding: 0) {
                    ChoiceRow(title: "I'm the recipient", selected: who == "r") { who = "r" }
                    Divider().padding(.leading, 56)
                    ChoiceRow(title: "I'm the sender", selected: who == "s") { who = "s" }
                }
                Text("Tell us what happened (optional)").font(.headline).padding(.horizontal, 16).padding(.top, 6)
                TextBox(placeholder: "e.g. Tracking stuck at the hub since 19 Nov.", text: $text)
                Text("Claims are usually reviewed within 10 working days. The parcel may also just turn up. Stranger things have happened.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 20)
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .navigationTitle("Not received")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            BottomBar {
                PrimaryButton("Submit claim", disabled: who == nil) {
                    state["claim.ref.\(number)"] = state.ref("claim.\(number)", prefix: "NVC-", digits: 6)
                    state.setFlag("claim.\(number)")
                    done = true
                }
            }
        }
        .fullScreenCover(isPresented: $done) {
            ConfirmationView(title: "Claim submitted",
                             message: "Thanks for your patience (and patience, and patience). We'll be in touch within 10 working days.",
                             reference: state["claim.ref.\(number)"]) {
                done = false
                popToRoot()
            }
        }
    }
}

struct NevriSend: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "shippingbox.and.arrow.backward.fill").font(.system(size: 70)).foregroundStyle(nevriBrand.primary)
            Text("Send a parcel from £2.89").font(.title2.weight(.bold))
            Text("Drop off at 8,000 ParcelNooks. Pick up eventually.").foregroundStyle(.secondary)
            PrimaryButton("Get a quote") {}.padding(.horizontal, 30)
        }
        .navigationTitle("Send")
    }
}

struct NevriAccount: View {
    var body: some View {
        List {
            Section {
                RowCell(icon: "person.crop.circle.fill", title: "Tom E. Rowe", subtitle: "tom@example.com", chevron: false)
                RowCell(icon: "bell.badge.fill", title: "Notifications", subtitle: "Delay alerts: On (you'll get lots)", chevron: false)
                NavigationLink(value: NevriRoute.settings) { RowCell(icon: "gearshape.fill", title: "Settings", chevron: false) }
            }
        }
        .navigationTitle("Account")
    }
}
