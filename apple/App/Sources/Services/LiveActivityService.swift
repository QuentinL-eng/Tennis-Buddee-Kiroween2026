#if os(iOS)
import ActivityKit
import Foundation
import Observation

/// Shows the running session on the Lock Screen and in the Dynamic Island. Starts with the session, updates on
/// every hit and pause, ends with the session. Pure follower: it never changes a store.
@MainActor
final class LiveActivityService {
    private let session: SessionStore
    private let settings: SettingsStore
    private var activity: Activity<SessionActivityAttributes>?
    private var lastState: SessionActivityAttributes.ContentState?

    init(session: SessionStore, settings: SettingsStore) {
        self.session = session
        self.settings = settings
    }

    func start() {
        // An activity left over from a run the app did not end (it was killed) is ended at launch.
        for old in Activity<SessionActivityAttributes>.activities {
            let id = old.id
            Task { await Self.end(id: id) }
        }
        observe()
    }

    // Activity is not Sendable, so async calls look it up by id off the main actor.
    nonisolated private static func end(id: String) async {
        for a in Activity<SessionActivityAttributes>.activities where a.id == id {
            await a.end(nil, dismissalPolicy: .immediate)
        }
    }

    nonisolated private static func update(id: String,
                                           content: ActivityContent<SessionActivityAttributes.ContentState>) async {
        for a in Activity<SessionActivityAttributes>.activities where a.id == id { await a.update(content) }
    }

    private func observe() {
        withObservationTracking {
            sync()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    static func state(_ session: SessionStore, unit: SpeedUnit, now: Date = Date())
        -> SessionActivityAttributes.ContentState {
        let last = session.liveShots.last { $0.analysed && $0.ballSpeed > 0 }
        return .init(swings: session.liveShots.count,
                     sweetPercent: session.sweetSpotRate.map { Int(($0 * 100).rounded()) },
                     lastSpeed: last.map { "\(unit.format($0.ballSpeed)) \(unit.label)" },
                     clockStart: now.addingTimeInterval(-session.elapsed(at: now)),
                     pausedAt: session.isPaused ? now : nil)
    }

    /// Reads every field the activity shows (so observation tracks them) and brings the activity in line.
    private func sync() {
        guard session.isRecording else {
            _ = session.liveShots.count
            if let a = activity {
                let id = a.id
                activity = nil
                lastState = nil
                Task { await Self.end(id: id) }
            }
            return
        }
        var s = Self.state(session, unit: settings.speedUnit)
        // Keep the clock start steady while running, so tiny re-computations do not push an update.
        if let prev = lastState, prev.pausedAt == nil, s.pausedAt == nil,
           abs(prev.clockStart.timeIntervalSince(s.clockStart)) < 2 {
            s.clockStart = prev.clockStart
        }
        guard s != lastState else { return }
        lastState = s
        let content = ActivityContent(state: s, staleDate: nil)
        if let a = activity {
            let id = a.id
            Task { await Self.update(id: id, content: content) }
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            activity = try? Activity.request(attributes: .init(title: "Session"), content: content)
        }
    }
}
#endif
