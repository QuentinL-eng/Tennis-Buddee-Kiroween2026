import Foundation
import Testing
@testable import TennisBuddee

/// DR-5: the recap card's data, its missing-data rules and the rendered image.
@MainActor @Suite struct SessionRecapTests {
    func shot(_ n: Int, speed: Double = 20, analysed: Bool = true, sweet: Bool? = nil) -> ShotItem {
        ShotItem(id: "q\(n)", index: n, receivedAt: Date(timeIntervalSince1970: Double(n)), analysed: analysed,
                 stroke: "Forehand", spin: "Flat", swingSpeed: speed, ballSpeed: 25, ballSpin: 0, faceAngle: 0,
                 swingPath: 0, impactAlong: 0, impactAcross: 0, isSweet: sweet, saturated: false)
    }

    func recap(_ shots: [ShotItem], seconds: Double = 600) -> SessionRecap {
        SessionRecap.make(sessionId: UUID(), title: "Morning practice", date: Date(timeIntervalSince1970: 0),
                          durationSeconds: seconds, shots: shots)
    }

    @Test func theBestShotIsTheFastestAnalysedSwingAndTiesGoToTheEarlier() {
        let r = recap([shot(1, speed: 20), shot(2, speed: 31), shot(3, speed: 31), shot(4, speed: 40, analysed: false)])
        #expect(r.best?.id == "q2" && r.topSwingSpeed == 31 && r.hits == 4)
    }

    @Test func fieldsWithNoDataAreLeftOffNotShownAsZero() {
        let none = recap([shot(1, analysed: false)])
        #expect(none.best == nil && none.topSwingSpeed == nil && none.sweetRate == nil)
        #expect(none.rows(unit: .mph).map(\.label) == ["Time", "Hits"])
        let all = recap([shot(1, speed: 30, sweet: true), shot(2, speed: 20, sweet: false)])
        #expect(all.rows(unit: .mph).map(\.label) == ["Time", "Hits", "Top swing", "Sweet spot"])
        #expect(all.rows(unit: .mph).last?.value == "50%")
    }

    @Test func zeroHitsAndZeroTimeGiveNoRowsAndNoFailure() {
        let r = recap([], seconds: 0)
        #expect(r.rows(unit: .kmh).isEmpty && r.hits == 0 && r.best == nil)
        #expect(RecapImage.render(r, unit: .kmh, still: nil) != nil)
    }

    @Test func speedFollowsTheUnit() {
        let r = recap([shot(1, speed: 30)])
        #expect(r.rows(unit: .mph).contains(.init(label: "Top swing", value: "67 mph")))
        #expect(r.rows(unit: .kmh).contains(.init(label: "Top swing", value: "108 km/h")))
    }

    @Test func theImageHasTheCardSize() throws {
        let image = try #require(RecapImage.render(recap([shot(1, speed: 30)]), unit: .mph, still: nil))
        #expect(image.width == Int(RecapCardView.size.width * 3) && image.height == Int(RecapCardView.size.height * 3))
    }

    @Test func aStillOfARealPoseRenders() throws {
        let still = try #require(RacketScene.stillImage(.display(leaning: 20), pixelHeight: 200))
        #expect(still.width == 200 && still.height == 200)
    }

    @Test func finishingASessionKeepsTheRecapUntilDismissedOrNextStart() async throws {
        let s = try AppStores(inMemory: true, defaults: UserDefaults(suiteName: "test-\(UUID())")!)
        s.racket.connect()
        for _ in 0..<300 where !s.racket.isConnected { try await Task.sleep(for: .milliseconds(10)) }
        s.session.start(simulated: true)
        s.racket.simulateSwing()
        for _ in 0..<1500 where s.session.liveShots.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        s.session.stop()
        let r = try #require(s.session.lastRecap)
        #expect(r.hits == 1 && r.best != nil)
        #expect(s.history.swingFilm(session: r.sessionId, shotId: try #require(r.best).id) != nil)
        s.session.dismissRecap()
        #expect(s.session.lastRecap == nil)
        s.session.start(simulated: true)
        s.session.stop()  // empty session: no recap
        #expect(s.session.lastRecap == nil)
    }
}
