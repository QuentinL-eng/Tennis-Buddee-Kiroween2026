import Foundation

/// A tap gesture from the racket, in app terms (views need not import RacketKit).
struct RacketTap: Equatable {
    enum Side: Equatable { case face, edge, unknown }
    /// 1 single, 2 double, 3 triple.
    let count: Int
    /// face = the wide side (strings), edge = the short side, 90 deg away.
    let side: Side
    /// Racket clock, ms since boot.
    let uptimeMs: UInt32?
}

/// When a ball hit happened, on whichever clock the racket stamped it with.
enum HitTime: Equatable {
    case uptimeMs(UInt32)
    case wallClock(Date)
}

/// The racket-tap scoring rules (display rules, all assumed until tuned on court):
/// - double tap on the face (wide side) = my point, double tap on the edge (short side) = their point;
///   any other gesture or an unclear side does nothing;
/// - a tap soon after a hit does not score (the rally is still on);
/// - a tap that is followed by a hit within `holdBeforeHit` was part of play: it is taken back, even after
///   it scored, because the hit reaches the phone later than the tap;
/// - one gesture never scores twice.
struct TapScoring {
    enum Verdict: Equatable {
        case score(me: Bool)
        case ignore(String)
    }

    /// Seconds after a hit when taps do not score. The racket has its own 2.5 s hold (RK_TAP_RALLY_HOLD_MS);
    /// this one also covers hits it reports late. Assumed.
    static let holdAfterHit: TimeInterval = 4
    /// A tap this soon before a hit is taken back (Quentin's rule: 3 s).
    static let holdBeforeHit: TimeInterval = 3
    /// Seconds after a tap scored when another tap does not score. Assumed.
    static let holdAfterScore: TimeInterval = 3

    private(set) var lastHitAt: Date?
    private(set) var lastScoreAt: Date?
    /// The tap that scored last, until it is too old to be taken back.
    private(set) var lastScored: (at: Date, uptimeMs: UInt32?)?

    mutating func judge(_ tap: RacketTap, at now: Date) -> Verdict {
        guard tap.count == 2 else { return .ignore("Tap ignored: use a double tap") }
        guard tap.side != .unknown else { return .ignore("Tap ignored: side not clear") }
        if let hit = lastHitAt, now.timeIntervalSince(hit) < Self.holdAfterHit {
            return .ignore("Tap ignored: too soon after a hit")
        }
        if let s = lastScoreAt, now.timeIntervalSince(s) < Self.holdAfterScore {
            return .ignore("Tap ignored: point just scored")
        }
        lastScoreAt = now
        lastScored = (now, tap.uptimeMs)
        return .score(me: tap.side == .face)
    }

    /// Records a hit. True when it shows the last scored tap was part of play and must be taken back.
    mutating func noteHit(_ hit: HitTime?, at now: Date) -> Bool {
        lastHitAt = now
        guard let tap = lastScored else { return false }
        let gap: TimeInterval?
        switch hit {
        case .uptimeMs(let ms)?:
            gap = tap.uptimeMs.map { (Double(ms) - Double($0)) / 1000 }
        case .wallClock(let d)?:
            gap = d.timeIntervalSince(tap.at)
        case nil:
            gap = nil
        }
        guard let g = gap, g >= -0.5, g < Self.holdBeforeHit else {
            // too old to matter any more
            if now.timeIntervalSince(tap.at) > Self.holdBeforeHit + 30 { lastScored = nil }
            return false
        }
        lastScored = nil
        return true
    }
}
