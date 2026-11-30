import AgentTools
import Foundation
import Testing
@testable import AgentKit

/// CV-7 and CV-12: engine keeps measured and coached apart, preserves tool targets/gaps, and eval catches invented steps.
@Suite struct AdviceGuardTests {
    func threeLayerResult(withGap: Bool = true, withProgress: Bool = false) -> ToolResult {
        var numbers: [String: String] = ["along_cm": "3 cm", "target_change": "3 cm"]
        var words: [String: String] = [
            "advice": "Contact is {along_cm} toward the tip. You are reaching.",
            "target": "Target: bring your contact {target_change} closer to the middle.",
            "steps": "Try this: Take a small step toward the ball before you swing. Your arm should stay relaxed. Watch your hit spot on your next shots.",
        ]
        if withGap {
            numbers["gap1_by"] = "6\u{00B0}"
            words["measured"] = "Your data shows: on your shots near the middle, your racket face angle is {gap1_by} more open than on your shots far from the middle."
        } else {
            words["measured"] = "The racket data does not explain what changes between your shots near the middle and your shots far from the middle."
        }
        if withProgress {
            numbers["prev_value"] = "5 cm"
            numbers["now_value"] = "3 cm"
            words["progress"] = "Since I last checked, your contact offset went from {prev_value} to {now_value}, which is better."
        }
        let measuredFilled = withGap
            ? "Your data shows: on your shots near the middle, your racket face angle is 6\u{00B0} more open than on your shots far from the middle."
            : "The racket data does not explain what changes between your shots near the middle and your shots far from the middle."
        let progressFilled = withProgress ? " Since I last checked, your contact offset went from 5 cm to 3 cm, which is better." : ""
        let fb = "Contact is 3 cm toward the tip. You are reaching. Target: bring your contact 3 cm closer to the middle. "
            + "\(measuredFilled) \(words["steps"]!)\(progressFilled) Tap Start drill to practise it."
        return ToolResult(numbers: numbers, words: words, fallback: fb)
    }

    @Test func validThreeLayerAnswerPassesCheckAndScore() {
        let r = threeLayerResult(withGap: true, withProgress: true)
        let raw = "Contact is {along_cm} toward the tip. Target: bring your contact {target_change} closer to the middle. "
            + "Your data shows: on your shots near the middle, your racket face angle is {gap1_by} more open than on your shots far from the middle. "
            + "Try this: Take a small step toward the ball before you swing. Your arm should stay relaxed. Watch your hit spot on your next shots. "
            + "Since I last checked, your contact offset went from {prev_value} to {now_value}, which is better. Tap Start drill to practise it."
        #expect(AdviceGuard.check(raw, results: [r]) == .ok)
        let score = AdviceGuard.score(r.fallback, result: r)
        #expect(score.targetOK == true)
        #expect(score.measuredOK == true)
        #expect(score.stepsOK == true)
        #expect(score.labelOrderOK == true)
        #expect(score.extraSteps == 0)
    }

    @Test func refusesMissingMeasuredOrStepsLabelsAndWrongOrder() {
        let r = threeLayerResult(withGap: true)
        let noMeasuredLabel = "Contact is {along_cm} off. Target: {target_change}. Face angle differs by {gap1_by}. Try this: step in."
        #expect(AdviceGuard.check(noMeasuredLabel, results: [r]) == .missingMeasuredLabel)

        let noStepsLabel = "Contact is {along_cm} off. Target: {target_change}. Your data shows face angle differs by {gap1_by}. Step in."
        #expect(AdviceGuard.check(noStepsLabel, results: [r]) == .missingStepsLabel)

        let reversed = "Contact is {along_cm} off. Target: {target_change}. Try this: step in. Your data shows face angle differs by {gap1_by}."
        #expect(AdviceGuard.check(reversed, results: [r]) == .wrongLabelOrder)

        let droppedGap = "Contact is {along_cm} off. Target: {target_change}. Your data shows a difference. Try this: step in."
        #expect(AdviceGuard.check(droppedGap, results: [r]) == .missingFact("gap1_by"))

        let droppedTarget = "Contact is {along_cm} off. Your data shows {gap1_by}. Try this: step in."
        #expect(AdviceGuard.check(droppedTarget, results: [r]) == .missingFact("target_change"))
    }

