import Testing
@testable import RacketKit

@Suite struct PointCountTests {
    @Test func countsUpAndUndoes() {
        var c = PointCount()
        #expect(c.call == "love all")
        #expect(c.leader == nil)
        c.point(.me); c.point(.me); c.point(.them)
        #expect(c.me == 2 && c.them == 1)
        #expect(c.call == "2-1")
        #expect(c.leader == .me)
        #expect(c.pointsPlayed == 3)
        c.undo()
        #expect(c.call == "2-0")
        c.point(.them); c.point(.them)
        #expect(c.call == "2 all")
        c.undo(); c.undo(); c.undo(); c.undo()
        #expect(c.me == 0 && c.them == 0)
        #expect(!c.canUndo)
        c.undo()
        #expect(c.me == 0 && c.them == 0)
    }

    @Test func noLimit() {
        var c = PointCount()
        for _ in 0..<150 { c.point(.them) }
        #expect(c.them == 150)
        #expect(c.leader == .them)
    }
}
