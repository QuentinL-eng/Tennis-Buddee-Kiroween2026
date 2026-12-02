import Foundation
import Testing
@testable import TennisBuddee

/// Task 8: ChallengeShareCard renders to a non-nil image at the correct size (DC-5).
@MainActor @Suite struct ChallengeShareCardTests {
    @Test func cardRendersToANonNilImage() {
        let result = DrillResult(outcome: .passed, counted: 2, target: 2, targetIsCustom: false)
        let image = ChallengeShareImage.render(
            drillTitle: "Steady forehands",
            result: result,
            weekRow: [(Date(), "⭐")],
            streak: 1,
            date: Date(),
            simulated: true)
        #expect(image != nil)
        // 360×450 pt at scale 3 → 1080×1350 px
        if let image {
            #expect(image.width == 1080)
            #expect(image.height == 1350)
        }
    }

    @Test func cardRendersForNotPassedWithZeroStreak() {
        let result = DrillResult(outcome: .notPassed, counted: 1, target: 30, targetIsCustom: false)
        let image = ChallengeShareImage.render(
            drillTitle: "Brush up on the forehand",
            result: result,
            weekRow: [],
            streak: 0,
            date: Date(),
            simulated: false)
        #expect(image != nil)
    }
}
