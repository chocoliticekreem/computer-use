// Shared SwiftUI kit for the Tomer parody apps. Everything here is fake and local:
// no network, no logins, no payments. App-specific code lives in Apps/<Name>/.
import SwiftUI

// MARK: - Brand

struct Brand {
    var name: String
    var primary: Color
    var onPrimary: Color = .white
    var accent: Color
    var background: Color = Color(hex: 0xF4F5F7)
}

private struct BrandKey: EnvironmentKey {
    static let defaultValue = Brand(name: "Mock", primary: .blue, accent: .orange)
}

private struct PopToRootKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var brand: Brand {
        get { self[BrandKey.self] }
        set { self[BrandKey.self] = newValue }
    }
    /// Pops the current tab's NavigationStack back to its root (set by each app).
    var popToRoot: () -> Void {
        get { self[PopToRootKey.self] }
        set { self[PopToRootKey.self] = newValue }
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

func gbp(_ v: Double) -> String { String(format: "£%.2f", v) }

// MARK: - Persisted demo state

/// Tiny key/value store persisted in UserDefaults so refunds, claims and messages survive relaunch
/// until "Reset demo data" is tapped.
final class DemoState: ObservableObject {
    private let key = "demo.state.v1"
    @Published private(set) var values: [String: String] = [:]

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let v = try? JSONDecoder().decode([String: String].self, from: data) {
            values = v
        }
    }

    subscript(_ k: String) -> String? {
        get { values[k] }
        set {
            values[k] = newValue
            save()
        }
    }

    func flag(_ k: String) -> Bool { values[k] == "1" }
    func setFlag(_ k: String, _ on: Bool = true) { self[k] = on ? "1" : nil }

    func decode<T: Decodable>(_ k: String, as: T.Type) -> T? {
        guard let s = values[k], let d = s.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }

    func encode<T: Encodable>(_ k: String, _ v: T) {
        if let d = try? JSONEncoder().encode(v) { self[k] = String(data: d, encoding: .utf8) }
    }

    /// A stable reference number for a given flow, e.g. ref("refund", prefix: "GR-") -> GR-48213.
    func ref(_ k: String, prefix: String, digits: Int = 5) -> String {
        if let r = values["ref." + k] { return r }
        let lo = Int(pow(10.0, Double(digits - 1)))
        let r = prefix + String(Int.random(in: lo..<(lo * 10)))
        self["ref." + k] = r
        return r
    }

    func reset() {
        values = [:]
        UserDefaults.standard.removeObject(forKey: key)
    }

    private func save() {
        if let d = try? JSONEncoder().encode(values) { UserDefaults.standard.set(d, forKey: key) }
    }
}

// MARK: - Bars, headers, rows

/// Big branded header used at the top of home screens.
struct TopBar<Trailing: View>: View {
    @Environment(\.brand) var brand
    var title: String
    var subtitle: String? = nil
    var dark: Bool = true
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                if let subtitle {
                    Text(subtitle).font(.subheadline.weight(.medium)).opacity(0.85)
                }
                Text(title).font(.system(size: 30, weight: .heavy, design: .rounded))
            }
            Spacer()
            trailing()
        }
        .foregroundStyle(dark ? brand.onPrimary : Color.primary)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        .background(dark ? brand.primary : Color.white)
    }
}

extension TopBar where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, dark: Bool = true) {
        self.init(title: title, subtitle: subtitle, dark: dark) { EmptyView() }
    }
}

struct SectionHeader: View {
    var title: String
    var action: String? = nil
    var body: some View {
        HStack {
            Text(title).font(.title3.weight(.bold))
            Spacer()
            if let action { Text(action).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 6)
    }
}

/// A standard tappable list row: icon tile, title, subtitle, trailing text, chevron.
struct RowCell: View {
    @Environment(\.brand) var brand
    var icon: String? = nil
    var iconColor: Color? = nil
    var title: String
    var subtitle: String? = nil
    var trailing: String? = nil
    var chevron: Bool = true

    var body: some View {
        HStack(spacing: 14) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(iconColor ?? brand.primary)
                    .frame(width: 44, height: 44)
                    .background((iconColor ?? brand.primary).opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.body.weight(.semibold)).foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                if let subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing).font(.body.weight(.semibold)).foregroundStyle(.primary)
            }
            if chevron {
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .frame(minHeight: 64)
        .contentShape(Rectangle())
    }
}

/// White rounded card container.
struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.05), radius: 6, y: 2)
            .padding(.horizontal, 16)
    }
}

struct Badge: View {
    var text: String
    var color: Color
    var filled: Bool = false
    var body: some View {
        Text(text)
            .font(.caption.weight(.bold))
            .padding(.horizontal, 8).padding(.vertical, 4)
            .foregroundStyle(filled ? .white : color)
            .background(filled ? color : color.opacity(0.14), in: Capsule())
    }
}

