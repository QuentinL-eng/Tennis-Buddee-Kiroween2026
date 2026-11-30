import AgentTools
import Foundation

/// CQ-2 and CQ-3, enforced in code: model text for a `new` player holds no club or pro tennis words, and text for
/// a `club` player holds no pro words. A level changes the words, never the facts.
/// Words come from agent/levels.yaml (generated as `LevelTerms`).
public enum TermGuard {
    public enum Verdict: Equatable, Sendable {
        case ok
        /// The text used a term above the player's level.
        case tooTechnical(LevelTerm)
    }

    public static func check(_ text: String, level: PlayerLevel) -> Verdict {
        for (term, regex) in patterns where term.from > level {
            if regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil { return .tooTechnical(term) }
        }
        return .ok
    }

    /// Swaps every term above the level for its plain wording, keeping a capital letter at the start of a match.
    /// Used on text written by code, so the same promise holds for the app-written answer.
    public static func simplify(_ text: String, level: PlayerLevel) -> String {
        var out = text
        for (term, regex) in patterns where term.from > level {
            let matches = regex.matches(in: out, range: NSRange(out.startIndex..., in: out))
            for m in matches.reversed() {
                guard let r = Range(m.range, in: out) else { continue }
                var plain = term.plain
                if out[r.lowerBound].isUppercase { plain = plain.prefix(1).uppercased() + plain.dropFirst() }
                out.replaceSubrange(r, with: plain)
            }
        }
        return out
    }

    /// The part of the system prompt that sets the voice and lists the words to avoid.
    public static func prompt(level: PlayerLevel) -> String {
        var p = "Player level: \(level.label). \(level.style)"
        let banned = LevelTerms.all.filter { $0.from > level }
        if !banned.isEmpty {
            p += " Never use these words; say the plain wording instead: "
                + banned.map { "\"\($0.term)\" means \"\($0.plain)\"" }.joined(separator: "; ") + "."
        }
        return p
    }

    /// The retry message after a refused answer.
    public static func retryMessage(_ term: LevelTerm) -> String {
        "Do not use the words \"\(term.term)\". Say \"\(term.plain)\" instead."
    }

    /// One whole-word, case-blind matcher per term, longest terms first. A hyphen or a space in a term matches
    /// either ("follow-through", "follow through"), and a plural "s" after the term still counts as the term.
    static let patterns: [(LevelTerm, NSRegularExpression)] = LevelTerms.all
        .sorted { $0.term.count > $1.term.count }
        .map { term in
            let words = term.term.split { $0 == " " || $0 == "-" }.map { NSRegularExpression.escapedPattern(for: String($0)) }
            let pattern = "(?<![A-Za-z])" + words.joined(separator: "[\\s-]+") + "s?(?![A-Za-z])"
            // the pattern is built from the generated word list and fixed pieces, so it always compiles
            return (term, try! NSRegularExpression(pattern: pattern, options: .caseInsensitive))
        }
}
