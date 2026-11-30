import Foundation
import Testing
@testable import TennisBuddee

/// The phone-to-watch snapshot: what the stores say is what the watch is told.
@MainActor @Suite struct WatchLinkTests {
    func makeStores() throws -> AppStores {
        try AppStores(inMemory: true, defaults: UserDefaults(suiteName: "test-\(UUID())")!)
    }

    func snapshot(_ s: AppStores) -> WatchSnapshot {
        WatchSnapshotBuilder.make(racket: s.racket, session: s.session, match: s.match, settings: s.settings)
    }

    @Test func snapshotSurvivesTheWire() throws {
        var s = WatchSnapshot()
        s.recording = true
        s.swings = 142
        s.sweetRate = 0.68
        s.lastShot = WatchShot(id: "s1", stroke: "Forehand", ballSpeed: 24, isSweet: true, shareOfBest: 0.88)
        let wire = try #require(WatchWire.encode(s))
        #expect(WatchWire.snapshot(from: wire) == s)
        #expect(WatchWire.command(from: [WatchWire.commandKey: "pause"]) == .pause)
        #expect(WatchWire.command(from: [WatchWire.commandKey: "nonsense"]) == nil)
    }

    @Test func displayMath() {
        #expect(WatchMath.speedText(24.0, mph: true) == "54")
        #expect(WatchMath.speedText(24.0, mph: false) == "86")
        #expect(WatchMath.clock(1458) == "24:18")
        #expect(WatchMath.clock(3725) == "1:02:05")
        #expect(WatchMath.percent(0.684) == "68%")
        #expect(WatchMath.percent(nil) == "--")
        #expect(WatchMath.fraction(300, of: 200) == 1)
        #expect(WatchMath.fraction(nil, of: 200) == 0)
    }

    @Test func clockRunsOnlyWhileNotPaused() {
        var s = WatchSnapshot()
        s.elapsedBase = 100
        s.clockRunning = true
        let t = Date()
        #expect(s.elapsed(at: t.addingTimeInterval(5), receivedAt: t) == 105)
        s.clockRunning = false
        #expect(s.elapsed(at: t.addingTimeInterval(5), receivedAt: t) == 100)
    }

    @Test func commandsDriveTheSession() async throws {
        let s = try makeStores()
        let bridge = WatchBridge(stores: s)
        #expect(!snapshot(s).recording)
        bridge.run(.start)
        #expect(snapshot(s).recording)
        bridge.run(.pause)
        #expect(snapshot(s).paused)
        #expect(!snapshot(s).clockRunning)
        bridge.run(.resume)
        #expect(snapshot(s).clockRunning)
        bridge.run(.end)
        let after = snapshot(s)
        #expect(!after.recording)
        #expect(after.summary?.swings == 0)
        #expect(after.summaryId != nil)
    }

    @Test func shotFlashDataComesFromTheRacketShot() async throws {
        let s = try makeStores()
        s.racket.connect()
        for _ in 0..<500 where !s.racket.isConnected { try await Task.sleep(for: .milliseconds(10)) }
        s.session.start(simulated: true)
        s.racket.simulateSwing()
        for _ in 0..<500 where s.session.liveShots.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        let snap = snapshot(s)
        #expect(snap.racketReady)
        #expect(snap.swings == 1)
        let shot = try #require(snap.lastShot)
        #expect(shot.shareOfBest == 1)
        #expect(shot.ballSpeed == s.session.lastShot?.ballSpeed)
    }

    @Test func matchScoreReachesTheWatch() throws {
        let s = try makeStores()
        let bridge = WatchBridge(stores: s)
        #expect(snapshot(s).match == nil)
        bridge.run(.startMatch)
        bridge.run(.pointMe)
        bridge.run(.pointMe)
        bridge.run(.pointThem)
        let m = try #require(snapshot(s).match)
        #expect(m.pointsMe == "30")
        #expect(m.pointsThem == "15")
        #expect(m.iServe)
        bridge.run(.undo)
        #expect(try #require(snapshot(s).match).pointsThem == "0")
        bridge.run(.endMatch)
        #expect(snapshot(s).match == nil)
    }

    @Test func pointCountingFromWatchAndRacket() throws {
        let s = try makeStores()
        let bridge = WatchBridge(stores: s)
        bridge.run(.startCount)
        #expect(s.match.mode == .count)
        bridge.run(.pointMe)
        let t = Date()
        s.match.tap(RacketTap(count: 2, side: .face, uptimeMs: nil), at: t)
        s.match.tap(RacketTap(count: 2, side: .edge, uptimeMs: nil), at: t + TapScoring.holdAfterScore + 1)
        let m = try #require(snapshot(s).match)
        #expect(m.counting)
        #expect(m.pointsMe == "2")
        #expect(m.pointsThem == "1")
        bridge.run(.undo)
        #expect(s.match.count?.them == 0)
        for _ in 0..<40 { s.match.point(.me) }  // no end: keeps counting
        #expect(s.match.count?.me == 42)
        bridge.run(.endMatch)
        #expect(!s.match.isPlaying)
        #expect(s.match.history.first?.sets == "42-0")
        #expect(s.match.history.first?.won == true)
    }
}

#if os(iOS)
/// The Lock Screen session: what it shows comes from the session store.
@MainActor @Suite struct LiveActivityStateTests {
    @Test func stateFollowsTheSession() async throws {
        let s = try AppStores(inMemory: true, defaults: UserDefaults(suiteName: "test-\(UUID())")!)
        s.racket.connect()
        for _ in 0..<500 where !s.racket.isConnected { try await Task.sleep(for: .milliseconds(10)) }
        s.session.start(simulated: true)
        let now = Date()
        var st = LiveActivityService.state(s.session, unit: .mph, now: now)
        #expect(st.swings == 0)
        #expect(st.lastSpeed == nil)
        #expect(st.pausedAt == nil)
        s.racket.simulateSwing()
        for _ in 0..<500 where s.session.liveShots.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        st = LiveActivityService.state(s.session, unit: .mph)
        #expect(st.swings == 1)
        let shot = try #require(s.session.lastShot)
        #expect(st.lastSpeed == "\(SpeedUnit.mph.format(shot.ballSpeed)) mph")
        s.session.pause()
        st = LiveActivityService.state(s.session, unit: .mph)
        #expect(st.pausedAt != nil)
    }
}
#endif
