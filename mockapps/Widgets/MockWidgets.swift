import ActivityKit
import SwiftUI
import WidgetKit

// One widget extension per host app (bundle ids must nest), each compiled with a WIDGET_* flag
// so it only registers its own app's Live Activity.

@main
struct MockWidgets: WidgetBundle {
    var body: some Widget {
        #if WIDGET_RYDE
        RydeLiveActivity()
        #elseif WIDGET_EATME
        EatMeLiveActivity()
        #else
        BigPackageLiveActivity()
        #endif
    }
}

// MARK: - Ryde Me

struct RydeLiveActivity: Widget {
    #if PULL
    static let accent = Color(red: 0.90, green: 0.10, blue: 0.50)   // Pull pink
    #else
    static let accent = Color(red: 0.17, green: 0.83, blue: 0.48)   // Ryde green
    #endif
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RydeActivityAttributes.self) { ctx in
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(.white).frame(width: 52, height: 52)
                    Image(systemName: "car.side.fill").font(.system(size: 24)).foregroundStyle(.black)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(ctx.state.status).font(.headline).foregroundStyle(.white)
                    Text("\(ctx.attributes.driverName) · \(ctx.attributes.car)").font(.subheadline).foregroundStyle(.white.opacity(0.75))
                    ProgressView(value: ctx.state.progress).tint(Self.accent)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(timerInterval: Date()...max(ctx.state.arrival, Date()), countsDown: true)
                        .font(.title2.monospacedDigit().bold()).foregroundStyle(.white).multilineTextAlignment(.trailing)
                        .frame(width: 80)
                    Text(ctx.attributes.plate).font(.caption.bold()).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(.yellow, in: RoundedRectangle(cornerRadius: 4)).foregroundStyle(.black)
                }
            }
            .padding(16)
            .activityBackgroundTint(.black)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label { Text(ctx.attributes.tier).font(.caption.bold()) } icon: { Image(systemName: "car.side.fill") }
                        .foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: Date()...max(ctx.state.arrival, Date()), countsDown: true)
                        .font(.title3.monospacedDigit().bold()).frame(width: 64).foregroundStyle(Self.accent)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(ctx.state.status) · \(ctx.attributes.driverName)").font(.subheadline.bold())
                        Text("\(ctx.attributes.car) · \(ctx.attributes.plate) · to \(ctx.attributes.destination)")
                            .font(.caption).foregroundStyle(.secondary)
                        ProgressView(value: ctx.state.progress).tint(Self.accent)
                    }
                }
            } compactLeading: {
                Image(systemName: "car.side.fill").foregroundStyle(Self.accent)
            } compactTrailing: {
                Text(timerInterval: Date()...max(ctx.state.arrival, Date()), countsDown: true)
                    .monospacedDigit().frame(width: 44).foregroundStyle(Self.accent)
            } minimal: {
                Image(systemName: "car.side.fill").foregroundStyle(Self.accent)
            }
        }
    }
}

// MARK: - Eat Me

struct EatMeLiveActivity: Widget {
    #if MUNCHBOX
    static let teal = Color(red: 0.10, green: 0.77, blue: 0.35)   // Munch Box green
    #else
    static let teal = Color(red: 0.08, green: 0.78, blue: 0.71)
    #endif
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: EatMeActivityAttributes.self) { ctx in
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "takeoutbag.and.cup.and.straw.fill").foregroundStyle(Self.teal)
                    Text(ctx.attributes.restaurant).font(.headline)
                    Spacer()
                    Text(timerInterval: Date()...max(ctx.state.arrival, Date()), countsDown: true)
                        .font(.headline.monospacedDigit()).frame(width: 70).multilineTextAlignment(.trailing)
                }
                Text(ctx.state.status).font(.title3.bold())
                HStack(spacing: 4) {
                    ForEach(0..<4) { i in
                        Capsule().fill(i <= ctx.state.step ? Self.teal : Color.gray.opacity(0.3)).frame(height: 6)
                    }
                }
                Text("\(ctx.attributes.items) · \(ctx.attributes.total)").font(.caption).foregroundStyle(.secondary)
            }
            .padding(16)
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: "takeoutbag.and.cup.and.straw.fill").foregroundStyle(Self.teal) }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: Date()...max(ctx.state.arrival, Date()), countsDown: true)
                        .monospacedDigit().frame(width: 60).foregroundStyle(Self.teal)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading) {
                        Text(ctx.state.status).font(.headline)
                        Text(ctx.attributes.restaurant).font(.caption).foregroundStyle(.secondary)
                    }
                }
            } compactLeading: {
                Image(systemName: "takeoutbag.and.cup.and.straw.fill").foregroundStyle(Self.teal)
            } compactTrailing: {
                Text(timerInterval: Date()...max(ctx.state.arrival, Date()), countsDown: true)
                    .monospacedDigit().frame(width: 44).foregroundStyle(Self.teal)
            } minimal: {
                Image(systemName: "takeoutbag.and.cup.and.straw.fill").foregroundStyle(Self.teal)
            }
        }
    }
}

// MARK: - Big Package

struct BigPackageLiveActivity: Widget {
    static let purple = Color(red: 0.29, green: 0.17, blue: 0.72)
    static let yellow = Color(red: 1.0, green: 0.82, blue: 0.25)
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BigPackageActivityAttributes.self) { ctx in
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "shippingbox.fill").foregroundStyle(Self.yellow)
                    Text("Big Package").font(.headline).foregroundStyle(.white)
                    Spacer()
                    Text(ctx.attributes.trackingNumber).font(.caption.monospaced()).foregroundStyle(.white.opacity(0.7))
                }
                Text(ctx.state.status).font(.title3.bold()).foregroundStyle(.white)
                Text(ctx.state.window).font(.subheadline).foregroundStyle(Self.yellow)
                HStack(spacing: 4) {
                    ForEach(0..<5) { i in
                        Capsule().fill(i <= ctx.state.step ? Self.yellow : Color.white.opacity(0.25)).frame(height: 6)
                    }
                }
            }
            .padding(16)
            .activityBackgroundTint(Self.purple)
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: "shippingbox.fill").foregroundStyle(Self.yellow) }
                DynamicIslandExpandedRegion(.trailing) { Text(ctx.state.window).font(.caption).foregroundStyle(Self.yellow) }
                DynamicIslandExpandedRegion(.bottom) { Text(ctx.state.status).font(.headline) }
            } compactLeading: {
                Image(systemName: "shippingbox.fill").foregroundStyle(Self.yellow)
            } compactTrailing: {
                Text("\(ctx.state.step + 1)/5").monospacedDigit().foregroundStyle(Self.yellow)
            } minimal: {
                Image(systemName: "shippingbox.fill").foregroundStyle(Self.yellow)
            }
        }
    }
}
