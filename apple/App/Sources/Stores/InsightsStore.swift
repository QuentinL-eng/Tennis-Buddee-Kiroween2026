import Foundation
import Observation

/// Trends from stored shots (APP-15). Every number is computed here in code from saved values.
@MainActor @Observable
final class InsightsStore {
    struct DayPoint: Identifiable, Equatable {
        var id: Date { day }
        let day: Date
        let shots: Int
        let averageSwingSpeed: Double?
    }

    struct StrokeShare: Identifiable, Equatable {
        var id: String { stroke }
        let stroke: String
        let count: Int
        let averageSwingSpeed: Double
    }

    private(set) var week = WeeklySummary(totalSwings: 0, averageSpeedMetersPerSecond: nil, sweetSpotRate: nil,
                                          courtTimeSeconds: 0)
    private(set) var days: [DayPoint] = []
    private(set) var strokes: [StrokeShare] = []
    private(set) var spins: [StrokeShare] = []
    private(set) var bestSwingSpeed: Double?
    private(set) var totalShots = 0

    @ObservationIgnored private let persistence: Persistence

    init(persistence: Persistence) {
        self.persistence = persistence
        reload()
    }

    func reload(now: Date = Date()) {
        let sessions = persistence.sessions()
        let cal = Calendar.current
        let weekStart = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: now)) ?? now
        let weekSessions = sessions.filter { $0.startedAt >= weekStart }
        let weekShots = weekSessions.flatMap { $0.shots ?? [] }
        week = WeeklySummary(
            totalSwings: weekShots.count,
            averageSpeedMetersPerSecond: Self.mean(weekShots.filter(\.analysisAvailable).map(\.swingSpeed)),
            sweetSpotRate: Self.rate(weekShots.filter(\.sweetAvailable).map(\.isSweet)),
            courtTimeSeconds: weekSessions.map(HistoryStore.summary).map(\.durationSeconds).reduce(0, +))

        days = (0..<7).map { k in
            let day = cal.date(byAdding: .day, value: k, to: weekStart) ?? weekStart
            let shots = weekShots.filter { cal.isDate($0.receivedAt, inSameDayAs: day) }
            return DayPoint(day: day, shots: shots.count,
                            averageSwingSpeed: Self.mean(shots.filter(\.analysisAvailable).map(\.swingSpeed)))
        }

        let all = sessions.flatMap { $0.shots ?? [] }.filter(\.analysisAvailable)
        totalShots = all.count
        bestSwingSpeed = all.map(\.swingSpeed).max()
        let strokeNames = ["Forehand", "Backhand", "Serve", "Volley"], spinNames = ["Topspin", "Flat", "Slice"]
        strokes = Self.shares(all, key: \.strokeRaw, names: strokeNames)
        spins = Self.shares(all, key: \.spinRaw, names: spinNames)
    }

    private static func shares(_ shots: [ShotRecord], key: KeyPath<ShotRecord, Int>, names: [String]) -> [StrokeShare] {
        names.enumerated().compactMap { i, n in
            let s = shots.filter { $0[keyPath: key] == i }
            guard !s.isEmpty else { return nil }
            return StrokeShare(stroke: n, count: s.count, averageSwingSpeed: mean(s.map(\.swingSpeed)) ?? 0)
        }
    }

    static func mean(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }
    static func rate(_ v: [Bool]) -> Double? { v.isEmpty ? nil : Double(v.filter { $0 }.count) / Double(v.count) }
}
