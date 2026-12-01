import Foundation

/// What a finished session adds up to, for the shareable recap card (DR-5). Pure data: the numbers come from
/// saved shots, a field with no data is left off, and nothing is written by a model.
struct SessionRecap: Equatable, Sendable, Identifiable {
    struct Row: Equatable, Sendable {
        let label: String
        let value: String
    }

    let id = UUID()
    let sessionId: UUID
    let title: String
    let date: Date
    /// Session clock time, paused stretches excluded.
    let durationSeconds: Double
    let hits: Int
    /// Fastest swing among analysed shots, m/s; nil when no shot was analysed.
    let topSwingSpeed: Double?
    /// Fraction of shots on the sweet spot, 0...1; nil when no shot had a sweet-spot verdict.
    let sweetRate: Double?
    /// The fastest analysed swing: the one whose swing film is on the card. Ties go to the earlier shot.
    let best: ShotItem?

    static func make(sessionId: UUID, title: String, date: Date, durationSeconds: Double, shots: [ShotItem]) -> SessionRecap {
        let analysed = shots.filter(\.analysed)
        let best = analysed.reduce(nil as ShotItem?) { current, s in
            guard let c = current else { return s }
            return s.swingSpeed > c.swingSpeed ? s : c
        }
        let judged = shots.compactMap(\.isSweet)
        return SessionRecap(sessionId: sessionId, title: title, date: date, durationSeconds: max(0, durationSeconds),
                            hits: shots.count, topSwingSpeed: best?.swingSpeed,
                            sweetRate: judged.isEmpty ? nil : Double(judged.filter { $0 }.count) / Double(judged.count),
                            best: best)
    }

    /// The lines on the card. Missing data is not shown as 0.
    func rows(unit: SpeedUnit) -> [Row] {
        var rows: [Row] = []
        if durationSeconds >= 1 {
            rows.append(Row(label: "Time", value: Duration.seconds(durationSeconds)
                .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))))
        }
        if hits > 0 { rows.append(Row(label: "Hits", value: "\(hits)")) }
        if let v = topSwingSpeed { rows.append(Row(label: "Top swing", value: "\(unit.format(v)) \(unit.label)")) }
        if let r = sweetRate { rows.append(Row(label: "Sweet spot", value: "\(Int((r * 100).rounded()))%")) }
        return rows
    }
}
