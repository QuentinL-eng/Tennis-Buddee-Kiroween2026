import Foundation

// Screen data types and the placeholder values from the Figma Make design. When the stores
// exist, they produce these types and PlaceholderData is used only by previews.
// Physical values are SI (principle 3); views convert to display units such as mph.

struct Player: Sendable {
    let firstName: String
    let initials: String
    let isOnline: Bool
}

struct RacketStatus: Sendable {
    let name: String
    let isConnected: Bool
    let batteryPercent: Int
}

struct WeeklySummary: Sendable {
    let totalSwings: Int
    let averageSpeedMetersPerSecond: Double
    /// Fraction of shots on the sweet spot, 0...1.
    let sweetSpotRate: Double
    let courtTimeSeconds: Double
}

struct SessionSummary: Sendable {
    let date: Date
    let title: String
    let durationSeconds: Double
    let swingCount: Int
    let score: Int
}

struct LiveSessionSnapshot: Sendable {
    let elapsedSeconds: Double
    let swingCount: Int
    let lastSpeedMetersPerSecond: Double
    /// Fraction of shots on the sweet spot, 0...1.
    let sweetSpotRate: Double
    let tip: String
}

/// Everything the Home screen shows.
struct HomeContent: Sendable {
    let today: Date
    let player: Player
    let racket: RacketStatus
    let week: WeeklySummary
    let recentSession: SessionSummary?
}

enum PlaceholderData {
    static let home = HomeContent(
        today: date(year: 2025, month: 6, day: 16, hour: 9),
        player: Player(firstName: "Alex", initials: "AR", isOnline: true),
        racket: RacketStatus(name: "ACE Pro One", isConnected: true, batteryPercent: 84),
        week: WeeklySummary(
            totalSwings: 486,
            averageSpeedMetersPerSecond: 31.74,  // 71 mph
            sweetSpotRate: 0.78,
            courtTimeSeconds: 12_240  // 3.4 h
        ),
        recentSession: SessionSummary(
            date: date(year: 2025, month: 6, day: 14, hour: 8),
            title: "Morning practice",
            durationSeconds: 4_320,  // 1 h 12 min
            swingCount: 182,
            score: 84
        )
    )

    static let liveSession = LiveSessionSnapshot(
        elapsedSeconds: 1_123,  // 00:18:43
        swingCount: 64,
        lastSpeedMetersPerSecond: 33.08,  // 74 mph
        sweetSpotRate: 0.81,
        tip: "Keep your follow-through relaxed"
    )

    private static func date(year: Int, month: Int, day: Int, hour: Int) -> Date {
        let components = DateComponents(year: year, month: month, day: day, hour: hour)
        return Calendar(identifier: .gregorian).date(from: components) ?? .distantPast
    }
}
