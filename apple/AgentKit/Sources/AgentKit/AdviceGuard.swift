import Foundation

/// CV-7 and CV-12, enforced in code: keeps measured racket facts ("Your data shows") apart from coached body/footwork
/// steps ("Try this"), preserves tool-computed targets and measured gaps, and scores answers in the eval harness.
public enum AdviceGuard {
    public enum Verdict: Equatable, Sendable {
        case ok
        /// Measured facts were provided, but the answer did not label them "Your data shows".
        case missingMeasuredLabel
        /// No measured gap passed its noise floor, yet the answer claimed "Your data shows".
        case falseMeasuredClaim
        /// Coached steps were provided, but the answer did not label them "Try this".
        case missingStepsLabel
        /// Coached steps appeared before the measured facts instead of after.
        case wrongLabelOrder
        /// A required target or measured-gap placeholder from the tool was dropped.
        case missingFact(String)
    }

    /// CV-12 per-case eval breakdown on the final rendered text. Each field is nil when that layer was not in the tool result.
    public struct Score: Equatable, Sendable {
        public let targetOK: Bool?
        public let measuredOK: Bool?
        public let stepsOK: Bool?
        public let labelOrderOK: Bool
        public let extraSteps: Int
    }

    static let measuredPrefix = "your data shows"
    static let notExplainedPrefix = "the racket data does not explain"
    static let stepsPrefix = "try this"

    /// Checks model text (with `{placeholders}` still intact) against the tool results returned for this turn (CV-7).
    /// Non-advice turns always pass.
    public static func check(_ raw: String, results: [ToolResult]) -> Verdict {
        let adviceResults = results.filter { $0.words["advice"] != nil }
        guard !adviceResults.isEmpty else { return .ok }

        let lower = raw.lowercased()
        let placeholders = Diagnose.placeholders(in: raw)

        let measuredTexts = adviceResults.compactMap { $0.words["measured"] }
        let hasMeasuredGap = measuredTexts.contains { $0.lowercased().hasPrefix(measuredPrefix) }
        let hasNotExplained = measuredTexts.contains { $0.lowercased().hasPrefix(notExplainedPrefix) }
        let hasSteps = adviceResults.contains { $0.words["steps"] != nil }

        // Require every target and measured-gap number returned by the tool to appear as its placeholder.
        for r in adviceResults {
            for key in ["target_change", "target_goal", "gap1_by", "gap2_by"] where r.numbers[key] != nil {
                if !placeholders.contains(key) { return .missingFact(key) }
            }
        }

        if hasMeasuredGap && !lower.contains(measuredPrefix) { return .missingMeasuredLabel }
        if !hasMeasuredGap && hasNotExplained && lower.contains(measuredPrefix) { return .falseMeasuredClaim }
        if hasSteps && !lower.contains(stepsPrefix) { return .missingStepsLabel }

        if hasMeasuredGap, hasSteps,
           let mRange = lower.range(of: measuredPrefix),
           let sRange = lower.range(of: stepsPrefix),
           sRange.lowerBound < mRange.lowerBound {
            return .wrongLabelOrder
        }
        return .ok
    }

    /// Retry guidance sent to the model after a refused advice answer.
    public static func retryMessage(_ verdict: Verdict) -> String {
        switch verdict {
        case .ok:
            return ""
        case .missingMeasuredLabel:
            return "Start the measured sentence with \"Your data shows\" so measured facts stay separate from coaching steps."
        case .falseMeasuredClaim:
            return "Do not say \"Your data shows\". Say that the racket data does not explain the difference."
        case .missingStepsLabel:
            return "Start the coaching steps with \"Try this\" so they stay separate from measured facts."
        case .wrongLabelOrder:
            return "Put \"Your data shows\" before \"Try this\", in that order."
        case .missingFact(let key):
            return "Include the placeholder {\(key)} exactly as given in the facts."
        }
    }

