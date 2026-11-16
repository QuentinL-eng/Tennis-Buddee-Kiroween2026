import Foundation
import Observation
import RacketKit

/// The score type views read, so views need not import RacketKit (which holds the Bluetooth code).
typealias RacketKitScore = TennisScore

/// Live match scoring (APP-13). Buttons and racket taps both score: single tap = my point, double tap = their
/// point, triple tap = undo. The spoken call comes from TennisScore.
@MainActor @Observable
final class MatchStore {
    private(set) var score: TennisScore?
    private(set) var opponent = ""
    private(set) var history: [MatchItem] = []
    private(set) var lastEvent: String?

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

    var isPlaying: Bool { score != nil }

    func start(opponent: String, bestOf: Int) {
        let name = opponent.trimmingCharacters(in: .whitespaces)
        self.opponent = name.isEmpty ? "Opponent" : name
        score = TennisScore(rules: .init(setsToWin: bestOf == 5 ? 3 : bestOf == 1 ? 1 : 2))
        lastEvent = nil
        announce("Play. Love all.")
    }

    func point(_ side: TennisScore.Side) {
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
        guard var s = score, s.canUndo else { return }
        s.undo()
        score = s
        lastEvent = "Last point undone"
        announce("Undo. \(s.pointCall)")
    }

    /// A racket tap gesture (1, 2 or 3 taps).
    func tap(_ count: Int) {
        guard isPlaying else { return }
        switch count {
        case 1: point(.me)
        case 2: point(.them)
        default: undo()
        }
    }

    /// Ends the match; saves it when at least one point was played.
    func end() {
        guard let s = score else { return }
        if s.pointsPlayed > 0 {
            let m = MatchRecord(opponent: opponent, playerId: settings.activePlayerId)
            m.wonByMe = s.winner == .me
            m.setsText = setsText(s)
            m.pointsPlayed = s.pointsPlayed
            try? persistence.insert(m)
        }
        score = nil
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
