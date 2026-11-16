import Foundation
import Observation
import RacketKit

/// Past sessions and their shots (APP-12): list, rename, delete, shot detail with the swing film.
@MainActor @Observable
final class HistoryStore {
    private(set) var sessions: [SessionSummary] = []
    @ObservationIgnored private let persistence: Persistence

    init(persistence: Persistence) {
        self.persistence = persistence
        reload()
    }

    func reload() {
        sessions = persistence.sessions().map(Self.summary)
    }

    static func summary(_ s: SessionRecord) -> SessionSummary {
        let shots = s.shots ?? []
        let analysed = shots.filter(\.analysisAvailable)
        let end = s.endedAt ?? shots.map(\.receivedAt).max() ?? s.startedAt
        return SessionSummary(id: s.id, date: s.startedAt, title: s.title,
                              durationSeconds: max(0, end.timeIntervalSince(s.startedAt)), swingCount: shots.count,
                              averageSwingSpeed: analysed.isEmpty ? nil
                                  : analysed.map(\.swingSpeed).reduce(0, +) / Double(analysed.count),
                              simulated: s.simulated)
    }

    func shots(in id: UUID) -> [ShotItem] {
        let records = (persistence.session(id)?.shots ?? []).sorted { $0.receivedAt < $1.receivedAt }
        return records.enumerated().map { ShotItem($1, index: $0 + 1) }
    }

    func summary(_ id: UUID) -> SessionSummary? { persistence.session(id).map(Self.summary) }

    func rename(_ id: UUID, to title: String) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let s = persistence.session(id) else { return }
        s.title = t
        try? persistence.save()
        reload()
    }

    func delete(_ id: UUID) {
        guard let s = persistence.session(id) else { return }
        try? persistence.delete(s)
        reload()
    }

    /// Orientation through the shot's window, from core's filter (RacketKit.SwingFilm), and the impact frame.
    func swingFilm(session id: UUID, shotId: String) -> (frames: [Orientation], impact: Int)? {
        guard let r = (persistence.session(id)?.shots ?? []).first(where: {
            "\($0.simulated ? "s" : "r")\($0.racketShotId)" == shotId
        }) else { return nil }
        let samples = Persistence.unpack(r.window)
        let shot = Shot(summary: ShotSummary(sampleRate: UInt16(r.sampleRate)), window: samples, accelScale: 0,
                        gyroScale: 0, highgScale: 0)
        guard let qs = try? SwingFilm.orientations(shot) else { return nil }
        let frames = qs.map { Orientation(w: Double($0.w), x: Double($0.x), y: Double($0.y), z: Double($0.z)) }
        return (frames, min(frames.count - 1, SwingFilm.impactIndex))
    }
}
