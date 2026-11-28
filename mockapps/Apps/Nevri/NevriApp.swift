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
    var photo: String
    var stage: Int          // 0 collected, 1 at hub, 2 out for delivery, 3 delivered
    var late: Bool
    var events: [TrackingEvent]
}

/// Real photo cropped into a fixed rounded frame.
struct NevriPhoto: View {
    var name: String
    var width: CGFloat? = nil
    var height: CGFloat
    var radius: CGFloat = 12
    var body: some View {
        Color(hex: 0xE6E1F5)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .overlay(Image(name).resizable().scaledToFill())
            .clipShape(RoundedRectangle(cornerRadius: radius))
    }
}

func nevriIcon(_ title: String) -> String {
    let t = title.lowercased()
    if t.contains("delivered") { return "house.fill" }
    if t.contains("out for delivery") { return "box.truck.fill" }
    if t.contains("driver") { return "person.fill.questionmark" }
    if t.contains("hub") || t.contains("sorted") { return "building.2.fill" }
    if t.contains("detour") || t.contains("transit") { return "arrow.triangle.swap" }
    if t.contains("got your parcel") { return "shippingbox.fill" }
    if t.contains("expecting") { return "envelope.open.fill" }
    return "circle.fill"
}

/// Tracking timeline with an icon bubble per event (purple, yellow for the latest, orange for warnings).
struct NevriTimeline: View {
    @Environment(\.brand) var brand
    var events: [TrackingEvent]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(events.enumerated()), id: \.offset) { i, e in
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 0) {
                        Image(systemName: nevriIcon(e.title))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(i == 0 ? Color.black : Color.white)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(e.warning ? Color.orange : (i == 0 ? brand.accent : brand.primary)))
                        if i < events.count - 1 {
                            Rectangle().fill(brand.primary.opacity(0.25)).frame(width: 3).frame(minHeight: 34)
                        }
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(e.title).font(.body.weight(i == 0 ? .bold : .medium))
                            .fixedSize(horizontal: false, vertical: true)
                        if let d = e.detail {
                            Text(d).font(.subheadline).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Text(e.time).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .padding(.top, 6).padding(.bottom, 16)
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

/// Four-step delivery progress bar.
struct NevriProgress: View {
    @Environment(\.brand) var brand
    var stage: Int
    var late: Bool
    let steps = [("Collected", "shippingbox.fill"), ("At hub", "building.2.fill"), ("Out for delivery", "box.truck.fill"), ("Delivered", "house.fill")]
    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, st in
                VStack(spacing: 6) {
                    ZStack {
                        if i < steps.count - 1 {
                            Rectangle().fill(i < stage ? brand.primary : Color.gray.opacity(0.25)).frame(height: 4)
                                .offset(x: 40)
                        }
                        Image(systemName: st.1).font(.system(size: 13, weight: .bold))
                            .foregroundStyle(i <= stage ? (i == stage ? Color.black : Color.white) : Color.gray)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(i < stage ? brand.primary : (i == stage ? (late ? Color.orange : brand.accent) : Color(hex: 0xECEAF2))))
                    }
                    .frame(maxWidth: .infinity)
                    Text(st.0).font(.caption2.weight(i == stage ? .bold : .medium))
                        .foregroundStyle(i <= stage ? Color.primary : Color.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

let parcels: [Parcel] = [
    Parcel(number: "NV4826 1193 0057", from: "phonez4less_99 (via FondleBay)", status: "Delayed — we're on it (ish)",
           eta: "Was due Tue 18 – Thu 20 Nov", photo: "warehouse", stage: 1, late: true, events: [
        TrackingEvent(title: "Parcel is having a little rest at our hub", detail: "Hinckley-ish Super Hub. It's had a long week.", time: "Wed 19 Nov, 03:12", warning: true),
        TrackingEvent(title: "Driver attempted to think about delivering", detail: "Thought about it. Decided against it.", time: "Tue 18 Nov, 17:46"),
        TrackingEvent(title: "Parcel went on a scenic detour", detail: "Spotted near Milton Keynes, then Milton Keynes again", time: "Mon 17 Nov, 21:40"),
        TrackingEvent(title: "We've got your parcel", detail: "Dropped off at ParcelNook, Croydon", time: "Sat 15 Nov, 16:05"),
        TrackingEvent(title: "Expecting your parcel", detail: "The sender told us it's coming", time: "Sat 15 Nov, 10:22"),
    ]),
    Parcel(number: "NV7731 0042 8815", from: "vintage_vibes_ldn (via Strippd)", status: "Out for delivery (spiritually)",
           eta: "Due Wed 25 – Thu 26 Nov", photo: "delivery-van", stage: 2, late: false, events: [
        TrackingEvent(title: "Out for delivery (spiritually)", detail: "Your driver Kev is out there somewhere", time: "Wed 25 Nov, 07:58", warning: true),
        TrackingEvent(title: "Parcel sorted by a very tired robot", time: "Tue 24 Nov, 02:30"),
        TrackingEvent(title: "We've got your parcel", detail: "Dropped off at ParcelNook, Hackney", time: "Mon 23 Nov, 16:21"),
    ]),
    Parcel(number: "NV1209 5567 3001", from: "cablekingdom", status: "Delivered — left in a safe place",
           eta: "Delivered Thu 23 Oct", photo: "parcel-single", stage: 3, late: false, events: [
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
                        Image(systemName: "shippingbox.fill").font(.title2).foregroundStyle(.black)
                            .frame(width: 44, height: 44).background(brand.accent, in: RoundedRectangle(cornerRadius: 12))
                        Text("big package").font(.system(size: 34, weight: .heavy, design: .rounded))
                        Spacer()
                        Image(systemName: "bell.fill").font(.title3)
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
                            BigPackageLive.start(number: number)
                        } label: {
                            Text("Track").font(.headline).foregroundStyle(.black)
                                .frame(width: 86, height: 52).background(brand.accent, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
                .foregroundStyle(.white)
                .padding(20)
                .padding(.top, 4)
                .background(
                    Color.clear
                        .overlay(Image("delivery-van").resizable().scaledToFill())
                        .overlay(LinearGradient(colors: [brand.primary.opacity(0.80), brand.primary.opacity(0.97)], startPoint: .top, endPoint: .bottom))
                        .clipped()
                    .ignoresSafeArea(edges: .top)
                )

                HStack(spacing: 10) {
                    quick("paperplane.fill", "Send")
                    quick("arrow.uturn.backward", "Returns")
                    quick("mappin.and.ellipse", "ParcelNooks")
                    quick("calendar", "Redeliver")
                }
                .padding(.horizontal, 16)

                SectionHeader(title: "Your recent parcels", action: "\(parcels.count) parcels")
                VStack(spacing: 10) {
                    ForEach(parcels, id: \.number) { p in
                        Button { nav.path.append(.track(p.number)) } label: {
                            Card(padding: 12) {
                                HStack(spacing: 14) {
                                    NevriPhoto(name: p.photo, width: 72, height: 72, radius: 12)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(p.number).font(.body.monospaced().weight(.bold)).foregroundStyle(.primary)
                                        Text("From \(p.from)").font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                                        let claimed = state.flag("claim.\(p.number)")
                                        Text(claimed ? "Claim submitted" : p.status)
                                            .font(.caption.weight(.bold))
                                            .padding(.horizontal, 8).padding(.vertical, 4)
                                            .foregroundStyle(claimed ? Color.white : (p.late ? Color.white : (p.stage == 3 ? Color.white : Color.black)))
                                            .background(Capsule().fill(claimed ? Color.green : (p.late ? Color.orange : (p.stage == 3 ? Color(hex: 0x2E8540) : brand.accent))))
                                    }
                                    Spacer(minLength: 4)
                                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
                                }
                            }
                        }.buttonStyle(.plain)
                    }
                }

                ZStack(alignment: .bottomLeading) {
                    Image("warehouse-racks").resizable().scaledToFill().frame(height: 150).frame(maxWidth: .infinity).clipped()
                    LinearGradient(colors: [.black.opacity(0.8), .clear], startPoint: .bottom, endPoint: .top)
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Did you know?", systemImage: "lightbulb.fill").font(.subheadline.weight(.bold)).foregroundStyle(brand.accent)
                        Text("93% of our parcels arrive. The other 7% are on a journey of self-discovery.")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    }
                    .padding(14)
                }
                .frame(height: 150).clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal, 16)
                .padding(.top, 4)
            }
            .padding(.bottom, 20)
        }
        .background(brand.background)
        .toolbar(.hidden, for: .navigationBar)
    }

    func quick(_ icon: String, _ title: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(brand.primary)
                .frame(width: 48, height: 48).background(brand.primary.opacity(0.10), in: Circle())
            Text(title).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(.white, in: RoundedRectangle(cornerRadius: 14))
    }
}

