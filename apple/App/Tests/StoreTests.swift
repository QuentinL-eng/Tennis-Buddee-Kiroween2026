import Foundation
import Testing
@testable import TennisBuddee

/// Store tests on in-memory storage with the simulated racket (APP-4, APP-5, APP-11, APP-12, APP-13, APP-14, APP-15).
@MainActor @Suite struct StoreTests {
    func makeStores() throws -> AppStores {
        try AppStores(inMemory: true, defaults: UserDefaults(suiteName: "test-\(UUID())")!)
    }

    func waitFor(_ cond: () -> Bool) async throws {
        for _ in 0..<500 where !cond() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(cond())
    }

    @Test func simulatedSwingIsSavedAndShownEverywhere() async throws {
        let s = try makeStores()
        #expect(s.racket.isSimulated)
        s.racket.connect()
        try await waitFor { s.racket.isConnected }
        s.session.start(simulated: true)
        s.racket.simulateSwing()
        try await waitFor { s.session.liveShots.count == 1 }
        #expect(s.session.lastShot?.analysed == true)
        s.session.stop()
        s.refreshDerived()
        #expect(s.history.sessions.count == 1)
        #expect(s.history.sessions[0].swingCount == 1)
        #expect(s.insights.week.totalSwings == 1)
        #expect(s.insights.week.averageSpeedMetersPerSecond != nil)
        let shot = try #require(s.history.shots(in: s.history.sessions[0].id).first)
        let film = try #require(s.history.swingFilm(session: s.history.sessions[0].id, shotId: shot.id))
        #expect(film.frames.count == 448)
    }

    @Test func emptySessionIsNotKept() throws {
        let s = try makeStores()
        s.session.start(simulated: true)
        s.session.stop()
        s.refreshDerived()
        #expect(s.history.sessions.isEmpty)
    }

    @Test func renameAndDelete() async throws {
        let s = try makeStores()
        s.racket.connect()
        try await waitFor { s.racket.isConnected }
        s.racket.simulateSwing()  // no session running: one is opened for the shot
        try await waitFor { s.session.liveShots.count == 1 }
        s.session.stop()
        s.history.reload()
        let id = try #require(s.history.sessions.first?.id)
        s.history.rename(id, to: "Club night")
        #expect(s.history.sessions.first?.title == "Club night")
        s.history.delete(id)
        #expect(s.history.sessions.isEmpty)
    }

    @Test func matchByTapsAndSave() throws {
        let s = try makeStores()
        s.players.add(name: "Quentin Lynch", rightHanded: true)
        #expect(s.players.active?.firstName == "Quentin")
        s.match.start(opponent: "Sam", bestOf: 1)
        var t = Date()
        for _ in 0..<24 {  // 6 games to love, one double tap on the face per point, spaced past the score hold
            t += TapScoring.holdAfterScore + 1
            s.match.tap(RacketTap(count: 2, side: .face, uptimeMs: nil), at: t)
        }
        #expect(s.match.score?.winner == .me)
        s.match.undo()
        #expect(s.match.score?.winner == nil)
        s.match.point(.me)
        s.match.end()
        #expect(s.match.history.first?.won == true)
        #expect(s.match.history.first?.sets == "6-0")
    }

    @Test func tapsAreGuardedAgainstAccidents() throws {
        let s = try makeStores()
        s.match.start(opponent: "Sam", bestOf: 3, mode: .count)
        func tap(_ n: Int, _ side: RacketTap.Side, ms: UInt32, at t: Date) {
            s.match.tap(RacketTap(count: n, side: side, uptimeMs: ms), at: t)
        }
        let t = Date()
        tap(1, .face, ms: 1_000, at: t)  // single tap never scores
        tap(3, .face, ms: 1_000, at: t)  // nor a triple
        tap(2, .unknown, ms: 1_000, at: t)  // nor an unclear side
        #expect(s.match.count?.pointsPlayed == 0)
        tap(2, .edge, ms: 1_000, at: t)  // edge = their point
        #expect(s.match.count?.them == 1)
        tap(2, .face, ms: 2_000, at: t + 1)  // same gesture read again: ignored
        #expect(s.match.count?.me == 0)
        s.match.noteHit(.uptimeMs(20_000), at: t + 10)
        tap(2, .face, ms: 22_000, at: t + 12)  // rally still on
        #expect(s.match.count?.me == 0)
        tap(2, .face, ms: 30_000, at: t + 20)  // face = my point
        #expect(s.match.count?.me == 1)
    }

    @Test func aTapFollowedByAHitIsTakenBack() throws {
        let s = try makeStores()
        s.match.start(opponent: "Sam", bestOf: 3, mode: .count)
        let t = Date()
        s.match.tap(RacketTap(count: 2, side: .face, uptimeMs: 50_000), at: t)
        #expect(s.match.count?.me == 1)
        // the hit 2.5 s after the tap on the racket clock reaches the phone later still: the point is undone
        s.match.noteHit(.uptimeMs(52_500), at: t + 4)
        #expect(s.match.count?.me == 0)

        s.match.tap(RacketTap(count: 2, side: .edge, uptimeMs: 80_000), at: t + 30)
        s.match.noteHit(.uptimeMs(83_500), at: t + 34)  // 3.5 s later: a new rally, the point stands
        #expect(s.match.count?.them == 1)

        s.match.tap(RacketTap(count: 2, side: .face, uptimeMs: nil), at: t + 60)
        s.match.noteHit(.wallClock(t + 61), at: t + 62)  // wall-clock stamped hit 1 s after: undone
        #expect(s.match.count?.me == 0)
    }

    @Test func homeButtonsRoute() throws {
        let s = try makeStores()
        s.router.tab = .home
        s.router.homePath.append(.history)
        #expect(s.router.homePath == [.history])
        s.router.showPlayers = true
        #expect(s.router.showPlayers)
    }
}
