import Foundation

// What the iPhone app and the watch app say to each other. This one file is compiled into both targets
// (apple/App/project.yml), so the two sides cannot drift apart. SI units on the wire (m/s); the watch only
// formats them with the unit the phone names. Nothing here is a racket measurement made up on the watch.

/// One analysed hit, as the shot flash shows it.
struct WatchShot: Codable, Equatable, Sendable {
    let id: String
    let stroke: String
    /// Ball speed, m/s.
    let ballSpeed: Double
    /// nil when the racket gave no sweet-spot verdict for this hit.
    let isSweet: Bool?
    /// This hit's ball speed over the best ball speed of the session, 0...1.
    let shareOfBest: Double
}

/// The live score, with every number the scoreboard draws.
struct WatchMatch: Codable, Equatable, Sendable {
    let opponent: String
    let pointsMe: String
    let pointsThem: String
    let gamesMe: Int
    let gamesThem: Int
    /// Games per finished set, me first.
    let finishedSets: [[Int]]
    let iServe: Bool
    let isOver: Bool
    let iWon: Bool
    let canUndo: Bool
    /// Plain point counting: points are whole numbers, no games or sets.
    var counting = false
}

/// The end-of-session numbers.
struct WatchSummary: Codable, Equatable, Sendable {
    let minutes: Int
    let swings: Int
    /// m/s; nil when no hit had an analysis.
    let topSpeed: Double?
    let sweetRate: Double?
    let tip: String?
}

/// Everything the watch needs to draw, sent after every change.
struct WatchSnapshot: Codable, Equatable, Sendable {
    /// When the phone made this snapshot. The watch drops one older than what it already shows, because the
    /// same state travels twice (message and context) and the copies can arrive out of order.
    var sentAt = Date.distantPast
    var racketReady = false
    var mph = true
    var recording = false
    var paused = false
    /// Session time already counted when the snapshot was made, seconds.
    var elapsedBase: TimeInterval = 0
    /// True while the clock runs. The watch adds the time since it received the snapshot, so the two clocks
    /// never have to agree.
    var clockRunning = false
    var swings = 0
    var sweetRate: Double?
    var averageSpeed: Double?
    var lastShot: WatchShot?
    var match: WatchMatch?
    /// Set once when a session ends; the watch shows it until dismissed. `summaryId` tells repeats apart.
    var summary: WatchSummary?
    var summaryId: UUID?

    func elapsed(at now: Date, receivedAt: Date) -> TimeInterval {
        elapsedBase + (clockRunning ? max(0, now.timeIntervalSince(receivedAt)) : 0)
    }
}

/// Watch to phone.
enum WatchCommand: String, Codable, Sendable {
    case start, pause, resume, end
    case startMatch, startCount, endMatch, pointMe, pointThem, undo
}

enum WatchWire {
    static let snapshotKey = "snapshot"
    static let commandKey = "command"

    static func encode(_ s: WatchSnapshot) -> [String: Any]? {
        (try? JSONEncoder().encode(s)).map { [snapshotKey: $0] }
    }

    static func snapshot(from message: [String: Any]) -> WatchSnapshot? {
        (message[snapshotKey] as? Data).flatMap { try? JSONDecoder().decode(WatchSnapshot.self, from: $0) }
    }

    static func command(from message: [String: Any]) -> WatchCommand? {
        (message[commandKey] as? String).flatMap(WatchCommand.init)
    }
}

/// Display rules for the watch screens (display choices, not measurements).
enum WatchMath {
    /// A session this long fills the outer ring. Assumed; a goal setting can replace it.
    static let swingGoal = 200
    /// Ball speed that fills the inner ring, m/s (about 80 mph). Assumed.
    static let speedRingFull = 35.8

    static func fraction(_ v: Double?, of full: Double) -> Double {
        guard let v, full > 0 else { return 0 }
        return min(1, max(0, v / full))
    }

    static func speedText(_ metersPerSecond: Double, mph: Bool) -> String {
        "\(Int((metersPerSecond * (mph ? 2.236936 : 3.6)).rounded()))"
    }

    static func unitText(mph: Bool) -> String { mph ? "mph" : "km/h" }

    static func clock(_ seconds: TimeInterval) -> String {
        let t = Int(max(0, seconds))
        return t >= 3600
            ? String(format: "%d:%02d:%02d", t / 3600, t % 3600 / 60, t % 60)
            : String(format: "%02d:%02d", t / 60, t % 60)
    }

    static func percent(_ v: Double?) -> String { v.map { "\(Int(($0 * 100).rounded()))%" } ?? "--" }
}
