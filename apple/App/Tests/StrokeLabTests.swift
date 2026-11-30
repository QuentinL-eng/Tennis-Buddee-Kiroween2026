import Foundation
import Testing
@testable import TennisBuddee

/// Stroke lab numbers (APP-15) from hand-built shots.
@Suite struct StrokeLabTests {
    let now = Date(timeIntervalSince1970: 2_000_000_000)

    func shot(_ i: Int, daysAgo: Double, stroke: Int = 1, ball: Double = 20, swing: Double = 15, along: Double = 0.03,
              sweet: Bool? = true, session: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!) -> StrokeLab.Shot {
        StrokeLab.Shot(date: now.addingTimeInterval(-daysAgo * 86_400), session: session, indexInSession: i,
                       stroke: stroke, spin: 1, ballSpeed: ball, ballSpin: 10, swingSpeed: swing, along: along,
                       across: -0.01, isSweet: sweet)
    }

    @Test func filtersAveragesAndChange() {
        let recent = (0..<10).map { shot($0, daysAgo: 1, ball: 22) }
        let old = (0..<10).map { shot($0, daysAgo: 40, ball: 20) }
        let forehands = (0..<5).map { shot($0, daysAgo: 1, stroke: 0) }
        let lab = StrokeLab.compute(recent + old + forehands, filter: .backhand, now: now, speedUnit: .mph)
        #expect(lab.shotCount == 10)
        #expect(abs((lab.averageBall ?? 0) - 22) < 1e-9)
        #expect(abs((lab.ballChange ?? 0) - 2) < 1e-9)
        #expect(lab.mostSpin?.name == "Flat")
        #expect(lab.sweetRate == 1)
    }

    @Test func fadeFoundLateInSession() {
        let shots = (0..<80).map { shot($0, daysAgo: 1, swing: $0 < 50 ? 16 : 14) }
        let lab = StrokeLab.compute(shots, filter: .all, now: now, speedUnit: .mph)
        #expect(lab.drop?.afterShot == 50)
    }

    @Test func emptyIsEmpty() {
        let lab = StrokeLab.compute([], filter: .all, now: now, speedUnit: .mph)
        #expect(lab.shotCount == 0)
    }
}