/// A label/value line used in price breakdowns.
struct PriceLine: View {
    var label: String
    var value: String
    var bold: Bool = false
    var info: String? = nil
    var strike: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(bold ? .headline : .body)
                if let info { Text(info).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            if let strike {
                Text(strike).strikethrough().foregroundStyle(.secondary)
            }
            Text(value).font(bold ? .headline : .body)
        }
        .padding(.vertical, 6)
    }
}

/// Info banner like the "Simple Delivery" boxes real marketplace apps show.
struct InfoBanner: View {
    var icon: String = "info.circle.fill"
    var title: String
    var message: String
    var color: Color = .blue
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.bold))
                Text(message).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 16)
    }
}

// MARK: - Buttons

struct PrimaryButton: View {
    @Environment(\.brand) var brand
    var title: String
    var color: Color? = nil
    var textColor: Color? = nil
    var disabled: Bool = false
    var action: () -> Void

    init(_ title: String, color: Color? = nil, textColor: Color? = nil, disabled: Bool = false,
         action: @escaping () -> Void) {
        self.title = title
        self.color = color
        self.textColor = textColor
        self.disabled = disabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 56)
                .foregroundStyle(textColor ?? brand.onPrimary)
                .background(disabled ? Color.gray.opacity(0.35) : (color ?? brand.primary),
                            in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

struct SecondaryButton: View {
    @Environment(\.brand) var brand
    var title: String
    var action: () -> Void
    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(brand.primary)
                .background(RoundedRectangle(cornerRadius: 14).stroke(brand.primary, lineWidth: 2))
        }
        .buttonStyle(.plain)
    }
}

/// Pins a primary action to the bottom of the screen above the home indicator.
struct BottomBar<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(spacing: 10) { content() }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .background(.white)
            .overlay(alignment: .top) { Divider() }
    }
}

// MARK: - Selection rows

/// Radio-style choice row (reasons, options).
struct ChoiceRow: View {
    @Environment(\.brand) var brand
    var title: String
    var subtitle: String? = nil
    var selected: Bool
    var checkbox: Bool = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: checkbox ? (selected ? "checkmark.square.fill" : "square")
                                           : (selected ? "largecircle.fill.circle" : "circle"))
                    .font(.title2)
                    .foregroundStyle(selected ? brand.primary : Color.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.medium)).foregroundStyle(.primary)
                    if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(.secondary) }
                }
                Spacer()
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Multiline text box with a placeholder.
struct TextBox: View {
    var placeholder: String
    @Binding var text: String
    var body: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $text)
                .frame(minHeight: 120)
                .padding(8)
                .scrollContentBackground(.hidden)
            if text.isEmpty {
                Text(placeholder).foregroundStyle(.tertiary).padding(.horizontal, 13).padding(.vertical, 16)
                    .allowsHitTesting(false)
            }
        }
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.3)))
        .padding(.horizontal, 16)
    }
}

/// Dashed "Add photo" box (no camera access; tapping toggles a fake attached photo).
struct PhotoPlaceholder: View {
    @Environment(\.brand) var brand
    @State private var attached = false
    var label: String = "Add a photo (optional)"
    var body: some View {
        Button { attached.toggle() } label: {
            HStack(spacing: 12) {
                Image(systemName: attached ? "photo.fill" : "camera.fill").font(.title2)
                Text(attached ? "1 photo attached · Tap to remove" : label).font(.body.weight(.medium))
                Spacer()
            }
            .foregroundStyle(brand.primary)
            .padding(18)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 12)
                .strokeBorder(brand.primary.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [7, 5])))
            .padding(.horizontal, 16)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Confirmation

/// Full-screen "it worked" screen with a big tick, a reference number and an optional amount.
struct ConfirmationView: View {
    @Environment(\.brand) var brand
    var title: String
    var message: String
    var reference: String? = nil
    var amount: String? = nil
    var amountLabel: String = "Amount"
    var doneTitle: String = "Done"
    var onDone: () -> Void

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 96))
                .foregroundStyle(brand.primary)
            Text(title).font(.title.weight(.bold)).multilineTextAlignment(.center)
            Text(message).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            VStack(spacing: 0) {
                if let amount {
                    PriceLine(label: amountLabel, value: amount, bold: true)
                    if reference != nil { Divider() }
                }
                if let reference { PriceLine(label: "Reference", value: reference, bold: true) }
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
            .background(Color(hex: 0xF4F5F7), in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 24)
            .opacity(amount == nil && reference == nil ? 0 : 1)
            Spacer()
            PrimaryButton(doneTitle, action: onDone).padding(.horizontal, 20).padding(.bottom, 12)
        }
        .background(Color.white.ignoresSafeArea())
    }
}

// MARK: - Chat

struct ChatMessage: Codable, Identifiable, Hashable {
    var id = UUID()
    var text: String
    var mine: Bool
    var time: String
}