struct TrackView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var parcel: Parcel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                NevriPhoto(name: parcel.photo, height: 170, radius: 16)
                    .overlay(alignment: .bottomLeading) {
                        Label(parcel.late ? "Running late" : (parcel.stage == 3 ? "Delivered" : "On its way"),
                              systemImage: parcel.late ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.subheadline.weight(.bold))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .foregroundStyle(parcel.late ? Color.white : Color.black)
                            .background(Capsule().fill(parcel.late ? Color.orange : brand.accent))
                            .padding(12)
                    }
                    .padding(.horizontal, 16).padding(.top, 12)
                VStack(alignment: .leading, spacing: 6) {
                    Text(parcel.number).font(.title3.monospaced().weight(.bold))
                    Text("From \(parcel.from)").foregroundStyle(.secondary)
                    Text(parcel.status).font(.title2.weight(.bold)).foregroundStyle(brand.primary).padding(.top, 4)
                    Text(parcel.eta).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                Card { NevriProgress(stage: parcel.stage, late: parcel.late) }
                if let ref = state["claim.ref.\(parcel.number)"] {
                    InfoBanner(icon: "checkmark.seal.fill", title: "Claim submitted · \(ref)",
                               message: "We'll investigate within 10 working days. Or 11. Probably not 30.", color: .green)
                }
                Card {
                    Text("Parcel journey").font(.headline).padding(.bottom, 12)
                    NevriTimeline(events: parcel.events)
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
        ScrollView {
            VStack(spacing: 16) {
                NevriPhoto(name: "parcel-boxes", height: 200, radius: 16).padding(.horizontal, 16).padding(.top, 8)
                Text("Send a parcel from £2.89").font(.title2.weight(.bold))
                Text("Drop off at 8,000 ParcelNooks. Pick up eventually.").foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).padding(.horizontal, 24)
                PrimaryButton("Get a quote") {}.padding(.horizontal, 30)
            }
            .padding(.bottom, 20)
        }
        .background(nevriBrand.background)
        .navigationTitle("Send")
    }
}

