import Foundation
import RacketKit

/// Turns the stores' state into what the watch draws. Pure reading: it changes nothing.
@MainActor
enum WatchSnapshotBuilder {
    static func make(racket: RacketStore, session: SessionStore, match: MatchStore, settings: SettingsStore,
                     coachTip: @autoclosure () -> String? = nil, now: Date = Date()) -> WatchSnapshot {
        var s = WatchSnapshot()
        s.sentAt = now
        s.racketReady = racket.isConnected
        s.mph = settings.speedUnit == .mph
        s.recording = session.isRecording
        s.paused = session.isPaused
        s.elapsedBase = session.elapsed(at: now)
        s.clockRunning = session.isRecording && !session.isPaused
        s.swings = session.liveShots.count
        s.sweetRate = session.sweetSpotRate
        let analysed = session.liveShots.filter { $0.analysed && $0.ballSpeed > 0 }
        s.averageSpeed = analysed.isEmpty ? nil : analysed.map(\.ballSpeed).reduce(0, +) / Double(analysed.count)
        if let last = session.lastShot, last.analysed, last.ballSpeed > 0 {
            let best = analysed.map(\.ballSpeed).max() ?? last.ballSpeed
            s.lastShot = WatchShot(id: last.id, stroke: last.stroke, ballSpeed: last.ballSpeed, isSweet: last.isSweet,
                                   shareOfBest: min(1, last.ballSpeed / best))
        }
        s.match = match.score.map { watchMatch($0, opponent: match.opponent) }
            ?? match.count.map { watchMatch($0, opponent: match.opponent) }
        if let e = session.lastEnded {
            s.summary = WatchSummary(minutes: Int((e.duration / 60).rounded()), swings: e.swings,
                                     topSpeed: e.topBallSpeed, sweetRate: e.sweetRate, tip: coachTip())
            s.summaryId = e.id
        }
        return s
    }

    static func watchMatch(_ t: TennisScore, opponent: String) -> WatchMatch {
        let p = t.pointDisplay
        return WatchMatch(opponent: opponent, pointsMe: p.me, pointsThem: p.them,
                          gamesMe: t.games.me, gamesThem: t.games.them,
                          finishedSets: t.finishedSets.map { [$0.me, $0.them] },
                          iServe: t.server == .me, isOver: t.isOver, iWon: t.winner == .me, canUndo: t.canUndo)
    }

    static func watchMatch(_ c: PointCount, opponent: String) -> WatchMatch {
        WatchMatch(opponent: opponent, pointsMe: "\(c.me)", pointsThem: "\(c.them)", gamesMe: 0, gamesThem: 0,
                   finishedSets: [], iServe: false, isOver: false, iWon: false, canUndo: c.canUndo, counting: true)
    }
}
