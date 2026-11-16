import Foundation

// Sample values from the Figma Make design, for SwiftUI previews only. The running app gets its data from
// the stores.

enum PlaceholderData {
    static let home = HomeContent(
        today: date(year: 2025, month: 6, day: 16, hour: 9),
        player: Player(id: UUID(), name: "Alex Rivera", rightHanded: true),
        racket: RacketStatus(name: "ACE Pro One", isConnected: true, battery: .notFitted, isSimulated: false),
        week: WeeklySummary(
            totalSwings: 486,
            averageSpeedMetersPerSecond: 31.74,  // 71 mph
            sweetSpotRate: 0.78,
            courtTimeSeconds: 12_240  // 3.4 h
        ),
        recentSession: SessionSummary(
            id: UUID(),
            date: date(year: 2025, month: 6, day: 14, hour: 8),
            title: "Morning practice",
            durationSeconds: 4_320,  // 1 h 12 min
            swingCount: 182,
            averageSwingSpeed: 14.2,
            simulated: false
        )
    )

    private static func date(year: Int, month: Int, day: Int, hour: Int) -> Date {
        let components = DateComponents(year: year, month: month, day: day, hour: hour)
        return Calendar(identifier: .gregorian).date(from: components) ?? .distantPast
    }
}
