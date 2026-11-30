import AgentTools

/// What the racket measured about one shot, in the units the compare reports (CV-4).
public struct ShotSample: Equatable, Sendable {
    public var swingSpeed: Double  // m/s
    public var swingPath: Double  // degrees, plus = low to high
    public var faceAngle: Double  // degrees, plus = open
    public var ballSpin: Double  // rpm
    public var ballSpeed: Double  // m/s
    public var along: Double  // m from the sweet spot, plus toward the tip
    public var across: Double  // m from the sweet spot

    public init(swingSpeed: Double, swingPath: Double, faceAngle: Double, ballSpin: Double, ballSpeed: Double, along: Double, across: Double) {
        self.swingSpeed = swingSpeed
        self.swingPath = swingPath
        self.faceAngle = faceAngle
        self.ballSpin = ballSpin
        self.ballSpeed = ballSpeed
        self.along = along
        self.across = across
    }

    func value(_ q: GapQuantity) -> Double {
        switch q {
        case .swingSpeed: swingSpeed
        case .swingPath: swingPath
        case .faceAngle: faceAngle
        case .ballSpin: ballSpin
        }
    }

    func rank(_ m: TipMetric) -> Double {
        switch m {
        case .alongAbs: abs(along)
        case .acrossAbs: abs(across)
        case .distance: (along * along + across * across).squareRoot()
        case .spin: ballSpin
        case .ballSpeed: ballSpeed
        }
    }
}

/// One measured difference: mean of the best fifth of shots minus mean of the worst fifth, in the quantity's unit.
public struct Gap: Equatable, Sendable {
    public let quantity: GapQuantity
    public let delta: Double
    public init(_ quantity: GapQuantity, _ delta: Double) {
        self.quantity = quantity
        self.delta = delta
    }
}

/// CV-4: the player's best shots against the worst, on the tip's metric. Only the numbers are made here; whether a gap is
/// big enough to mention (CV-5) is decided where it is worded, against each quantity's noise floor.
public enum BestWorst {
    /// Gaps for every quantity, or nil when there are fewer than `CompareConfig.minShots` shots.
    public static func gaps(_ shots: [ShotSample], metric: TipMetric) -> [Gap]? {
        guard shots.count >= CompareConfig.minShots else { return nil }
        let k = max(1, Int(Double(shots.count) * CompareConfig.fraction))
        // best first; ties keep the order the shots came in, so the answer never changes between runs
        let order = shots.indices.sorted { a, b in
            let (ra, rb) = (shots[a].rank(metric), shots[b].rank(metric))
            if ra != rb { return metric.lowerIsBetter ? ra < rb : ra > rb }
            return a < b
        }
        let best = order.prefix(k).map { shots[$0] }, worst = order.suffix(k).map { shots[$0] }
        // a quantity is never compared with itself: shots ranked by spin do not "explain" spin
        let own: GapQuantity? = metric == .spin ? .ballSpin : nil
        return GapQuantity.allCases.filter { $0 != own }.map { q in
            Gap(q, mean(best.map { $0.value(q) }) - mean(worst.map { $0.value(q) }))
        }
    }

    static func mean(_ v: [Double]) -> Double { v.reduce(0, +) / Double(v.count) }
}
