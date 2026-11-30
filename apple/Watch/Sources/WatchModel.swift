import Foundation
import Observation
import WatchConnectivity
import WatchKit

/// The watch's state: the last snapshot from the phone, the shot flash, and the commands it sends back.
@MainActor @Observable
final class WatchModel: NSObject, WCSessionDelegate {
    private(set) var snapshot = WatchSnapshot()
    private(set) var receivedAt = Date()
    private(set) var flash: WatchShot?
    /// Why the last command could not go through, shown on Home.
    private(set) var note: String?
    private(set) var phoneReachable = false
    private(set) var dismissedSummary: UUID?
    var showTip = false

    @ObservationIgnored private let workout = WorkoutController()
    @ObservationIgnored private var lastShotId: String?
    @ObservationIgnored private var flashTask: Task<Void, Never>?
    @ObservationIgnored private var seenFirstSnapshot = false

    /// The summary to show, until the player taps Done.
    var summary: WatchSummary? {
        guard let s = snapshot.summary, !snapshot.recording, snapshot.summaryId != dismissedSummary else { return nil }
        return s
    }

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func dismissSummary() { dismissedSummary = snapshot.summaryId }

    // MARK: Commands to the phone

    func send(_ c: WatchCommand) {
        let s = WCSession.default
        guard s.activationState == .activated, s.isReachable else {
            note = "Open Tennis Buddee on your iPhone"
            return
        }
        note = nil
        s.sendMessage([WatchWire.commandKey: c.rawValue], replyHandler: nil) { [weak self] _ in
            Task { @MainActor in self?.note = "Open Tennis Buddee on your iPhone" }
        }
    }

    // MARK: State from the phone

    private func apply(_ s: WatchSnapshot) {
        guard s.sentAt >= snapshot.sentAt else { return }
        let previous = snapshot
        snapshot = s
        receivedAt = Date()
        note = nil
        workout.follow(recording: s.recording, paused: s.paused)
        if s.recording, !previous.recording { lastShotId = s.lastShot?.id }
        if s.recording, let shot = s.lastShot, shot.id != lastShotId {
            lastShotId = shot.id
            if seenFirstSnapshot { show(shot) }
        }
        seenFirstSnapshot = true
    }

    /// Shows the flash for 2 s with a crisp tap for a sweet-spot hit and a double buzz for a miss.
    private func show(_ shot: WatchShot) {
        flash = shot
        WKInterfaceDevice.current().play(shot.isSweet == false ? .failure : .success)
        flashTask?.cancel()
        flashTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { self?.flash = nil }
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState,
                             error: Error?) {
        let snap = WatchWire.snapshot(from: session.receivedApplicationContext)
        let reachable = session.isReachable
        Task { @MainActor in
            self.phoneReachable = reachable
            if let snap { self.apply(snap) }
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor in self.phoneReachable = reachable }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let s = WatchWire.snapshot(from: message) else { return }
        Task { @MainActor in self.apply(s) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        guard let s = WatchWire.snapshot(from: context) else { return }
        Task { @MainActor in self.apply(s) }
    }
}
