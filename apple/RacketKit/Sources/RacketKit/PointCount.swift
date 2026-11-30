/// Plain point counting: each point adds one to the winner's number, with no games, sets or end.
/// The other way to keep score next to TennisScore, for drills and casual play.
public struct PointCount: Equatable, Sendable, Codable {
    public private(set) var me = 0
    public private(set) var them = 0
    private var history: [TennisScore.Side] = []

    public init() {}

    public var pointsPlayed: Int { history.count }
    public var canUndo: Bool { !history.isEmpty }
    /// Who is ahead; nil when level.
    public var leader: TennisScore.Side? { me == them ? nil : me > them ? .me : .them }

    public mutating func point(_ side: TennisScore.Side) {
        if side == .me { me += 1 } else { them += 1 }
        history.append(side)
    }

    public mutating func undo() {
        guard let last = history.popLast() else { return }
        if last == .me { me -= 1 } else { them -= 1 }
    }

    /// As spoken, from my side: "3-2", "4 all", "love all".
    public var call: String {
        if me == them { return me == 0 ? "love all" : "\(me) all" }
        return "\(me)-\(them)"
    }
}
