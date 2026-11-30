#if os(iOS)
import Foundation
import Observation
import WatchConnectivity

/// The phone's side of the watch link. It pushes a snapshot whenever the stores change and runs the commands
/// the watch sends (start, pause, score a point). The racket stays connected to the phone; the watch only
/// shows and steers.
@MainActor
final class WatchBridge: NSObject, WCSessionDelegate {
    private let stores: AppStores
    private var lastEndedId: UUID?

    init(stores: AppStores) {
        self.stores = stores
        super.init()
    }

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
        observe()
    }

    // MARK: Pushing state

    /// Reads every field the snapshot uses inside a tracking block, so any change to one of them calls back here.
    private func observe() {
        withObservationTracking {
            _ = snapshot()
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.push()
                self?.observe()
            }
        }
    }

    private func snapshot() -> WatchSnapshot {
        WatchSnapshotBuilder.make(racket: stores.racket, session: stores.session, match: stores.match,
                                  settings: stores.settings,
                                  coachTip: stores.coach.advice(for: .all)?.issue)
    }

    func push() {
        // The session's tip comes from Insights, which must have counted the session that just ended.
        if let id = stores.session.lastEnded?.id, id != lastEndedId {
            lastEndedId = id
            stores.refreshDerived()
        }
        let s = WCSession.default
        guard s.activationState == .activated, s.isPaired, s.isWatchAppInstalled,
              let payload = WatchWire.encode(snapshot()) else { return }
        try? s.updateApplicationContext(payload)
        if s.isReachable { s.sendMessage(payload, replyHandler: nil, errorHandler: nil) }
    }

    // MARK: Commands

    func run(_ c: WatchCommand) {
        let s = stores
        switch c {
        case .start:
            s.session.start(simulated: s.racket.isSimulated)
            if !s.racket.isConnected { s.racket.connect() }
        case .pause: s.session.pause()
        case .resume: s.session.resume()
        case .end: s.session.stop()
        case .startMatch: if !s.match.isPlaying { s.match.start(opponent: "", bestOf: 3) }
        case .startCount: if !s.match.isPlaying { s.match.start(opponent: "", bestOf: 3, mode: .count) }
        case .endMatch: s.match.end()
        case .pointMe: s.match.point(.me)
        case .pointThem: s.match.point(.them)
        case .undo: s.match.undo()
        }
        push()
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let c = WatchWire.command(from: message) else { return }
        Task { @MainActor in self.run(c) }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                             replyHandler: @escaping ([String: Any]) -> Void) {
        replyHandler([:])
        guard let c = WatchWire.command(from: message) else { return }
        Task { @MainActor in self.run(c) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let c = WatchWire.command(from: userInfo) else { return }
        Task { @MainActor in self.run(c) }
    }

    // MARK: Link state

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState,
                             error: Error?) {
        Task { @MainActor in self.push() }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in self.push() }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.push() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }
}
#endif
