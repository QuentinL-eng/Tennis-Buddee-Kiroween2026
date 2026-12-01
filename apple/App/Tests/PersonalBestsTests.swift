import Foundation
import Testing
@testable import TennisBuddee

/// DR-6: longest session, best sweet-spot rate and streaks, from stored sessions only.
@Suite struct PersonalBestsTests {
    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    func at(_ day: Int, hour: Int = 12, minute: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    func fact(_ day: Int, hour: Int = 12, minute: Int = 0, seconds: Double = 600, shots: Int = 20, judged: Int = 0,
              hits: Int = 0) -> SessionFact {
        SessionFact(date: at(day, hour: hour, minute: minute), durationSeconds: seconds, shots: shots, sweetJudged: judged,
                    sweetHits: hits)
    }

    @Test func noSessionsShowNothing() {
        let b = PersonalBests.compute([], now: at(20), calendar: cal)
        #expect(b.isEmpty && b.currentStreak == 0 && b.longestStreak == 0)
        #expect(b.longestSession == nil && b.bestSweetRate == nil)
    }

    @Test func sessionsWithNoShotsAreIgnored() {
        let b = PersonalBests.compute([fact(20, shots: 0)], now: at(20), calendar: cal)
        #expect(b.isEmpty)
    }

    @Test func longestSessionIsTheLongestOne() {
        let b = PersonalBests.compute([fact(10, seconds: 600), fact(11, seconds: 4320), fact(12, seconds: 900)],
                                      now: at(20), calendar: cal)
        #expect(b.longestSession == PersonalBests.Longest(seconds: 4320, date: at(11)))
    }

    @Test func bestRateIgnoresSessionsWithoutEnoughSweetSpotData() {
        let few = fact(10, judged: PersonalBests.minJudgedShots - 1, hits: PersonalBests.minJudgedShots - 1)  // 100%, too few
        let none = fact(11, judged: 0)
        let ok = fact(12, judged: 20, hits: 15)
        let better = fact(13, judged: 10, hits: 9)
        let b = PersonalBests.compute([few, none, ok, better], now: at(20), calendar: cal)
        #expect(b.bestSweetRate == PersonalBests.BestSweet(rate: 0.9, judged: 10, date: at(13)))
    }

    @Test func noQualifyingSweetDataGivesNoBestRate() {
        let b = PersonalBests.compute([fact(10, judged: 3, hits: 3), fact(11)], now: at(20), calendar: cal)
        #expect(b.bestSweetRate == nil)
    }

    @Test func streaksAcrossAGapDay() {
        let facts = [fact(10), fact(11), fact(12), fact(14), fact(15)]
        let b = PersonalBests.compute(facts, now: at(15, hour: 20), calendar: cal)
        #expect(b.longestStreak == 3)
        #expect(b.currentStreak == 2)
    }

    @Test func streakStaysAliveUntilTheEndOfTheNextDay() {
        let facts = [fact(10), fact(11)]
        #expect(PersonalBests.compute(facts, now: at(11, hour: 23), calendar: cal).currentStreak == 2)
        #expect(PersonalBests.compute(facts, now: at(12, hour: 9), calendar: cal).currentStreak == 2)  // no session yet today
        #expect(PersonalBests.compute(facts, now: at(13, hour: 0, minute: 1), calendar: cal).currentStreak == 0)
    }

    @Test func midnightBoundaryAndTwoSessionsInADay() {
        let facts = [fact(10, hour: 23, minute: 59), fact(11, hour: 0, minute: 1), fact(11, hour: 18)]
        let b = PersonalBests.compute(facts, now: at(11, hour: 20), calendar: cal)
        #expect(b.longestStreak == 2 && b.currentStreak == 2)
    }
}
