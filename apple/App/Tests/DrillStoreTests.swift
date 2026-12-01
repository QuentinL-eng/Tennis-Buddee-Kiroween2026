import AgentKit
import Foundation
import Testing
@testable import TennisBuddee

/// DR-1 to DR-4 through the session store, with the simulated racket (it plays forehands without sweet-spot audio).
@MainActor @Suite struct DrillStoreTests {
    func makeStores() throws -> AppStores {
        try AppStores(inMemory: true, defaults: UserDefaults(suiteName: "test-\(UUID())")!)
    }

    func swing(_ s: AppStores, times: Int) async throws {
        s.racket.connect()
        for _ in 0..<300 where !s.racket.isConnected { try await Task.sleep(for: .milliseconds(10)) }
        let want = s.session.liveShots.count + times
        for _ in 0..<times { s.racket.simulateSwing() }
        for _ in 0..<1500 where s.session.liveShots.count < want { try await Task.sleep(for: .milliseconds(10)) }
        #expect(s.session.liveShots.count == want)
    }

    @Test func hitsDuringTheCountdownAreSavedButNotCounted() async throws {
        let s = try makeStores()
        let d = DrillLibrary.drill(focus: .consistency, stroke: .forehand)
        s.session.startDrill(d, simulated: true, countdown: 60)
        try await swing(s, times: 2)
        #expect(s.session.liveShots.count == 2)
        #expect(s.session.drillCount == 0)
    }

    @Test func playerTargetFromSettingsReachesTheDrillAndTheResult() async throws {
        let s = try makeStores()
        s.settings.setDrillTarget(2)
        let d = DrillLibrary.drill(focus: .consistency, stroke: .forehand)
        s.session.startDrill(d, simulated: true, countdown: 0)
        try await swing(s, times: 2)
        #expect(s.session.drillDone)
        s.session.endDrill()
        let r = try #require(s.session.finishedDrill?.result)
        #expect(r.outcome == .passed && r.target == 2 && r.targetIsCustom)
        s.session.dismissDrillResult()
        #expect(s.session.finishedDrill == nil)
    }

    @Test func sweetSpotDrillOnShotsWithNoAudioIsNoDataNotAFail() async throws {
        let s = try makeStores()
        let d = DrillLibrary.drill(focus: .sweetSpot, stroke: .forehand)
        s.session.startDrill(d, simulated: true, countdown: 0)
        try await swing(s, times: 2)
        s.session.endDrill()
        #expect(s.session.finishedDrill?.result.outcome == .noData)
    }

    @Test func endingTheSessionKeepsTheResultOfARunningDrill() async throws {
        let s = try makeStores()
        let d = DrillLibrary.drill(focus: .consistency, stroke: .forehand)
        s.session.startDrill(d, simulated: true, countdown: 0)
        try await swing(s, times: 1)
        s.session.stop()
        #expect(s.session.drill == nil)
        #expect(s.session.finishedDrill?.result.outcome == .notPassed)
    }

    @Test func targetSettingIsKeptAndClearedAndBadValuesIgnored() throws {
        let defaults = UserDefaults(suiteName: "test-\(UUID())")!
        let a = SettingsStore(defaults: defaults)
        #expect(a.drillTarget == nil)
        a.setDrillTarget(12)
        #expect(SettingsStore(defaults: defaults).drillTarget == 12)
        a.setDrillTarget(0)
        #expect(a.drillTarget == nil && SettingsStore(defaults: defaults).drillTarget == nil)
    }
}

/// DR-6 through the store: simulated and real sessions are kept apart.
@MainActor @Suite struct BestsStoreTests {
    @Test func simulatedSessionsOnlyCountInSimulatedMode() async throws {
        let s = try AppStores(inMemory: true, defaults: UserDefaults(suiteName: "test-\(UUID())")!)
        s.bests.reload(simulated: true)
        #expect(s.bests.bests.isEmpty)
        s.racket.connect()
        for _ in 0..<300 where !s.racket.isConnected { try await Task.sleep(for: .milliseconds(10)) }
        s.session.start(simulated: true)
        s.racket.simulateSwing()
        for _ in 0..<1500 where s.session.liveShots.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        s.session.stop()
        s.bests.reload(simulated: true)
        #expect(s.bests.simulated && s.bests.bests.longestStreak == 1 && s.bests.bests.currentStreak == 1)
        s.bests.reload(simulated: false)
        #expect(!s.bests.simulated && s.bests.bests.isEmpty)
    }
}
