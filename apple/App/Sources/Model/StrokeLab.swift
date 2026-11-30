import Foundation

/// The Insights "stroke lab" numbers, computed in code from stored shots (APP-15, principle 9: the coach only
/// ever reads these, it never makes a number).
struct StrokeLab: Equatable {
    enum Filter: Int, CaseIterable, Hashable {
        case all = -1, forehand = 0, backhand = 1, serve = 2, volley = 3

        var label: String {
            switch self {
            case .all: "All"
            case .forehand: "Forehand"
            case .backhand: "Backhand"
            case .serve: "Serve"
            case .volley: "Volley"
            }
        }

        /// "your backhand", "your shots".
        var subject: String { self == .all ? "your shots" : "your \(label.lowercased())" }
    }

    struct Shot: Equatable {
        let date: Date
        let session: UUID
        let indexInSession: Int
        let stroke: Int
        let spin: Int
        let ballSpeed: Double  // m/s
        let ballSpin: Double  // rad/s
        let swingSpeed: Double  // m/s
        let along: Double  // m from the sweet spot, + toward the tip
        let across: Double  // m, + left
        let isSweet: Bool?
        /// Degrees, plus = open. For the coach's best-vs-worst compare.
        var faceAngle = 0.0
        /// Degrees, plus = low to high.
        var swingPath = 0.0
    }

    struct CurvePoint: Equatable, Identifiable {
        var id: Int { shot }
        let shot: Int
        let swingSpeed: Double
    }

    var filter: Filter = .all
    var days = 30
    var shotCount = 0
    var hits: [HitSpotView.Hit] = []
    var sweetRate: Double?
    var averageAlong: Double?
    var averageAcross: Double?
    var averageBall: Double?
    var ballChange: Double?
    var averageSpinRpm: Double?
    var spinChangeRpm: Double?
    var mostSpin: (name: String, share: Double)?
    /// Share of shots typed flat (0...1), for the coach's tips.
    var flatShare: Double?
    /// Standard deviation of ball speed over its mean (0...), for the coach's tips.
    var ballSpread: Double?
    var curve: [CurvePoint] = []
    var drop: (afterShot: Int, fraction: Double)?

    static func == (a: StrokeLab, b: StrokeLab) -> Bool {
        a.filter == b.filter && a.shotCount == b.shotCount && a.hits == b.hits && a.curve == b.curve
    }

    // Rules for the summary and tips (display rules, not measurements).
    /// Curve points are means over this many consecutive shots of a session.
    static let bucket = 10
    /// A session needs this many shots before the fade check is meaningful.
    static let minShotsForFade = 30
    /// Fade reported when later swings are at least this much slower than earlier ones.
    static let fadeFraction = 0.05

    static let spinNames = ["Topspin", "Flat", "Slice"]
    static let rpmPerRadS = 60 / (2 * Double.pi)

    /// The shots the lab reads for a stroke: the last `days` days.
    static func recentShots(_ all: [Shot], filter: Filter, now: Date, days: Int = 30) -> [Shot] {
        let from = now.addingTimeInterval(-Double(days) * 86_400)
        return all.filter { (filter == .all || $0.stroke == filter.rawValue) && $0.date >= from }
    }

    static func compute(_ all: [Shot], filter: Filter, now: Date, days: Int = 30, speedUnit: SpeedUnit) -> StrokeLab {
        var lab = StrokeLab(filter: filter, days: days)
        let from = now.addingTimeInterval(-Double(days) * 86_400), before = from.addingTimeInterval(-Double(days) * 86_400)
        let pick = all.filter { filter == .all || $0.stroke == filter.rawValue }
        let recent = pick.filter { $0.date >= from }, earlier = pick.filter { $0.date >= before && $0.date < from }
        lab.shotCount = recent.count
        guard !recent.isEmpty else { return lab }

        lab.hits = recent.map { HitSpotView.Hit(along: $0.along, across: $0.across) }
        lab.averageAlong = mean(recent.map(\.along))
        lab.averageAcross = mean(recent.map(\.across))
        let judged = recent.compactMap(\.isSweet)
        lab.sweetRate = judged.isEmpty ? nil : Double(judged.filter { $0 }.count) / Double(judged.count)
        lab.averageBall = mean(recent.map(\.ballSpeed))
        if let a = lab.averageBall, let b = mean(earlier.map(\.ballSpeed)) { lab.ballChange = a - b }
        lab.averageSpinRpm = mean(recent.map(\.ballSpin)).map { $0 * rpmPerRadS }
        if let a = lab.averageSpinRpm, let b = mean(earlier.map(\.ballSpin)) { lab.spinChangeRpm = a - b * rpmPerRadS }
        let counts = Dictionary(grouping: recent.filter { $0.spin < spinNames.count }, by: \.spin).mapValues(\.count)
        if let top = counts.max(by: { $0.value < $1.value }) {
            lab.mostSpin = (spinNames[top.key], Double(top.value) / Double(recent.count))
        }
        lab.flatShare = Double(counts[1] ?? 0) / Double(recent.count)
        if let m = lab.averageBall, m > 0, recent.count > 1 {
            let variance = recent.map { ($0.ballSpeed - m) * ($0.ballSpeed - m) }.reduce(0, +) / Double(recent.count)
            lab.ballSpread = variance.squareRoot() / m
        }

        // swing speed by shot number in a session, averaged over sessions
        let buckets = Dictionary(grouping: recent, by: { $0.indexInSession / bucket })
        lab.curve = buckets.keys.sorted().compactMap { k in
            mean(buckets[k]!.map(\.swingSpeed)).map { CurvePoint(shot: k * bucket + 1, swingSpeed: $0) }
        }
        lab.drop = fade(lab.curve, maxIndex: recent.map(\.indexInSession).max() ?? 0)
        return lab
    }

    /// The first curve point after which the rest of the session is clearly slower than before it.
    static func fade(_ curve: [CurvePoint], maxIndex: Int) -> (afterShot: Int, fraction: Double)? {
        guard maxIndex + 1 >= minShotsForFade, curve.count >= 3 else { return nil }
        var best: (Int, Double)?
        for split in 1..<curve.count {
            guard let a = mean(curve[..<split].map(\.swingSpeed)), let b = mean(curve[split...].map(\.swingSpeed)),
                  a > 0 else { continue }
            let f = (a - b) / a
            if f >= fadeFraction, f > (best?.1 ?? 0) { best = (curve[split].shot - 1, f) }
        }
        return best
    }

    static func mean(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }
}
