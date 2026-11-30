import AgentKit
import Foundation
import Testing
@testable import TennisBuddee

/// DR-3, DR-4: countdown, hits only while active, rest between sets, done.
@Suite struct DrillRunTests {
    let drill = DrillLibrary.drill(focus: .consistency, stroke: .forehand)  // 15 reps x 2 sets, rest 60 s, any hit
    let t0 = Date(timeIntervalSince1970: 1_000)

    func shot(_ n: Int, sweet: Bool? = nil) -> ShotItem {
        ShotItem(id: "r\(n)", index: n, receivedAt: t0, analysed: true, stroke: "Forehand", spin: "Topspin", swingSpeed: 20,
                 ballSpeed: 25, ballSpin: 0, faceAngle: 0, swingPath: 0, impactAlong: 0, impactAcross: 0, isSweet: sweet,
                 saturated: false)
    }

    @Test func countsDownThenIsActive() {
        let run = DrillRun(drill: drill, customTarget: nil, startsAt: t0.addingTimeInterval(3))
        #expect(run.phase(at: t0) == .countdown(remaining: 3))
        #expect(run.phase(at: t0.addingTimeInterval(2)) == .countdown(remaining: 1))
        #expect(run.phase(at: t0.addingTimeInterval(3)) == .active)
    }

    @Test func hitsDuringCountdownAreNotCounted() {
        var run = DrillRun(drill: drill, customTarget: nil, startsAt: t0.addingTimeInterval(3))
        let early = run.record(shot(1), at: t0.addingTimeInterval(1))
        #expect(!early)
        #expect(run.counted == 0)
        let onTime = run.record(shot(2), at: t0.addingTimeInterval(3))
        #expect(onTime)
        #expect(run.counted == 1)
    }

    @Test func restStartsAtTheEndOfASetAndHitsDuringRestDoNotCount() {
        var run = DrillRun(drill: drill, customTarget: nil, startsAt: t0)
        for i in 1...15 { run.record(shot(i), at: t0.addingTimeInterval(Double(i))) }
        let end = t0.addingTimeInterval(15)
        #expect(run.phase(at: end) == .rest(remaining: 60))
        let resting = run.record(shot(99), at: end.addingTimeInterval(10))
        #expect(!resting)
        #expect(run.counted == 15)
        #expect(run.phase(at: end.addingTimeInterval(60)) == .active)
    }

    @Test func skipEndsTheRestEarly() {
        var run = DrillRun(drill: drill, customTarget: nil, startsAt: t0)
        for i in 1...15 { run.record(shot(i), at: t0) }
        run.skipRest()
        #expect(run.phase(at: t0) == .active)
    }

    @Test func noRestAfterTheLastSetAndItEndsDone() {
        var run = DrillRun(drill: drill, customTarget: nil, startsAt: t0)
        var now = t0
        for i in 1...30 {
            run.record(shot(i), at: now)
            if i == 15 { run.skipRest() }
            now = now.addingTimeInterval(1)
        }
        #expect(run.phase(at: now) == .done && run.counted == 30)
        let afterDone = run.record(shot(31), at: now)
        #expect(!afterDone)
        #expect(run.result.outcome == .passed)
    }

    @Test func playerTargetEndsTheDrillEarly() {
        var run = DrillRun(drill: drill, customTarget: 5, startsAt: t0)
        for i in 1...5 { run.record(shot(i), at: t0) }
        #expect(run.phase(at: t0) == .done && run.result.targetIsCustom)
    }
}
