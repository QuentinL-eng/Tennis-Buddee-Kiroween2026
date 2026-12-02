import AgentKit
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
    /// A coach drill being played (CO-8) and the hits that counted toward its target so far.
    private(set) var drillRun: DrillRun?
    /// The result of the drill that just ended, shown until the player dismisses it (DR-1, DC-5). Carries
    /// the challenge start day when the run was the Drill of the Day.
    private(set) var finishedDrill: FinishedDrill?
    var drill: Drill? { drillRun?.drill }
    var drillCount: Int { drillRun?.counted ?? 0 }

    /// A drill that just ended, with enough to route its result (DR-1) and, for a challenge run, the start
    /// day the attempt counts for (DC-3a).
    struct FinishedDrill: Equatable, Sendable {
        let drill: Drill
        let result: DrillResult
        let challengeDate: Date?
        var isChallenge: Bool { challengeDate != nil }
    }

    /// The counted hits a challenge needs under the `-uitest-daily` launch flag, so UI tests and the demo
    /// video can finish in seconds. Unit: hits. Provenance: test-only, for UI tests and the demo video.
    static let uitestDailyTarget = 2
    /// The challenge target for a set of launch arguments: the short target only under `-uitest-daily`;
    /// otherwise nil, so the challenge uses the drill library's own `reps × sets` (DC-1, DC-2).
    static func challengeTarget(arguments: [String]) -> Int? {
        arguments.contains("-uitest-daily") ? uitestDailyTarget : nil
    }

    private var pausedAt: Date?
    @ObservationIgnored private var pausedTotal: TimeInterval = 0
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
        pausedAt = nil
        pausedTotal = 0
        lastEnded = nil
        lastRecap = nil
        liveShots = []
    }

    /// Starts a session with a drill: a countdown, then the target (the player's own, else the drill's default).
    func startDrill(_ d: Drill, simulated: Bool, countdown: TimeInterval = DrillRun.countdownSeconds, now: Date = Date()) {
        start(simulated: simulated)
        finishedDrill = nil
        challengeMode = nil
        drillRun = DrillRun(drill: d, customTarget: settings.drillTarget, startsAt: now.addingTimeInterval(countdown))
    }

    /// Starts today's Drill of the Day (DC-1): the pick and the attempt's calendar day both come from `now`.
    /// The player's own drill-target setting (DR-2) never applies; the short target exists only under the
    /// `-uitest-daily` launch flag (UI tests, demo video). `arguments` defaults to the real launch
    /// arguments; tests pass a simulated set.
    func startDailyChallenge(simulated: Bool, countdown: TimeInterval = DrillRun.countdownSeconds, now: Date = Date(),
                             arguments: [String] = ProcessInfo.processInfo.arguments) {
        let drill = DailyChallenge.drill(for: now, simulated: simulated)
        let target = Self.challengeTarget(arguments: arguments)
        start(simulated: simulated)
        finishedDrill = nil
        challengeMode = simulated
        drillRun = DrillRun(drill: drill, customTarget: target,
                            startsAt: now.addingTimeInterval(countdown), challengeDate: now)
    }

    /// Ends the drill, keeping its result for the screen. A challenge run with data is handed to the
    /// challenge sink, which records the attempt against the run's start day (DC-3a; DC-3b: "no data" is
    /// never recorded).
    func endDrill() {
        guard let run = drillRun else { return }
        finishedDrill = FinishedDrill(drill: run.drill, result: run.result, challengeDate: run.challengeDate)
        if let startedAt = run.challengeDate, let mode = challengeMode, run.result.outcome != .noData {
            challengeEnded?(startedAt, mode, run.drill, run.result)
        }
        challengeMode = nil
        drillRun = nil
    }

    /// Set by AppStores: records a finished challenge attempt (wiring, DC-3a). Takes the run's racket mode
    /// (DC-3e), not the current setting.
    var challengeEnded: ((Date, Bool, Drill, DrillResult) -> Void)?
    /// The racket mode the running challenge was started in; nil when no challenge is running.
    private(set) var challengeMode: Bool?
    func dismissDrillResult() { finishedDrill = nil }
    func skipDrillRest() { drillRun?.skipRest() }
    var drillDone: Bool { drillRun?.isDone ?? false }
    /// Freezes the session clock. Hits that arrive while paused are still saved and counted: none is lost.
    func pause() {
        guard isRecording, pausedAt == nil else { return }
        pausedAt = Date()
    }

    func resume() {
        guard let p = pausedAt else { return }
        pausedTotal += Date().timeIntervalSince(p)
        pausedAt = nil
    }

    var isPaused: Bool { pausedAt != nil }

    /// Session time without the paused stretches.
    func elapsed(at now: Date = Date()) -> TimeInterval {
        guard let start = activeStartedAt else { return 0 }
        return max(0, (pausedAt ?? now).timeIntervalSince(start) - pausedTotal)
    }

    /// What a finished session showed, kept until the next one starts so the watch can show it.
    struct Ended: Equatable {
        let id = UUID()
        let duration: TimeInterval
        let swings: Int
        let topBallSpeed: Double?
        let sweetRate: Double?
    }
    private(set) var lastEnded: Ended?
    /// The finished session's recap card data (DR-5), kept until dismissed or the next session starts.
    private(set) var lastRecap: SessionRecap?
    func dismissRecap() { lastRecap = nil }

    func stop() {
        guard let id = activeId, let s = persistence.session(id) else { activeId = nil; return }
        lastEnded = Ended(duration: elapsed(), swings: liveShots.count,
                          topBallSpeed: liveShots.filter(\.analysed).map(\.ballSpeed).max(), sweetRate: sweetSpotRate)
        lastRecap = liveShots.isEmpty ? nil
            : SessionRecap.make(sessionId: id, title: s.title, date: s.startedAt, durationSeconds: elapsed(), shots: liveShots)
        pausedAt = nil
        pausedTotal = 0
        s.endedAt = Date()
        try? persistence.save()
        if (s.shots ?? []).isEmpty { try? persistence.delete(s) }
        activeId = nil
        activeStartedAt = nil
        endDrill()
        revision += 1
    }

    /// ShotDelivery's save step. Throwing means the racket keeps the shot and resends it.
    func save(_ shot: Shot, simulated: Bool) throws {
        if activeId == nil { start(simulated: simulated) }
        guard let id = activeId, let s = persistence.session(id) else { throw CocoaError(.fileWriteUnknown) }
        try persistence.add(shot, simulated: simulated, to: s)
        let records = (s.shots ?? []).sorted { $0.receivedAt < $1.receivedAt }
        if let r = records.last {
            let item = ShotItem(r, index: records.count)
            liveShots.append(item)
            drillRun?.record(item, at: Date())
        }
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
