import Foundation
import Testing
@testable import TennisBuddee

/// Task 4: `ChallengeStore` — reload, recordAttempt (merge, day-0 exception), streak / longest / total
/// (DC-3b to DC-3e), the midnight boundary and the week row.
@MainActor @Suite struct ChallengeStoreFlowTests {
    private func makeStore() throws -> (ChallengeStore, Persistence) {
        let p = try Persistence(inMemory: true)
        return (ChallengeStore(persistence: p), p)
    }

    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris")!
        return c
    }

    private func attemptDay(_ offset: Int, from today: Date) -> Date {
        cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: today))!
    }

    @Test func emptyHistoryIsZeroEverywhereAndNeverNegative() throws {
        let (store, _) = try makeStore()
        store.reload(simulated: true, today: Date(timeIntervalSince1970: 1_800_000_000), calendar: cal)
        #expect(store.streak == 0 && store.longestStreak == 0 && store.totalPassed == 0)
        #expect(store.todayRecord == nil)
        #expect(store.streak >= 0)
        #expect(store.recentWeek.count == 7)
        #expect(store.recentWeek.allSatisfy { $0.1 == "·" })
    }

    @Test func nConsecutiveAttemptDaysGiveStreakN() throws {
        let (store, _) = try makeStore()
        let today = Date(timeIntervalSince1970: 1_800_000_000)
        for offset in stride(from: -4, through: 0, by: 1) {
            store.recordAttempt(passed: false, counted: 1, target: 30, startedAt: attemptDay(offset, from: today),
                                 simulated: true, now: today, calendar: cal)
        }
        #expect(store.streak == 5)
        #expect(store.longestStreak == 5)
        #expect(store.totalPassed == 0)
        #expect(store.recentWeek.last?.1 == "✓")
    }

    @Test func fiveDayStreakEndingYesterdayTodayNotYetAttempted() throws {
        // The day-0 exception (DC-3c): no attempt yet today does NOT reset the streak.
        let (store, _) = try makeStore()
        let today = Date(timeIntervalSince1970: 1_800_000_000)
        for offset in -5...(-1) {
            store.recordAttempt(passed: false, counted: 1, target: 30, startedAt: attemptDay(offset, from: today),
                                 simulated: true, now: today, calendar: cal)
        }
        store.reload(simulated: true, today: today, calendar: cal)
        #expect(store.streak == 5)
        #expect(store.todayRecord == nil)
        // The Home card shows "Streak at risk — play today" off exactly this state (streak > 0, no record today).
        #expect(store.streak > 0 && store.todayRecord == nil)
    }

    @Test func aGapBeforeYesterdayResetsTheStreakToZero() throws {
        let (store, _) = try makeStore()
        let today = Date(timeIntervalSince1970: 1_800_000_000)
        for offset in [-3, -2, -1] {  // a 4-day-old run, then nothing until yesterday
            store.recordAttempt(passed: false, counted: 1, target: 30, startedAt: attemptDay(offset, from: today),
                                simulated: true, now: today, calendar: cal)
        }
        store.reload(simulated: true, today: today, calendar: cal)
        #expect(store.streak == 3)
        // A gap at day 1 (yesterday missing) kills the run completely.
        let (fresh, _) = try makeStore()
        for offset in [-4, -3] {
            fresh.recordAttempt(passed: true, counted: 30, target: 30, startedAt: attemptDay(offset, from: today),
                                simulated: true, now: today, calendar: cal)
        }
        fresh.reload(simulated: true, today: today, calendar: cal)
        #expect(fresh.streak == 0)
        #expect(fresh.longestStreak == 2)
        #expect(fresh.totalPassed == 2)
    }

    @Test func midnightBoundaryCountsTheStartDay() throws {
        // Started 23:58, finished 00:02: the attempt belongs to the start day (DC-3a).
        let (store, p) = try makeStore()
        let day = cal.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        let startedAt = day.addingTimeInterval(23 * 3600 + 58 * 60)
        let finishedNextDay = day.addingTimeInterval(24 * 3600 + 2 * 60)
        store.recordAttempt(passed: false, counted: 3, target: 30, startedAt: startedAt,
                            simulated: true, now: finishedNextDay, calendar: cal)
        let key = ChallengeStore.dayKey(startedAt, calendar: cal)
        let nextKey = ChallengeStore.dayKey(finishedNextDay, calendar: cal)
        #expect(key != nextKey)
        // The store reloads at the finish moment; the record must be keyed on the START day.
        #expect(p.challengeRecords(simulated: true).map(\.day) == [key])
        // And the streak counts that start day from "now" = the next day: the run ends yesterday.
        #expect(store.streak == 1)
    }

    @Test func retryAfterAFailCanTurnTheDayIntoAStar() throws {
        let (store, p) = try makeStore()
        let today = Date(timeIntervalSince1970: 1_800_000_000)
        let day = cal.startOfDay(for: today)
        store.recordAttempt(passed: false, counted: 5, target: 30, startedAt: day,
                            simulated: true, now: today, calendar: cal)
        #expect(store.todayRecord?.passed == false)
        #expect(store.totalPassed == 0)
        store.recordAttempt(passed: true, counted: 30, target: 30, startedAt: day,
                            simulated: true, now: today, calendar: cal)
        #expect(store.todayRecord?.passed == true)
        #expect(store.totalPassed == 1)
        #expect(store.recentWeek.last?.1 == "⭐")
        // One day, one record.
        #expect(p.challengeRecords(simulated: true).count == 1)
    }

    @Test func modesNeverMix() throws {
        let (store, _) = try makeStore()
        let today = Date(timeIntervalSince1970: 1_800_000_000)
        let day = cal.startOfDay(for: today)
        store.recordAttempt(passed: true, counted: 30, target: 30, startedAt: day,
                            simulated: true, now: today, calendar: cal)
        store.reload(simulated: false, today: today, calendar: cal)
        #expect(!store.simulated)
        #expect(store.streak == 0 && store.totalPassed == 0)
        store.reload(simulated: true, today: today, calendar: cal)
        #expect(store.totalPassed == 1)
    }
}