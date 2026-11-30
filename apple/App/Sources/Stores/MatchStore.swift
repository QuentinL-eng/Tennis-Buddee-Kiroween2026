import Foundation
import Observation
import RacketKit

/// The score types views read, so views need not import RacketKit (which holds the Bluetooth code).
typealias RacketKitScore = TennisScore
typealias RacketKitCount = PointCount

/// How a match is scored.
enum ScoringMode: String, CaseIterable, Sendable {
    /// 15, 30, 40, games and sets.
    case tennis
    /// Plain numbers counting up, no end.
    case count
}

/// Live match scoring (APP-13). Buttons and racket taps both score: double tap on the face = my point, double
/// tap on the edge = their point (rules in TapScoring). Tennis scoring or a plain count.
@MainActor @Observable
final class MatchStore {
    private(set) var score: TennisScore?
    private(set) var count: PointCount?
    private(set) var opponent = ""
    private(set) var history: [MatchItem] = []
    private(set) var lastEvent: String?
    private(set) var bestOf = 3

    @ObservationIgnored private let persistence: Persistence
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let speech: Speech

    struct MatchItem: Identifiable, Equatable {
        let id: UUID
        let date: Date
        let opponent: String
        let won: Bool
        let sets: String
    }

    init(persistence: Persistence, settings: SettingsStore, speech: Speech) {
        self.persistence = persistence
        self.settings = settings
        self.speech = speech
        reload()
    }

    var isPlaying: Bool { score != nil || count != nil }
    var mode: ScoringMode? { score != nil ? .tennis : count != nil ? .count : nil }
    var canUndo: Bool { score?.canUndo ?? count?.canUndo ?? false }

    func start(opponent: String, bestOf: Int, iServeFirst: Bool = true, mode: ScoringMode = .tennis) {
        let name = opponent.trimmingCharacters(in: .whitespaces)
        self.opponent = name.isEmpty ? "Opponent" : name
        lastEvent = nil
        switch mode {
        case .tennis:
            count = nil
            score = TennisScore(rules: .init(setsToWin: bestOf == 5 ? 3 : bestOf == 1 ? 1 : 2),
                                firstServer: iServeFirst ? .me : .them)
            self.bestOf = bestOf
        case .count:
            score = nil
            count = PointCount()
        }
        announce("Play. Love all.")
    }

    func point(_ side: TennisScore.Side) {
        if var c = count {
            c.point(side)
            count = c
            lastEvent = side == .me ? "Point to you" : "Point to \(opponent)"
            announce(c.call)
            return
        }
        guard var s = score, !s.isOver else { return }
        s.point(side)
        score = s
        lastEvent = side == .me ? "Point to you" : "Point to \(opponent)"
        if let w = s.winner {
            announce(w == .me ? "Game, set and match. You win." : "Game, set and match to \(opponent).")
        } else {
            announce(s.pointCall)
        }
    }

    func undo() {
        if var c = count, c.canUndo {
            c.undo()
            count = c
            lastEvent = "Last point undone"
            announce("Undo. \(c.call)")
            return
        }
        guard var s = score, s.canUndo else { return }
        s.undo()
        score = s
        lastEvent = "Last point undone"
        announce("Undo. \(s.pointCall)")
    }

    /// A racket tap gesture; the rules are in TapScoring. Undo is on the phone and the watch.
    func tap(_ t: RacketTap, at now: Date = Date()) {
        guard isPlaying else { return }
        switch tapRules.judge(t, at: now) {
        case .ignore(let why):
            lastEvent = why
        case .score(let me):
            point(me ? .me : .them)
            tapPointsPlayed = pointsPlayed
        }
    }

    /// Called for every hit the racket reports. A hit right after a tap point takes that point back.
    func noteHit(_ time: HitTime? = nil, at now: Date = Date()) {
        guard tapRules.noteHit(time, at: now), isPlaying, pointsPlayed == tapPointsPlayed else { return }
        undo()
        lastEvent = "Tap point taken back: a hit followed it"
    }

    private var pointsPlayed: Int { score?.pointsPlayed ?? count?.pointsPlayed ?? 0 }

    @ObservationIgnored private var tapRules = TapScoring()
    @ObservationIgnored private var tapPointsPlayed = -1

    /// Ends the match; saves it when at least one point was played.
    func end() {
        if let c = count {
            if c.pointsPlayed > 0 { save(won: c.me > c.them, text: "\(c.me)-\(c.them)", points: c.pointsPlayed) }
        } else if let s = score, s.pointsPlayed > 0 {
            save(won: s.winner == .me, text: setsText(s), points: s.pointsPlayed)
        }
        score = nil
        count = nil
        reload()
    }

    func delete(_ id: UUID) {
        if let m = persistence.matches().first(where: { $0.id == id }) { try? persistence.delete(m) }
        reload()
    }

    func setsText(_ s: TennisScore) -> String {
        var parts = s.finishedSets.map { "\($0.me)-\($0.them)" }
        if !s.isOver && (s.games.me > 0 || s.games.them > 0) { parts.append("\(s.games.me)-\(s.games.them)") }
        return parts.joined(separator: " ")
    }

    private func save(won: Bool, text: String, points: Int) {
        let m = MatchRecord(opponent: opponent, playerId: settings.activePlayerId)
        m.wonByMe = won
        m.setsText = text
        m.pointsPlayed = points
        try? persistence.insert(m)
    }

    private func reload() {
        history = persistence.matches().map {
            MatchItem(id: $0.id, date: $0.playedAt, opponent: $0.opponent, won: $0.wonByMe, sets: $0.setsText)
        }
    }

    private func announce(_ text: String) {
        speech.enabled = settings.speakScore
        speech.say(text)
    }
}
