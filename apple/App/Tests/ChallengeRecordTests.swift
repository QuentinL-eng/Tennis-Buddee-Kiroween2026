import Foundation
import Testing
@testable import TennisBuddee

/// Task 3: `ChallengeRecord` and the persistence merge (DC-3a, DC-3e). "No data is never written" is enforced
/// above this layer (SessionStore filters it before recording) and covered by the flow tests.
@MainActor @Suite struct ChallengeRecordTests {
    private func makePersistence() throws -> Persistence { try Persistence(inMemory: true) }

    @Test func oneRecordPerDayAndMode() throws {
        let p = try makePersistence()
        try p.recordChallenge(day: "2026-12-01", simulated: true, passed: false, counted: 4, target: 30)
        try p.recordChallenge(day: "2026-12-01", simulated: true, passed: false, counted: 9, target: 30)
        let records = p.challengeRecords(simulated: true)
        #expect(records.count == 1)
        #expect(records.first?.counted == 4 && records.first?.passed == false)
    }

    @Test func aPassReplacesAFailWithItsCountedAndTarget() throws {
        let p = try makePersistence()
        try p.recordChallenge(day: "2026-12-01", simulated: true, passed: false, counted: 4, target: 30)
        try p.recordChallenge(day: "2026-12-01", simulated: true, passed: true, counted: 31, target: 30)
        let records = p.challengeRecords(simulated: true)
        #expect(records.count == 1)
        #expect(records.first?.passed == true && records.first?.counted == 31 && records.first?.target == 30)
    }

    @Test func aFailNeverReplacesAPass() throws {
        let p = try makePersistence()
        try p.recordChallenge(day: "2026-12-01", simulated: true, passed: true, counted: 30, target: 30)
        // A later, worse attempt the same day must not demote the ⭐.
        try p.recordChallenge(day: "2026-12-01", simulated: true, passed: false, counted: 2, target: 30)
        let records = p.challengeRecords(simulated: true)
        #expect(records.count == 1)
        #expect(records.first?.passed == true && records.first?.counted == 30)
        // A later pass the same day also leaves the stored pass alone (still one ⭐: DC-3d counts days).
        try p.recordChallenge(day: "2026-12-01", simulated: true, passed: true, counted: 35, target: 30)
        #expect(p.challengeRecords(simulated: true).first?.counted == 30)
    }

    @Test func simulatedAndRealDaysAreKeptApart() throws {
        let p = try makePersistence()
        try p.recordChallenge(day: "2026-12-01", simulated: true, passed: true, counted: 30, target: 30)
        try p.recordChallenge(day: "2026-12-01", simulated: false, passed: false, counted: 1, target: 30)
        #expect(p.challengeRecords(simulated: true).count == 1)
        #expect(p.challengeRecords(simulated: false).count == 1)
        #expect(p.challengeRecords(simulated: true).first?.passed == true)
        #expect(p.challengeRecords(simulated: false).first?.passed == false)
    }

    @Test func recordsComeBackOldestFirst() throws {
        let p = try makePersistence()
        try p.recordChallenge(day: "2026-12-03", simulated: true, passed: false, counted: 0, target: 30)
        try p.recordChallenge(day: "2026-11-30", simulated: true, passed: true, counted: 30, target: 30)
        try p.recordChallenge(day: "2026-12-01", simulated: true, passed: false, counted: 5, target: 30)
        #expect(p.challengeRecords(simulated: true).map(\.day) == ["2026-11-30", "2026-12-01", "2026-12-03"])
    }
}
