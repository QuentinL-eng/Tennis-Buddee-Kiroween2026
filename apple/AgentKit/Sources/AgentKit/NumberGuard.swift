import Foundation

/// Principle 9 and CO-2, enforced in code: the model never produces a number the player sees.
/// The model writes `{fact}` placeholders; code fills them from tool results. Any digit left in model text, or a
/// placeholder that no tool offered, rejects the text.
public enum NumberGuard {
    public enum Verdict: Equatable, Sendable {
        case ok(String)
        /// The model wrote a digit itself.
        case digits
        /// The model used a placeholder no tool result has.
        case unknownPlaceholder(String)
    }

    /// Spelled-out numbers are numbers too.
    static let numberWords: Set<String> = [
        "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
        "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty", "thirty", "forty",
        "fifty", "sixty", "seventy", "eighty", "ninety", "hundred", "thousand", "half", "dozen", "percent",
    ]

    /// Checks model text and fills its placeholders with code-made values.
    public static func fill(_ text: String, facts: [String: String]) -> Verdict {
        var out = ""
        var i = text.startIndex
        while i < text.endIndex {
            let c = text[i]
            if c == "{", let close = text[i...].firstIndex(of: "}") {
                let key = String(text[text.index(after: i)..<close]).trimmingCharacters(in: .whitespaces)
                guard let value = facts[key] else { return .unknownPlaceholder(key) }
                out += value
                i = text.index(after: close)
                continue
            }
            if c.isNumber { return .digits }
            out.append(c)
            i = text.index(after: i)
        }
        // Only the model's own words are checked: placeholder values come from code and may hold numbers.
        let modelWords = removingPlaceholders(text).lowercased().split { !$0.isLetter }.map(String.init)
        if modelWords.contains(where: numberWords.contains) { return .digits }
        return .ok(out.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func removingPlaceholders(_ text: String) -> String {
        var out = "", depth = 0
        for c in text {
            if c == "{" { depth += 1 } else if c == "}" { depth = max(0, depth - 1); out.append(" ") } else if depth == 0 { out.append(c) }
        }
        return out
    }

}
