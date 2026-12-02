import AgentKit
import Foundation
import Testing
@testable import TennisBuddee

/// Task 2: `DrillRun.challengeDate` and `SessionStore.startDailyChallenge` (DC-1, DC-3a, the -uitest-daily
/// short target).
@MainActor @Suite struct DailyChallengeRunTests {
    func makeStores() throws -> AppStores {
        try AppStores(inMemory: true, defaults: UserDefaults(suiteName: "test-\(UUID())")!)
    }

    /// The store picks with the player's current calendar; this runs wherever the suite runs.
    private var cal: Calendar { .current }

    @Test func startDailyChallengePicksTheDaysDrillAndStampsTheStart() throws {
        let s = try makeStores()
        let now = DailyChallenge.referenceDay(in: cal).addingTimeInterval(14 * 86400 + 3600)
        s.session.startDailyChallenge(simulated: true, countdown: 0, now: now)
        let run = try #require(s.session.drillRun)
        #expect(run.drill == DailyChallenge.drill(for: now, simulated: true, calendar: cal))
        #expect(run.challengeDate == now)
        // The countdown counts from `now`.
        #expect(run.startsAt == now)
    }

    @Test func aPlainDrillLeavesChallengeDateNil() throws {
        let s = try makeStores()
        s.session.startDrill(DrillLibrary.drill(focus: .consistency, stroke: .forehand), simulated: true, countdown: 0)
        #expect(s.session.drillRun?.challengeDate == nil)
        s.session.endDrill()
        #expect(s.session.finishedDrill?.challengeDate == nil)
        #expect(s.session.finishedDrill?.isChallenge == false)
    }

    @Test func theChallengeUsesTheLibraryTargetNotThePlayerSetting() throws {
        // DR-2 does not apply to the challenge: the player's drill target is ignored, the library's
        // `reps × sets` is the goal (DC-1). The player setting still reaches ordinary drills.
        let s = try makeStores()
        s.settings.setDrillTarget(3)
        let now = Date()
        s.session.startDailyChallenge(simulated: true, countdown: 0, now: now)
        let drill = try #require(s.session.drillRun).drill
        #expect(s.session.drillRun?.target == drill.defaultTarget)
        #expect(s.session.drillRun?.customTarget == nil)
        s.session.endDrill()
        #expect(s.session.finishedDrill?.result.target == drill.defaultTarget)
        #expect(s.session.finishedDrill?.result.targetIsCustom == false)
    }

    @Test func shortTargetOnlyUnderTheUitestDailyFlag() {
        #expect(SessionStore.challengeTarget(arguments: []) == nil)
        #expect(SessionStore.challengeTarget(arguments: ["-uitest"]) == nil)
        #expect(SessionStore.challengeTarget(arguments: ["-uitest-drill"]) == nil)
        #expect(SessionStore.challengeTarget(arguments: ["-uitest", "-uitest-daily"]) == SessionStore.uitestDailyTarget)
        #expect(SessionStore.uitestDailyTarget >= 1)
    }
}