/// Message thread with a grey "Send a message..." field and a send arrow. Messages persist in DemoState.
struct ChatView: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    var key: String
    var title: String
    var subtitle: String? = nil
    var seed: [ChatMessage]
    var placeholder: String = "Send a message..."
    var header: AnyView? = nil
    @State private var draft = ""
    @FocusState private var focused: Bool

    private var messages: [ChatMessage] { state.decode(key, as: [ChatMessage].self) ?? seed }

    var body: some View {
        VStack(spacing: 0) {
            if let header { header }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(messages) { m in bubble(m).id(m.id) }
                    }
                    .padding(16)
                }
                .onChange(of: messages.count) {
                    if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
                .onAppear { if let last = messages.last { proxy.scrollTo(last.id, anchor: .bottom) } }
            }
            HStack(spacing: 10) {
                TextField(placeholder, text: $draft, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($focused)
                    .submitLabel(.send)
                    .onSubmit(send)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(Color(hex: 0xEDEEF0), in: RoundedRectangle(cornerRadius: 22))
                Button(action: send) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(draft.trimmingCharacters(in: .whitespaces).isEmpty ? Color.gray.opacity(0.5) : brand.primary)
                }
                .accessibilityLabel("Send")
                .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(.white)
            .overlay(alignment: .top) { Divider() }
        }
        .background(Color(hex: 0xF7F7F8))
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func bubble(_ m: ChatMessage) -> some View {
        HStack {
            if m.mine { Spacer(minLength: 50) }
            VStack(alignment: m.mine ? .trailing : .leading, spacing: 4) {
                Text(m.text)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .foregroundStyle(m.mine ? brand.onPrimary : .primary)
                    .background(m.mine ? brand.primary : Color.white, in: RoundedRectangle(cornerRadius: 18))
                    .shadow(color: .black.opacity(m.mine ? 0 : 0.05), radius: 2, y: 1)
                Text(m.time).font(.caption2).foregroundStyle(.secondary)
            }
            if !m.mine { Spacer(minLength: 50) }
        }
    }

    private func send() {
        let t = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        state.encode(key, messages + [ChatMessage(text: t, mine: true, time: "Today " + f.string(from: Date()))])
        draft = ""
    }
}

// MARK: - Tracking timeline

struct TrackingEvent: Hashable {
    var title: String
    var detail: String? = nil
    var time: String
    var done: Bool = true
    var warning: Bool = false
}

struct TrackingTimeline: View {
    @Environment(\.brand) var brand
    var events: [TrackingEvent]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(events.enumerated()), id: \.offset) { i, e in
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 0) {
                        Circle()
                            .fill(e.warning ? Color.orange : (e.done ? brand.primary : Color.gray.opacity(0.35)))
                            .frame(width: 16, height: 16)
                            .overlay(Circle().stroke(Color.white, lineWidth: 3))
                        if i < events.count - 1 {
                            Rectangle().fill(Color.gray.opacity(0.3)).frame(width: 2).frame(minHeight: 44)
                        }
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(e.title).font(.body.weight(i == 0 ? .bold : .medium))
                            .foregroundStyle(e.done ? Color.primary : Color.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let d = e.detail {
                            Text(d).font(.subheadline).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Text(e.time).font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 14)
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

// MARK: - Settings + reset

/// Standard settings screen: app-specific rows on top, then "Reset demo data" and a parody disclaimer.
struct DemoSettingsView<Extra: View>: View {
    @Environment(\.brand) var brand
    @EnvironmentObject var state: DemoState
    @ViewBuilder var extra: () -> Extra
    @State private var confirmReset = false
    @State private var didReset = false

    var body: some View {
        Form {
            extra()
            Section {
                Button(role: .destructive) { confirmReset = true } label: {
                    Label("Reset demo data", systemImage: "arrow.counterclockwise").font(.body.weight(.semibold))
                }
                .frame(minHeight: 44)
                if didReset { Text("Demo data reset.").foregroundStyle(.secondary) }
            } footer: {
                Text("Clears refunds, claims, messages and orders made in this demo app.")
            }
            Section {
                Text("\(brand.name) is a parody app built for a hackathon demo. Nothing here is real: no accounts, no network, no payments.")
                    .font(.footnote).foregroundStyle(.secondary)
            } header: { Text("About") }
        }
        .navigationTitle("Settings")
        .confirmationDialog("Reset all demo data?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset demo data", role: .destructive) {
                state.reset()
                didReset = true
            }
            Button("Keep data", role: .cancel) {}
        }
    }
}

extension DemoSettingsView where Extra == EmptyView {
    init() { self.init { EmptyView() } }
}

// MARK: - Misc

/// Search field styled like the big rounded search bars on home screens.
struct SearchField: View {
    var placeholder: String
    @Binding var text: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.gray)
            TextField(placeholder, text: $text, prompt: Text(placeholder).foregroundStyle(Color.gray))
                .foregroundStyle(Color.black)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.gray) }
                    .accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.gray.opacity(0.2)))
    }
}

/// A coloured tile with an SF Symbol, standing in for product / food photos.
struct SymbolTile: View {
    var symbol: String
    var color: Color
    var size: CGFloat = 64
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [color, color.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: size * 0.22))
    }
}
