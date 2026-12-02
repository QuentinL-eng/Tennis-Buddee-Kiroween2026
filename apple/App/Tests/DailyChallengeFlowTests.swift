import AgentKit
import Foundation
import Testing
@testable import TennisBuddee

/// Task 5: the whole challenge flow through the stores — start, swings, end, one record per day keyed on
/// the start day, the same-day upgrade, and "no data" never recording (DC-3a, DC-3b, DC-3e). The pass
/// attempts use a PAST day whose pick is the all-stroke consistency drill (every shot counts, target 30),
/// so the run is active and the simulated racket can complete it; the record lands on that start day.
@MainActor @Suite struct DailyChallengeFlowTests {
    func makeStores() throws -> AppStores {
        try AppStores(inMemory: true, defaults: UserDefaults(suiteName: "test-\(UUID())")!)
    }

    func swing(_ s: AppStores, times: Int) async throws {
        s.racket.connect()
        for _ in 0..<300 where !s.racket.isConnected { try await Task.sleep(for: .milliseconds(10)) }
        let want = s.session.liveShots.count + times
        for _ in 0..<times { s.racket.simulateSwing() }
        for _ in 0..<2500 where s.session.liveShots.count < want { try await Task.sleep(for: .milliseconds(10)) }
        #expect(s.session.liveShots.count == want)
    }

    private var cal: Calendar { .current }

    /// A past day `offset` days after the reference day.
    private func pastDay(_ offset: Int) -> Date {
        DailyChallenge.referenceDay(in: cal).addingTimeInterval(Double(offset) * 86400 + 3600)
    }

    @Test func todaysChallengeRunRecordsAgainstTheStartDay() async throws {
        let s = try makeStores()
        let now = Date()
        s.session.startDailyChallenge(simulated: true, countdown: 0, now: now)
        try await swing(s, times: 3)
        s.session.endDrill()
        #expect(s.session.finishedDrill?.isChallenge == true)
        // However today's drill counts, three swings are a real attempt: recorded, never "no data" (DC-6).
        #expect(s.session.finishedDrill?.result.outcome != .noData)
        #expect(s.session.finishedDrill?.result.outcome == .notPassed)
        let records = s.persistence.challengeRecords(simulated: true)
        #expect(records.count == 1)
        #expect(records.first?.day == ChallengeStore.dayKey(now, calendar: cal))
        #expect(s.challenge.todayRecord?.passed == false)
        #expect(s.challenge.streak == 1)
        #expect(s.challenge.totalPassed == 0)
        #expect(s.challenge.recentWeek.last?.1 == "✓")

        // A second attempt the same day: still exactly one record for the day (DC-3a).
        s.session.startDailyChallenge(simulated: true, countdown: 0, now: Date())
        try await swing(s, times: 2)
        s.session.endDrill()
        #expect(s.persistence.challengeRecords(simulated: true).count == 1)
        #expect(s.challenge.streak == 1)
    }

    @Test func aFailedDayUpgradesToAPassedDayOnRetry() async throws {
        let s = try makeStores()
        // 10 days after the reference the simulated pick is the all-stroke consistency drill (anyHit,
        // target 30): every swing counts.
        let day = pastDay(10)
        let drill = DailyChallenge.drill(for: day, simulated: true, calendar: cal)
        #expect(drill.strokeRaw == nil && drill.counts == .anyHit)

        // First attempt: two hits, not passed.
        s.session.startDailyChallenge(simulated: true, countdown: 0, now: day)
        try await swing(s, times: 2)
        s.session.endDrill()
        var records = s.persistence.challengeRecords(simulated: true)
        #expect(records.count == 1)
        #expect(records.first?.day == ChallengeStore.dayKey(day, calendar: cal))
        #expect(records.first?.passed == false)

        // Retry the same day under the flagged short target: passing upgrades the day to a ⭐ (DC-3a).
        s.session.startDailyChallenge(simulated: true, countdown: 0, now: day, arguments: ["-uitest-daily"])
        try await swing(s, times: SessionStore.uitestDailyTarget)
        s.session.endDrill()
        #expect(s.session.finishedDrill?.result.outcome == .passed)
        records = s.persistence.challengeRecords(simulated: true)
        #expect(records.count == 1)
        #expect(records.first?.passed == true)
        #expect(records.first?.counted == SessionStore.uitestDailyTarget)
        #expect(s.challenge.totalPassed == 1)
        #expect(s.challenge.longestChallengeStreak == 1)
    }

    @Test func aNoDataChallengeRecordsNothingAndALaterDayStillRecords() async throws {
        let s = try makeStores()
        // The reference day itself: the real-mode pick is the sweet-spot drill, and the simulated racket
        // gives it no verdicts, so the run ends "no data" and nothing may be written (DC-3b).
        let sweetDay = pastDay(0)
        let sweet = DailyChallenge.drill(for: sweetDay, simulated: false, calendar: cal)
        #expect(sweet.counts == .sweetSpot)

        s.session.startDailyChallenge(simulated: false, countdown: 0, now: sweetDay)
        try await swing(s, times: 2)
        s.session.endDrill()
        #expect(s.session.finishedDrill?.result.outcome == .noData)
        #expect(s.persistence.challengeRecords(simulated: false).isEmpty)

        // A different day's real-mode challenge (25 days in: all-stroke consistency) does record.
        s.session.stop()
        let goodDay = pastDay(25)
        let drill = DailyChallenge.drill(for: goodDay, simulated: false, calendar: cal)
        #expect(drill.strokeRaw == nil && drill.counts == .anyHit)
        s.session.startDailyChallenge(simulated: false, countdown: 0, now: goodDay, arguments: ["-uitest-daily"])
        try await swing(s, times: SessionStore.uitestDailyTarget)
        s.session.endDrill()
        #expect(s.session.finishedDrill?.result.outcome == .passed)
        let records = s.persistence.challengeRecords(simulated: false)
        #expect(records.count == 1)
        #expect(records.first?.day == ChallengeStore.dayKey(goodDay, calendar: cal))
        #expect(records.first?.passed == true)
        #expect(records.first?.counted == SessionStore.uitestDailyTarget)
        // The real-mode challenge stays out of the simulated bucket (DC-3e).
        #expect(s.persistence.challengeRecords(simulated: true).isEmpty)
    }
}
