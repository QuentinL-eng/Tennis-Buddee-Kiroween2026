// GENERATED, DO NOT EDIT. Source: agent/levels.yaml
// levels.yaml sha256 fb64f3fd8380fe86e9c204c64f5ee8fac1f8f84cac717e9249f87215cd06c445
// Regenerate with `make agent-tools`.

/// How much tennis language a player wants to hear (CQ-1).
public enum PlayerLevel: String, CaseIterable, Sendable, Comparable {
    case new = "new"
    case club = "club"
    case pro = "pro"

    public static let `default` = PlayerLevel.club

    public static func < (a: PlayerLevel, b: PlayerLevel) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }

    public var label: String {
        switch self {
        case .new: "New to tennis"
        case .club: "Club player"
        case .pro: "Advanced or pro"
        }
    }

    /// One line of the system prompt that sets the voice.
    public var style: String {
        switch self {
        case .new: "Use plain everyday words. No tennis jargon. Short sentences. Say what to do with the body or the racket."
        case .club: "Use common tennis words such as topspin, slice and sweet spot. Short, friendly sentences."
        case .pro: "Use precise technical words. Be brief and direct. Skip basic explanations."
        }
    }
}

public struct LevelTerm: Equatable, Sendable {
    public let term: String
    public let from: PlayerLevel
    public let plain: String
}

public enum LevelTerms {
    public static let all: [LevelTerm] = [
        LevelTerm(term: "sweet spot", from: .club, plain: "middle of the strings"),
        LevelTerm(term: "topspin", from: .club, plain: "forward spin"),
        LevelTerm(term: "slice", from: .club, plain: "backward spin"),
        LevelTerm(term: "contact point", from: .club, plain: "where you meet the ball"),
        LevelTerm(term: "follow-through", from: .club, plain: "the end of your swing"),
        LevelTerm(term: "racket head speed", from: .club, plain: "how fast the racket moves"),
        LevelTerm(term: "baseline", from: .club, plain: "the back line"),
        LevelTerm(term: "split step", from: .club, plain: "a small hop before the ball arrives"),
        LevelTerm(term: "kinetic chain", from: .pro, plain: "using your whole body"),
        LevelTerm(term: "pronation", from: .pro, plain: "turning your forearm over"),
        LevelTerm(term: "unit turn", from: .pro, plain: "turning your shoulders early"),
        LevelTerm(term: "racket lag", from: .pro, plain: "letting the racket trail your hand"),
        LevelTerm(term: "kick serve", from: .pro, plain: "a serve with a high bounce"),
        LevelTerm(term: "angular velocity", from: .pro, plain: "how fast it turns"),
        LevelTerm(term: "off-centre", from: .pro, plain: "away from the middle"),
    ]
}
