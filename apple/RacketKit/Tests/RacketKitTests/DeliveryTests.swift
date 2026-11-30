import Foundation
import Testing
import TBProtocol
@testable import RacketKit

func fixture(_ name: String) throws -> Data {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try Data(contentsOf: root.appendingPathComponent("fixtures/\(name)"))
}

/// The golden line for one window shot, e.g. "FH flat swing=15.7320".
func goldenShots(_ name: String) throws -> [String] {
    let text = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("fixtures/\(name)"), encoding: .utf8)
    return text.split(separator: "\n").map(String.init)
}

@Suite struct FixtureAnalysisTests {
    /// The simulated racket's shot numbers come from core and match the C replay's golden file.
    @Test func windowAnalysisMatchesCGolden() throws {
        let windows = try FixtureWindows.load(try fixture("indoor_fh_8.bin"))
        let golden = try goldenShots("indoor_fh_8.shots.golden.txt")
        #expect(windows.count == golden.count)
        let strokes = ["FH", "BH", "SV", "VO"], spins = ["topspin", "flat", "slice"]
        for (w, line) in zip(windows, golden) {
            let a = try #require(w.analysis)
            let prefix = "\(strokes[Int(a.strokeRaw)]) \(spins[Int(a.spinRaw)]) swing=\(String(format: "%.4f", a.swingSpeedMps))"
            #expect(line.contains(prefix), "\(line) vs \(prefix)")
        }
    }
}

@MainActor @Suite struct DeliveryTests {
    @MainActor final class Harness {
        let link: SimulatedRacketLink
        var stored: [Shot] = []
        var acks: [UInt32] = []
        var requests: [[UInt8]] = []
        var failSaves = false
        var delivery: ShotDelivery!

        init() throws {
            link = try SimulatedRacketLink(fixtures: [try fixture("indoor_fh_8.bin")])
            link.posePeriod = .milliseconds(1)
            link.resendAfter = .milliseconds(150)
            delivery = ShotDelivery(savedShotIds: [], save: { [unowned self] shot in
                if self.failSaves { throw CocoaError(.fileWriteUnknown) }
                self.stored.append(shot)
            }, send: { [unowned self] cmd in
                if case .ackShot(let id) = cmd { self.acks.append(id) }
                if case .requestChunks(_, let c) = cmd { self.requests.append(c) }
                try self.link.send(cmd)
            })
            delivery.requestAfter = .milliseconds(30)
            link.onPacket = { [unowned self] p in self.delivery.handle(p) }
        }

        func connect() async throws {
            link.connect()
            try await wait { self.link.state.isConnected }
        }

        func wait(_ cond: () -> Bool) async throws {
            for _ in 0..<300 where !cond() { try await Task.sleep(for: .milliseconds(10)) }
            #expect(cond())
        }
    }

    @Test func cleanShotIsSavedAndAckedOnce() async throws {
        let h = try Harness()
        try await h.connect()
        h.link.swing()
        try await h.wait { h.stored.count == 1 }
        #expect(h.stored[0].window.count == 448)
        #expect(h.stored[0].analysis != nil)
        #expect(h.acks == [1])
        #expect(h.link.unackedShotIds.isEmpty)
    }

    @Test func lostChunksAreRequested() async throws {
        let h = try Harness()
        h.link.dropChunksOnFirstSend = [3, 10]
        try await h.connect()
        h.link.swing()
        try await h.wait { h.stored.count == 1 }
        #expect(h.requests.first == [3, 10])
        #expect(h.stored[0].window.count == 448)
    }

    @Test func failedSaveIsNotAckedAndArrivesAgain() async throws {
        let h = try Harness()
        h.failSaves = true
        try await h.connect()
        h.link.swing()
        try await Task.sleep(for: .milliseconds(100))
        #expect(h.acks.isEmpty)
        h.failSaves = false
        try await h.wait { h.stored.count == 1 }  // resend after 150 ms
        #expect(h.acks == [1])
    }

    @Test func resendOfSavedShotIsAckedNotDuplicated() throws {
        var a = ShotAssembler()
        let s = ShotSummary(shotId: 9, windowChunks: 0)
        guard case .complete = a.receive(s) else { Issue.record("expected complete"); return }
        a.markSaved(shotId: 9)
        #expect(a.receive(s) == .alreadySaved(shotId: 9))
    }

    @Test func tapsArriveAsPackets() async throws {
        let h = try Harness()
        var taps: [TapGesture] = []
        h.link.onPacket = { p in if case .tap(let t) = p { taps.append(t.gesture) } }
        try await h.connect()
        h.link.tap(.double)
        #expect(taps == [.double])
    }
}

@Suite struct ScoreTests {
    @Test func deuceAdvantageGame() {
        var s = TennisScore()
        for _ in 0..<3 { s.point(.me); s.point(.them) }
        #expect(s.pointCall == "deuce")
        s.point(.me)
        #expect(s.pointCall == "advantage me")
        s.point(.them)
        #expect(s.pointCall == "deuce")
        s.point(.me); s.point(.me)
        #expect(s.games.me == 1 && s.games.them == 0)
    }

    @Test func tieBreakAndMatch() {
        var s = TennisScore()
        func game(_ side: TennisScore.Side) { for _ in 0..<4 { s.point(side) } }
        for _ in 0..<6 { game(.me); game(.them) }
        #expect(s.inTieBreak)
        for _ in 0..<7 { s.point(.me) }
        #expect(s.setsWon.me == 1)
        for _ in 0..<6 { game(.me) }
        #expect(s.winner == .me)
        s.point(.them)
        #expect(s.winner == .me)  // no points after the match
    }

    @Test func serveAlternatesByGameAndInTieBreak() {
        var s = TennisScore(firstServer: .them)
        #expect(s.server == .them)
        for _ in 0..<4 { s.point(.me) }
        #expect(s.server == .me)
        func game(_ side: TennisScore.Side) { for _ in 0..<4 { s.point(side) } }
        // 11 more games to reach 6-6: total 12 games played, so the tie-break opens with game 13's server
        for k in 0..<11 { game(k % 2 == 0 ? .them : .me) }
        #expect(s.inTieBreak)
        let opener = s.server
        #expect(opener == .them)  // 12 games played, even, first server
        s.point(.me)
        #expect(s.server != opener)
        s.point(.me)
        #expect(s.server != opener)
        s.point(.me)
        #expect(s.server == opener)
    }

    @Test func situations() {
        var s = TennisScore(rules: .init(setsToWin: 1), firstServer: .me)
        for _ in 0..<3 { s.point(.me) }
        #expect(s.situation == .gamePoint(.me))
        s.undo(); s.undo(); s.undo()
        for _ in 0..<3 { s.point(.them) }
        #expect(s.situation == .breakPoint(.them))
        s.undo(); s.undo(); s.undo()
        func game(_ side: TennisScore.Side) { for _ in 0..<4 { s.point(side) } }
        for _ in 0..<5 { game(.me) }
        for _ in 0..<3 { s.point(.them) }  // 5-0, receiver... server is game 6 -> them serves
        for _ in 0..<3 { s.point(.me) }
        s.point(.me)  // advantage me
        #expect(s.situation == .matchPoint(.me))
    }

    @Test func undoRestoresPreviousPoint() {
        var s = TennisScore()
        s.point(.me); s.point(.me)
        s.undo()
        #expect(s.pointCall == "15-love")
        s.undo(); s.undo()
        #expect(s.pointCall == "love all")
        #expect(!s.canUndo)
    }
}