    @Test func refusesFalseMeasuredClaimWhenNoGapPassedFloor() {
        let r = threeLayerResult(withGap: false)
        let falseClaim = "Contact is {along_cm} off. Target: {target_change}. Your data shows your swing was slow. Try this: step in."
        #expect(AdviceGuard.check(falseClaim, results: [r]) == .falseMeasuredClaim)

        let honest = "Contact is {along_cm} off. Target: {target_change}. The racket data does not explain the difference. Try this: step in."
        #expect(AdviceGuard.check(honest, results: [r]) == .ok)
        let score = AdviceGuard.score(r.fallback, result: r)
        #expect(score.measuredOK == true && score.targetOK == true && score.stepsOK == true)
    }

    @Test func evalScorerCatchesInventedStepsAndDroppedLayers() {
        let r = threeLayerResult(withGap: true)
        // Model adds an invented 4th step after the 3 vetted steps
        let withInvented = "Contact is 3 cm toward the tip. Target: bring your contact 3 cm closer to the middle. "
            + "Your data shows: face angle is 6\u{00B0} more open. "
            + "Try this: Take a small step toward the ball before you swing. Your arm should stay relaxed. Watch your hit spot on your next shots. "
            + "Also bend your knees deeper before every split step. Tap Start drill to practise it."
        let s1 = AdviceGuard.score(withInvented, result: r)
        #expect(s1.stepsOK == false && s1.extraSteps == 1)
        #expect(s1.targetOK == true && s1.measuredOK == true)

        // Model drops one of the 3 coached steps
        let droppedStep = "Contact is 3 cm toward the tip. Target: bring your contact 3 cm closer to the middle. "
            + "Your data shows: face angle is 6\u{00B0} more open. "
            + "Try this: Take a small step toward the ball before you swing. Watch your hit spot on your next shots."
        let s2 = AdviceGuard.score(droppedStep, result: r)
        #expect(s2.stepsOK == false && s2.extraSteps == 0)

        // Model omits the target value
        let noTarget = "Contact is 3 cm toward the tip. Your data shows: face angle is 6\u{00B0} more open. "
            + "Try this: Take a small step toward the ball before you swing. Your arm should stay relaxed. Watch your hit spot on your next shots."
        let s3 = AdviceGuard.score(noTarget, result: r)
        #expect(s3.targetOK == false)
    }

    @Test func engineRetriesUnlabelledAdviceAndFallsBackIfStillUnlabelled() async throws {
        let call = "<|tool_call_start|>[diagnose(stroke='forehand')]<|tool_call_end|>"
        let result = threeLayerResult(withGap: true)

        // First answer drops "Try this", second answer fixes it
        let fixed = "Contact is {along_cm} off. Target: {target_change}. Your data shows {gap1_by} more open. "
            + "Try this: Take a small step toward the ball before you swing. Your arm should stay relaxed. Watch your hit spot on your next shots."
        let tools1 = await MainActor.run { GoldenTools(result) }
        let runtime1 = MaxTokenRecordingRuntime([call, "Contact is {along_cm} off. Target: {target_change}. Your data shows {gap1_by}. Step in.", fixed])
        let reply1 = try await MainActor.run { CoachEngine(runtime: runtime1, tools: tools1) }
            .ask("What should I work on with my forehand?", level: .club)
        #expect(reply1.trace.labelRejections == 1 && !reply1.trace.usedFallbackText)
        #expect(reply1.text.contains("Your data shows 6\u{00B0}") && reply1.text.contains("Try this:"))
        #expect(runtime1.maxTokensSeen == [96, 256, 256])

        // Two bad answers fall back to the properly labelled app text
        let tools2 = await MainActor.run { GoldenTools(result) }
        let runtime2 = MaxTokenRecordingRuntime([call, "Contact is {along_cm}.", "Still missing labels {along_cm}."])
        let reply2 = try await MainActor.run { CoachEngine(runtime: runtime2, tools: tools2) }
            .ask("What should I work on with my forehand?", level: .club)
        #expect(reply2.trace.labelRejections == 2 && reply2.trace.usedFallbackText)
        #expect(reply2.text == result.fallback)
    }
}

private final class MaxTokenRecordingRuntime: LocalModelRuntime, @unchecked Sendable {
    let label = "token-record"
    var maxTokensSeen: [Int] = []
    var replies: [String]
    init(_ replies: [String]) { self.replies = replies }
    func complete(_ messages: [ChatMessage], toolsJSON: String?, maxTokens: Int) async throws -> String {
        maxTokensSeen.append(maxTokens)
        return replies.isEmpty ? "" : replies.removeFirst()
    }
}
