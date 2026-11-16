/// Tennis scoring (APP-13): points, games, sets, deuce and advantage, 7-point tie-break at 6-6.
/// Pure value type; `undo` restores the state before the last point.
public struct TennisScore: Equatable, Sendable, Codable {
    public enum Side: String, Equatable, Sendable, Codable { case me, them }

    public struct Rules: Equatable, Sendable, Codable {
        public var setsToWin: Int
        public var gamesPerSet: Int
        public var tieBreakAt: Int
        public var tieBreakPoints: Int
        public init(setsToWin: Int = 2, gamesPerSet: Int = 6, tieBreakAt: Int = 6, tieBreakPoints: Int = 7) {
            self.setsToWin = setsToWin
            self.gamesPerSet = gamesPerSet
            self.tieBreakAt = tieBreakAt
            self.tieBreakPoints = tieBreakPoints
        }
    }

    struct State: Equatable, Sendable, Codable {
        var points: [Int] = [0, 0]
        var games: [Int] = [0, 0]
        var sets: [[Int]] = []  // finished sets, games per side
        var setsWon: [Int] = [0, 0]
        var winner: Side?
    }

    public let rules: Rules
    private var s = State()
    private var history: [State] = []

    public init(rules: Rules = Rules()) { self.rules = rules }

    public var winner: Side? { s.winner }
    public var isOver: Bool { s.winner != nil }
    public var canUndo: Bool { !history.isEmpty }
    public var games: (me: Int, them: Int) { (s.games[0], s.games[1]) }
    public var setsWon: (me: Int, them: Int) { (s.setsWon[0], s.setsWon[1]) }
    public var finishedSets: [(me: Int, them: Int)] { s.sets.map { ($0[0], $0[1]) } }
    public var pointsPlayed: Int { history.count }
    public var inTieBreak: Bool { s.games[0] == rules.tieBreakAt && s.games[1] == rules.tieBreakAt }

    public mutating func point(_ side: Side) {
        guard s.winner == nil else { return }
        history.append(s)
        let i = side == .me ? 0 : 1, o = 1 - i
        s.points[i] += 1
        let target = inTieBreak ? rules.tieBreakPoints : 4
        if s.points[i] >= target && s.points[i] - s.points[o] >= 2 { winGame(i) }
    }

    public mutating func undo() {
        guard let prev = history.popLast() else { return }
        s = prev
    }

    private mutating func winGame(_ i: Int) {
        let o = 1 - i
        let wasTieBreak = inTieBreak
        s.points = [0, 0]
        s.games[i] += 1
        let g = s.games[i], og = s.games[o]
        if wasTieBreak || (g >= rules.gamesPerSet && g - og >= 2) {
            s.sets.append(s.games)
            s.setsWon[i] += 1
            s.games = [0, 0]
            if s.setsWon[i] == rules.setsToWin { s.winner = i == 0 ? .me : .them }
        }
    }

    /// Point score as spoken, from my side: "love", "15", "30", "40", "deuce", "advantage me"/"advantage them";
    /// tie-break points are plain counts.
    public var pointCall: String {
        let a = s.points[0], b = s.points[1]
        if inTieBreak { return "\(a)-\(b)" }
        if a >= 3 && b >= 3 {
            if a == b { return "deuce" }
            return a > b ? "advantage me" : "advantage them"
        }
        let names = ["love", "15", "30", "40"]
        if a == b { return a == 0 ? "love all" : "\(names[a]) all" }
        return "\(names[min(a, 3)])-\(names[min(b, 3)])"
    }

    /// Short display of the point score, e.g. ("30", "15") or ("AD", "40").
    public var pointDisplay: (me: String, them: String) {
        let a = s.points[0], b = s.points[1]
        if inTieBreak { return ("\(a)", "\(b)") }
        if a >= 3 && b >= 3 {
            if a == b { return ("40", "40") }
            return a > b ? ("AD", "40") : ("40", "AD")
        }
        let names = ["0", "15", "30", "40"]
        return (names[min(a, 3)], names[min(b, 3)])
    }
}
