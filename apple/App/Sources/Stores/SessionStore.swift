import Foundation
import Observation
import RacketKit

/// The session being recorded (APP-10, APP-11). Every shot is saved here before the racket gets its ack.
/// A shot that arrives with no session running (backlog from earlier play) opens a session of its own.
@MainActor @Observable
final class SessionStore {
    private(set) var activeId: UUID?
    private(set) var activeStartedAt: Date?
    private(set) var liveShots: [ShotItem] = []
    /// Bumped on every saved shot so history and insights can refresh.
    private(set) var revision = 0

    @ObservationIgnored private let persistence: Persistence
    @ObservationIgnored private let settings: SettingsStore

    init(persistence: Persistence, settings: SettingsStore) {
        self.persistence = persistence
        self.settings = settings
    }

    var isRecording: Bool { activeId != nil }
    var lastShot: ShotItem? { liveShots.last }

    var sweetSpotRate: Double? {
        let judged = liveShots.compactMap(\.isSweet)
        return judged.isEmpty ? nil : Double(judged.filter { $0 }.count) / Double(judged.count)
    }

    func start(simulated: Bool) {
        guard activeId == nil else { return }
        let hour = Calendar.current.component(.hour, from: Date())
        let title = hour < 12 ? "Morning practice" : hour < 18 ? "Afternoon practice" : "Evening practice"
        guard let s = try? persistence.newSession(title: title, simulated: simulated, playerId: settings.activePlayerId)
        else { return }
        activeId = s.id
        activeStartedAt = s.startedAt
        liveShots = []
    }

    func stop() {
        guard let id = activeId, let s = persistence.session(id) else { activeId = nil; return }
        s.endedAt = Date()
        try? persistence.save()
        if (s.shots ?? []).isEmpty { try? persistence.delete(s) }
        activeId = nil
        activeStartedAt = nil
        revision += 1
    }

    /// ShotDelivery's save step. Throwing means the racket keeps the shot and resends it.
    func save(_ shot: Shot, simulated: Bool) throws {
        if activeId == nil { start(simulated: simulated) }
        guard let id = activeId, let s = persistence.session(id) else { throw CocoaError(.fileWriteUnknown) }
        try persistence.add(shot, simulated: simulated, to: s)
        let records = (s.shots ?? []).sorted { $0.receivedAt < $1.receivedAt }
        if let r = records.last { liveShots.append(ShotItem(r, index: records.count)) }
        revision += 1
    }
}

extension ShotItem {
    init(_ r: ShotRecord, index: Int) {
        let strokes = ["Forehand", "Backhand", "Serve", "Volley"], spins = ["Topspin", "Flat", "Slice"]
        self.init(id: "\(r.simulated ? "s" : "r")\(r.racketShotId)", index: index, receivedAt: r.receivedAt,
                  analysed: r.analysisAvailable,
                  stroke: r.analysisAvailable && r.strokeRaw < 4 ? strokes[r.strokeRaw] : "Unknown",
                  spin: r.analysisAvailable && r.spinRaw < 3 ? spins[r.spinRaw] : "Unknown",
                  swingSpeed: r.swingSpeed, ballSpeed: r.ballSpeed, ballSpin: r.ballSpin, faceAngle: r.faceAngle,
                  swingPath: r.swingPath, impactAlong: r.impactAlong, impactAcross: r.impactAcross,
                  isSweet: r.sweetAvailable ? r.isSweet : nil, saturated: r.saturated)
    }
}
