import Foundation
#if canImport(ActivityKit)
import ActivityKit

/// Ryde Me: driver on the way. Shared by the app (starts it) and the widget extension (draws it).
struct RydeActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var status: String          // "Driver on the way", "Arriving now", "On trip"
        var etaMinutes: Int
        var arrival: Date           // drives the live countdown
        var progress: Double        // 0...1 towards pickup
    }
    var driverName: String
    var car: String
    var plate: String
    var tier: String
    var destination: String
    var price: String
}

/// Eat Me: order on its way.
struct EatMeActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var status: String          // "Order accepted", "Being prepared", "Rider on the way", "Delivered"
        var step: Int               // 0...3
        var arrival: Date
    }
    var restaurant: String
    var items: String
    var total: String
}

/// Big Package: parcel tracking that never quite arrives.
struct BigPackageActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var status: String
        var window: String          // "Today 14:00–18:00" (slips)
        var step: Int               // 0...4
    }
    var trackingNumber: String
    var sender: String
}

enum LiveActivities {
    /// Starts a Live Activity if allowed; silently does nothing otherwise (simulator, disabled in Settings).
    @discardableResult
    static func start<A: ActivityAttributes>(_ attrs: A, _ state: A.ContentState, staleIn: TimeInterval = 3600) -> Activity<A>? {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return nil }
        return try? Activity.request(attributes: attrs,
                                     content: .init(state: state, staleDate: Date().addingTimeInterval(staleIn)),
                                     pushType: nil)
    }

    static func update<A: ActivityAttributes>(_ activity: Activity<A>?, _ state: A.ContentState) {
        guard let activity else { return }
        Task { await activity.update(.init(state: state, staleDate: nil)) }
    }

    static func endAll<A: ActivityAttributes>(_ type: A.Type) {
        Task { for a in Activity<A>.activities { await a.end(nil, dismissalPolicy: .immediate) } }
    }
}
#endif