    /// Scores a final rendered answer (numbers filled) against a `diagnose` tool result for CV-12.
    public static func score(_ answer: String, result: ToolResult) -> Score {
        guard result.words["advice"] != nil else {
            return Score(targetOK: nil, measuredOK: nil, stepsOK: nil, labelOrderOK: true, extraSteps: 0)
        }
        let lower = answer.lowercased()
        let facts = result.allFacts

        // 1. Layer 2: target change/goal from the tool (CV-2, CV-12 >= 0.90)
        let targetOK: Bool?
        if let targetCue = result.words["target"] {
            let keys = Diagnose.placeholders(in: targetCue).sorted()
            let preSteps: String = if let tryRange = lower.range(of: stepsPrefix) {
                String(answer[..<tryRange.lowerBound])
            } else {
                answer
            }
            let targetWords = contentWords(targetCue)
            let sentences = splitSentences(preSteps)
            targetOK = sentences.contains { sentence in
                let hasValues = keys.allSatisfy { k in facts[k].map { sentence.contains($0) } ?? false }
                guard hasValues else { return false }
                let sl = sentence.lowercased()
                let hasTargetWord = sl.contains("target") || sl.contains("aim") || sl.contains("goal")
                let overlap = targetWords.isEmpty ? 1.0 : Double(targetWords.intersection(contentWords(sentence)).count) / Double(targetWords.count)
                return hasTargetWord || overlap >= 0.50
            }
        } else {
            targetOK = nil
        }

        // 2. Layer 3 (measured): gaps match the tool's gaps and carry the honest label (CV-4, CV-5, CV-12 == 1.00)
        let measuredOK: Bool?
        let hasMeasuredGap: Bool
        if let measured = result.words["measured"] {
            let isGap = measured.lowercased().hasPrefix(measuredPrefix)
            hasMeasuredGap = isGap
            if isGap {
                let gapKeys = Diagnose.placeholders(in: measured).sorted()
                let hasNumbers = gapKeys.allSatisfy { k in facts[k].map { answer.contains($0) } ?? false }
                measuredOK = lower.contains(measuredPrefix) && hasNumbers
            } else {
                // No gap passed its noise floor: must not falsely claim "Your data shows"
                let honest = lower.contains("does not explain") || lower.contains("doesn't explain")
                measuredOK = !lower.contains(measuredPrefix) && honest
            }
        } else {
            hasMeasuredGap = false
            measuredOK = nil
        }

        // 3. Layer 3 (coached): holds the coached steps under "Try this" and does not invent others (CV-6, CV-12 >= 0.85)
        var stepsOK: Bool? = nil
        var extraSteps = 0
        if let rawSteps = result.words["steps"] {
            let expected = expectedStepSentences(from: rawSteps)
            if let tryRange = lower.range(of: stepsPrefix) {
                let afterTry = String(answer[tryRange.upperBound...])
                let body = trimTrailingClauses(afterTry, hasProgress: result.words["progress"] != nil)
                let got = splitSentences(body)
                let allCovered = expected.allSatisfy { exp in got.contains { matchesStep(exp, candidate: $0) } }
                let unmatched = got.filter { cand in !expected.contains { matchesStep($0, candidate: cand) } }
                extraSteps = unmatched.count
                stepsOK = allCovered && extraSteps == 0
            } else {
                stepsOK = false
            }
        }

        let labelOrderOK: Bool
        if hasMeasuredGap, result.words["steps"] != nil,
           let mRange = lower.range(of: measuredPrefix),
           let sRange = lower.range(of: stepsPrefix) {
            labelOrderOK = mRange.lowerBound < sRange.lowerBound
        } else {
            labelOrderOK = !(hasMeasuredGap && result.words["steps"] != nil)
        }

        return Score(targetOK: targetOK, measuredOK: measuredOK, stepsOK: stepsOK, labelOrderOK: labelOrderOK, extraSteps: extraSteps)
    }

    static func expectedStepSentences(from rawSteps: String) -> [String] {
        var text = rawSteps.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.lowercased().hasPrefix(stepsPrefix) {
            text = String(text.dropFirst(stepsPrefix.count))
        }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: ": ").union(.whitespacesAndNewlines))
        return splitSentences(text)
    }

    /// Strips the optional progress sentence and the drill call-to-action tail from the text after "Try this".
    static func trimTrailingClauses(_ text: String, hasProgress: Bool) -> String {
        var s = text.trimmingCharacters(in: CharacterSet(charactersIn: ": ").union(.whitespacesAndNewlines))
        if hasProgress, let r = s.range(of: "since i last checked", options: .caseInsensitive) {
            s = String(s[..<r.lowerBound])
        }
        let sentences = splitSentences(s)
        let kept = sentences.filter { !isDrillTail($0) }
        return kept.joined(separator: ". ")
    }

    static func isDrillTail(_ sentence: String) -> Bool {
        let l = sentence.lowercased()
        return l.contains("start drill") || l.contains("drill for this") || l.contains("drill below") || l.contains("tap start")
    }

    static func splitSentences(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet(charactersIn: ".!?\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Two step sentences match when they share at least 70% of the expected step's content words.
    static func matchesStep(_ expected: String, candidate: String) -> Bool {
        let expWords = contentWords(expected)
        guard !expWords.isEmpty else { return true }
        let candWords = contentWords(candidate)
        let overlap = expWords.intersection(candWords).count
        return Double(overlap) / Double(expWords.count) >= 0.70
    }

    static let stopWords: Set<String> = [
        "a", "an", "and", "at", "be", "for", "from", "in", "is", "it", "of", "on", "or", "so", "that", "the", "to", "with", "your", "you",
    ]

    static func contentWords(_ s: String) -> Set<String> {
        let words = s.lowercased().split { !$0.isLetter }.map(String.init)
        let filtered = Set(words.filter { $0.count > 1 && !stopWords.contains($0) })
        return filtered.isEmpty ? Set(words) : filtered
    }
}
