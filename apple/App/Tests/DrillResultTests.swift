import AgentKit
import Foundation
import Testing
@testable import TennisBuddee

/// DR-1, DR-2: pass, not passed and no data, and the player's own target.
@Suite struct DrillResultTests {
    let sweetForehands = DrillLibrary.drill(focus: .sweetSpot, stroke: .forehand)  // 10 x 3 = 30, sweet-spot hits count
    let steadyForehands = DrillLibrary.drill(focus: .consistency, stroke: .forehand)  // 15 x 2 = 30, any hit

    func shot(_ n: Int, stroke: String = "Forehand", sweet: Bool?) -> ShotItem {
        ShotItem(id: "t\(n)", index: n, receivedAt: Date(timeIntervalSince1970: Double(n)), analysed: true, stroke: stroke,
                 spin: "Topspin", swingSpeed: 20, ballSpeed: 25, ballSpin: 0, faceAngle: 0, swingPath: 0, impactAlong: 0,
                 impactAcross: 0, isSweet: sweet, saturated: false)
    }

    @Test func reachingTheDefaultTargetPasses() {
        let shots = (0..<30).map { shot($0, sweet: true) }
        let r = DrillResult.evaluate(drill: sweetForehands, shots: shots, target: nil)
        #expect(r.outcome == .passed && r.counted == 30 && r.target == 30 && !r.targetIsCustom)
    }

    @Test func missingTheTargetIsNotPassed() {
        let shots = (0..<29).map { shot($0, sweet: true) } + [shot(99, sweet: false)]
        let r = DrillResult.evaluate(drill: sweetForehands, shots: shots, target: nil)
        #expect(r.outcome == .notPassed && r.counted == 29)
    }

    @Test func exceedingTheTargetPasses() {
        let shots = (0..<35).map { shot($0, sweet: true) }
        #expect(DrillResult.evaluate(drill: sweetForehands, shots: shots, target: nil).outcome == .passed)
    }

    @Test func noSweetSpotVerdictAtAllIsNoDataNotAFail() {
        let shots = (0..<40).map { shot($0, sweet: nil) }
        let r = DrillResult.evaluate(drill: sweetForehands, shots: shots, target: nil)
        #expect(r.outcome == .noData && r.counted == 0)
    }

    @Test func aMixCountsOnlyKnownSweetHits() {
        let shots = (0..<10).map { shot($0, sweet: true) } + (10..<20).map { shot($0, sweet: nil) }
            + (20..<30).map { shot($0, sweet: false) }
        let r = DrillResult.evaluate(drill: sweetForehands, shots: shots, target: nil)
        #expect(r.counted == 10 && r.outcome == .notPassed)
    }

    @Test func noShotsIsNotPassedNotNoData() {
        #expect(DrillResult.evaluate(drill: sweetForehands, shots: [], target: nil).outcome == .notPassed)
    }

    @Test func otherStrokesDoNotCountAndDoNotMakeNoData() {
        let backhands = (0..<5).map { shot($0, stroke: "Backhand", sweet: nil) }
        #expect(DrillResult.evaluate(drill: sweetForehands, shots: backhands, target: nil).outcome == .notPassed)
    }

    @Test func playerTargetReplacesTheDefault() {
        let shots = (0..<5).map { shot($0, sweet: true) }
        let r = DrillResult.evaluate(drill: sweetForehands, shots: shots, target: 5)
        #expect(r.outcome == .passed && r.target == 5 && r.targetIsCustom)
    }

    @Test func aTargetBelowOneIsIgnored() {
        let r = DrillResult.evaluate(drill: steadyForehands, shots: [], target: 0)
        #expect(r.target == 30 && !r.targetIsCustom)
    }

    @Test func anyHitDrillNeverReportsNoData() {
        let shots = (0..<3).map { shot($0, sweet: nil) }
        #expect(DrillResult.evaluate(drill: steadyForehands, shots: shots, target: nil).outcome == .notPassed)
    }
}
