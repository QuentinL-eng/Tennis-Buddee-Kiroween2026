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
        for _ in 0..<24 { s.match.tap(1) }  // 6 games to love
        #expect(s.match.score?.winner == .me)
        s.match.tap(3)  // undo
        #expect(s.match.score?.winner == nil)
        s.match.point(.me)
        s.match.end()
        #expect(s.match.history.first?.won == true)
        #expect(s.match.history.first?.sets == "6-0")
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