struct NevriAccount: View {
    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    Image("avatar-3").resizable().scaledToFill().frame(width: 52, height: 52).clipShape(Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tom E. Rowe").font(.body.weight(.semibold))
                        Text("tom@example.com").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 6)
                RowCell(icon: "bell.badge.fill", title: "Notifications", subtitle: "Delay alerts: On (you'll get lots)", chevron: false)
                NavigationLink(value: NevriRoute.settings) { RowCell(icon: "gearshape.fill", title: "Settings", chevron: false) }
            }
        }
        .navigationTitle("Account")
    }
}


// MARK: - Live Activity: the delivery window that keeps slipping

import ActivityKit

enum BigPackageLive {
    static var timer: Timer?
    static let beats: [(String, String)] = [
        ("Out for delivery", "Today 14:00–18:00"),
        ("Driver is nearby-ish", "Today 16:00–21:00"),
        ("Driver attempted to think about delivering", "Today 19:00–23:59"),
        ("Parcel is having a little rest at our hub", "Tomorrow, probably"),
        ("We'll get there", "Eventually"),
    ]

    static func start(number: String) {
        LiveActivities.endAll(BigPackageActivityAttributes.self)
        let activity = LiveActivities.start(BigPackageActivityAttributes(trackingNumber: number.isEmpty ? "BP7734 2210 9GB" : number,
                                                                         sender: "Lingbuy"),
                                            .init(status: beats[0].0, window: beats[0].1, step: 3))
        var i = 0
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { t in
            i += 1
            guard i < beats.count else { t.invalidate(); return }
            // the progress bar goes *backwards* as the window slips
            LiveActivities.update(activity, .init(status: beats[i].0, window: beats[i].1, step: max(0, 3 - i)))
        }
    }
}
