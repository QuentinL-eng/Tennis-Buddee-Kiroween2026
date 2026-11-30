#if os(iOS)
import ActivityKit
import Foundation

/// The session on the Lock Screen and in the Dynamic Island. Compiled into both the app and the widget
/// extension (apple/App/project.yml), so the two sides cannot drift. Numbers are made by the app; the widget
/// only lays them out.
struct SessionActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var swings: Int
        /// Sweet-spot share, 0...100; nil when no hit had an audio verdict.
        var sweetPercent: Int?
        /// Last hit's ball speed with its unit, e.g. "54 mph"; nil before the first analysed hit.
        var lastSpeed: String?
        /// The clock shows the time since this date (paused stretches already taken out).
        var clockStart: Date
        /// Set while paused: the clock stands still at this moment.
        var pausedAt: Date?
    }

    var title: String
}
#endif
