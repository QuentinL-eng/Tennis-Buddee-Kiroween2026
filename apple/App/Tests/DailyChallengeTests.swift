import AgentKit
import Foundation
import Testing
@testable import TennisBuddee

/// DC-1: the drill of the day — determinism, the filtered catalogue, the coprime strides and the
/// non-negative modulo, plus the DC-5 week row.
@Suite struct DailyChallengeTests {
    /// Fixed Gregorian calendar so the picks do not depend on the machine running the tests.
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Paris")!
        return c
    }

    private func day(_ offset: Int) -> Date {
        cal.date(byAdding: .day, value: offset, to: DailyChallenge.referenceDay(in: cal))!
    }

    @Test func sameDateSameModeSameCalendarAlwaysTheSameDrill() {
        let d = day(120)
        let a = DailyChallenge.drill(for: d, simulated: true, calendar: cal)
        let b = DailyChallenge.drill(for: d, simulated: true, calendar: cal)
        #expect(a == b)
        #expect(a == DailyChallenge.drill(for: d, simulated: true, calendar: cal))
    }

    @Test func dateBeforeTheReferenceDateStillYieldsACatalogueDrill() {
        // A device clock set before 2026-11-01 (negative days) must still pick a real drill (DC-1).
        for offset in [-1, -10, -400, -4000] {
            let d = day(offset)
            let pick = DailyChallenge.drill(for: d, simulated: true, calendar: cal)
            #expect(DailyChallenge.catalogue(simulated: true).contains(pick), "offset \(offset)")
            let real = DailyChallenge.drill(for: d, simulated: false, calendar: cal)
            #expect(DailyChallenge.catalogue(simulated: false).contains(real), "offset \(offset)")
        }
    }

    @Test func simulatedCatalogueExcludesAudioAndHitSpotDrills() {
        let sim = DailyChallenge.catalogue(simulated: true)
        #expect(!sim.isEmpty)
        #expect(sim.allSatisfy { $0.counts != .sweetSpot && $0.counts != .nearMiddle })
        let real = DailyChallenge.catalogue(simulated: false)
        #expect(real.contains { $0.counts == .sweetSpot })
        #expect(real.contains { $0.counts == .nearMiddle })
    }

    @Test func stridesAreCoprimeToEachModesCatalogueSize() {
        // The sizes are build-time constants; the strides were picked for them and must stay coprime
        // if the library ever changes.
        func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
        let realN = DailyChallenge.catalogue(simulated: false).count
        let simN = DailyChallenge.catalogue(simulated: true).count
        #expect(gcd(DailyChallenge.strideReal, realN) == 1)
        #expect(gcd(DailyChallenge.strideSimulated, simN) == 1)
        #expect(DailyChallenge.strideReal > 1 && DailyChallenge.strideSimulated > 1)
    }

    @Test func everyPickInTheFirstCycleIsInTheFilteredCatalogue() {
        for offset in 0..<365 {
            let d = day(offset)
            let sim = DailyChallenge.drill(for: d, simulated: true, calendar: cal)
            #expect(DailyChallenge.catalogue(simulated: true).contains(sim), "day \(offset)")
            let real = DailyChallenge.drill(for: d, simulated: false, calendar: cal)
            #expect(DailyChallenge.catalogue(simulated: false).contains(real), "day \(offset)")
        }
    }

    @Test func consecutiveDaysDoNotRepeatTheSameDrill() {
        // No two consecutive days in the first 365-day cycle collide (stride > 1 and coprime to n).
        for offset in 0..<364 {
            let a = DailyChallenge.drill(for: day(offset), simulated: true, calendar: cal)
            let b = DailyChallenge.drill(for: day(offset + 1), simulated: true, calendar: cal)
            #expect(a != b, "collision at day \(offset)")
            let ra = DailyChallenge.drill(for: day(offset), simulated: false, calendar: cal)
            let rb = DailyChallenge.drill(for: day(offset + 1), simulated: false, calendar: cal)
            #expect(ra != rb, "real collision at day \(offset)")
        }
    }

    @Test func simAndRealCanDifferOnTheSameDateAndBothAreValid() {
        // Intended (design): the catalogues differ in size, so the modes can pick different drills.
        var anyDifference = false
        for offset in 0..<50 {
            let d = day(offset)
            let sim = DailyChallenge.drill(for: d, simulated: true, calendar: cal)
            let real = DailyChallenge.drill(for: d, simulated: false, calendar: cal)
            anyDifference = anyDifference || sim != real
        }
        #expect(anyDifference)
    }

    // MARK: Week row (DC-5)

    private func attemptDay(_ offset: Int, passed: Bool) -> DailyChallenge.ChallengeDay {
        .init(day: day(offset), passed: passed)
    }

    @Test func weekRowShowsStarsChecksAndDotsOldestFirst() {
        let today = day(10)
        let history = [
            attemptDay(10, passed: true),   // today: ⭐
            attemptDay(9, passed: false),    // yesterday: ✓
            attemptDay(7, passed: true),     // day 7: ⭐ (day 8 missing)
        ]
        let row = DailyChallenge.weekRow(history, for: today, calendar: cal)
        #expect(row.count == 7)
        #expect(row.map(\.1) == ["·", "·", "·", "⭐", "·", "✓", "⭐"])
        #expect(row.last?.0 == cal.startOfDay(for: today))
        // Oldest first: the first entry is 6 days before today.
        #expect(row.first?.0 == cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: today)))
    }

    @Test func weekRowWithNoHistoryIsAllDots() {
        let row = DailyChallenge.weekRow([], for: day(3), calendar: cal)
        #expect(row.count == 7)
        #expect(row.allSatisfy { $0.1 == "·" })
    }
}
