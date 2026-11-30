// GENERATED, DO NOT EDIT. Source: agent/tips/*.yaml
// tips sha256 b0b0faf8036aa33e8b0b729b09c9ceccb00f0b482a8440ccd570bf20d3a3cb20
// Regenerate with `make agent-tools`.

public enum TipStat: String, CaseIterable, Sendable {
    case shots = "shots"
    case sweetPct = "sweet_pct"
    case alongSignedCm = "along_signed_cm"
    case acrossAbsCm = "across_abs_cm"
    case spinRpm = "spin_rpm"
    case flatPct = "flat_pct"
    case fadePct = "fade_pct"
    case ballChangePct = "ball_change_pct"
    case spreadPct = "spread_pct"

    /// Which way is better: "higher", "lower", or "nearer" (closer to the goal), for the progress line.
    public var better: String {
        switch self {
        case .shots: "higher"
        case .sweetPct: "higher"
        case .alongSignedCm: "nearer"
        case .acrossAbsCm: "lower"
        case .spinRpm: "higher"
        case .flatPct: "lower"
        case .fadePct: "lower"
        case .ballChangePct: "higher"
        case .spreadPct: "lower"
        }
    }

    /// The size of one clear step in this stat; the gap score counts in these (CV-1). 0 when not scored.
    public var scale: Double {
        switch self {
        case .shots: 0.0
        case .sweetPct: 10.0
        case .alongSignedCm: 1.0
        case .acrossAbsCm: 1.0
        case .spinRpm: 200.0
        case .flatPct: 10.0
        case .fadePct: 3.0
        case .ballChangePct: 3.0
        case .spreadPct: 5.0
        }
    }

    public var unit: String {
        switch self {
        case .shots: "count"
        case .sweetPct: "percent"
        case .alongSignedCm: "cm"
        case .acrossAbsCm: "cm"
        case .spinRpm: "rpm"
        case .flatPct: "percent"
        case .fadePct: "percent"
        case .ballChangePct: "percent"
        case .spreadPct: "percent"
        }
    }
}

public enum TipOp: String, Sendable {
    case less = "<"
    case lessOrEqual = "<="
    case greater = ">"
    case greaterOrEqual = ">="
}

public enum TipKind: String, Sendable { case issue, praise }

public enum TipMetric: String, Sendable {
    case alongAbs = "along_abs"
    case acrossAbs = "across_abs"
    case distance = "distance"
    case spin = "spin"
    case ballSpeed = "ball_speed"

    /// True when a smaller value is the better shot.
    public var lowerIsBetter: Bool {
        switch self {
        case .alongAbs: true
        case .acrossAbs: true
        case .distance: true
        case .spin: false
        case .ballSpeed: false
        }
    }
}

/// A quantity the best-vs-worst compare may report (CV-4). A gap under `floor` is noise (CV-5).
public enum GapQuantity: String, CaseIterable, Sendable {
    case swingSpeed = "swing_speed"
    case swingPath = "swing_path"
    case faceAngle = "face_angle"
    case ballSpin = "ball_spin"

    public var floor: Double {
        switch self {
        case .swingSpeed: 1.5
        case .swingPath: 4.0
        case .faceAngle: 4.0
        case .ballSpin: 250.0
        }
    }

    public var label: String {
        switch self {
        case .swingSpeed: "swing speed"
        case .swingPath: "swing path"
        case .faceAngle: "racket face angle"
        case .ballSpin: "spin on the ball"
        }
    }

    public var up: String {
        switch self {
        case .swingSpeed: "faster"
        case .swingPath: "steeper from low to high"
        case .faceAngle: "more open"
        case .ballSpin: "higher"
        }
    }

    public var down: String {
        switch self {
        case .swingSpeed: "slower"
        case .swingPath: "flatter"
        case .faceAngle: "more closed"
        case .ballSpin: "lower"
        }
    }
}

public enum CompareConfig {
    public static let minShots = 30
    public static let fraction = 0.2
    public static let maxReported = 2
}

public struct TipRule: Equatable, Sendable {
    public let stat: TipStat
    public let op: TipOp
    public let value: Double
}

/// The exact change a tip asks for (CV-2). Goal values are `assumed` until fitted (CV-3).
public struct TipTarget: Equatable, Sendable {
    public let stat: TipStat
    public let goal: Double
    public let cueNew: String
    public let cueClub: String
    public let cuePro: String
    public let nounNew: String
    public let nounClub: String
    public let nounPro: String

    public func cue(_ level: PlayerLevel) -> String {
        switch level { case .new: cueNew; case .club: cueClub; case .pro: cuePro }
    }

    /// What the target measures, in words for the level (for the progress line).
    public func noun(_ level: PlayerLevel) -> String {
        switch level { case .new: nounNew; case .club: nounClub; case .pro: nounPro }
    }
}

public struct TipMeasure: Equatable, Sendable {
    public let metric: TipMetric
    public let best: String
    public let worst: String
}

/// Coached steps: a body or footwork change, a feel cue and a check (CV-6).
public struct CoachedSteps: Equatable, Sendable {
    public let change: String
    public let feel: String
    public let check: String
}

/// One vetted piece of advice (CQ-4). `reviewedBy` is nil until a person signs it (CQ-6).
public struct Tip: Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let strokes: [ToolStroke]
    public let kind: TipKind
    public let priority: Int
    public let when: [TipRule]
    public let cause: String
    public let fix: String
    public let cueNew: String
    public let cueClub: String
    public let cuePro: String
    public let target: TipTarget?
    public let measure: TipMeasure?
    public let stepsNew: CoachedSteps
    public let stepsClub: CoachedSteps
    public let stepsPro: CoachedSteps
    public let drillFocus: ToolFocus
    public let provenance: String
    public let reviewedBy: String?
    public let reviewedOn: String?

    /// The advice for a player level, with `{placeholders}` still in it.
    public func cue(_ level: PlayerLevel) -> String {
        switch level { case .new: cueNew; case .club: cueClub; case .pro: cuePro }
    }

    public func steps(_ level: PlayerLevel) -> CoachedSteps {
        switch level { case .new: stepsNew; case .club: stepsClub; case .pro: stepsPro }
    }
}

public enum TipLibrary {
    public static let minShots = 20
    public static let maxTips = 2
    /// A "near the middle" drill counts a hit within this many cm of the sweet spot (CV-9, assumed).
    public static let nearMiddleCm = 2.0
    /// Every tip, highest priority first.
    public static let all: [Tip] = [
        Tip(
            id: "tip.hits_toward_throat", title: "Hits land toward the throat", strokes: [.all, .forehand, .backhand, .volley], kind: .issue,
            priority: 10, when: [TipRule(stat: .alongSignedCm, op: .lessOrEqual, value: -1.5)],
            cause: "The ball is too close to the body or the player is jammed, so contact moves toward the throat.", fix: "Give the ball more room: step back or away from it and extend the arm to meet it.",
            cueNew: "Your shots hit {along_cm} too far toward the handle. Give yourself more room and step a little back from the ball.",
            cueClub: "Contact is {along_cm} toward the throat. You are getting jammed, so create more space between you and the ball.",
            cuePro: "Contact averages {along_cm} toward the throat. Spacing is too tight, open the distance and extend through contact.",
            target: TipTarget(stat: .alongSignedCm, goal: -0.5, cueNew: "Aim to move your hits {target_change} closer to the middle of the strings.", cueClub: "Target: bring your contact {target_change} closer to the middle.", cuePro: "Target: cut the contact offset by {target_change}.", nounNew: "how far your hits are from the middle", nounClub: "your contact offset", nounPro: "the contact offset"),
            measure: TipMeasure(metric: .alongAbs, best: "shots near the middle", worst: "shots far from the middle"),
            stepsNew: CoachedSteps(change: "Stay a little further from the ball and let it come to you before you swing.", feel: "Your arm should have room to swing out and not feel cramped.", check: "Watch your hit spot on your next shots. It should move toward the middle."),
            stepsClub: CoachedSteps(change: "Give the ball more room: take a small step back or away, and meet it with your arm a little more extended.", feel: "The racket should swing freely past your body, not feel squeezed.", check: "Watch your hit spot on your next shots. It should move toward the middle."),
            stepsPro: CoachedSteps(change: "Adjust spacing earlier with a split step and small steps so the arm has room to extend through contact.", feel: "Contact should sit out in front with comfortable extension.", check: "Track the contact offset on your next shots. It should leave the throat side and move toward the sweet spot."),
            drillFocus: .contactHeight, provenance: "assumed",
            reviewedBy: nil, reviewedOn: nil),
        Tip(
            id: "tip.hits_toward_tip", title: "Hits land toward the tip", strokes: [.all, .forehand, .backhand, .volley], kind: .issue,
            priority: 10, when: [TipRule(stat: .alongSignedCm, op: .greaterOrEqual, value: 1.5)],
            cause: "The ball meets the racket too far from the body or the player is late, so the arm reaches and contact moves toward the tip.", fix: "Move the feet so the ball arrives closer to the body and start the racket back earlier.",
            cueNew: "Your shots hit {along_cm} too far toward the top of the racket. Take a small step so the ball comes closer to you before you swing.",
            cueClub: "Contact is {along_cm} toward the tip. Get your feet set earlier so the ball comes closer to your body.",
            cuePro: "Contact averages {along_cm} toward the tip. Check spacing and preparation, you are likely reaching.",
            target: TipTarget(stat: .alongSignedCm, goal: 0.5, cueNew: "Aim to move your hits {target_change} closer to the middle of the strings.", cueClub: "Target: bring your contact {target_change} closer to the middle.", cuePro: "Target: cut the contact offset by {target_change}.", nounNew: "how far your hits are from the middle", nounClub: "your contact offset", nounPro: "the contact offset"),
            measure: TipMeasure(metric: .alongAbs, best: "shots near the middle", worst: "shots far from the middle"),
            stepsNew: CoachedSteps(change: "Move your feet toward the ball so you do not stretch your arm to reach it.", feel: "Your arm should feel bent and relaxed when you hit.", check: "Watch your hit spot on your next shots. It should move toward the middle."),
            stepsClub: CoachedSteps(change: "Get your feet set earlier and step toward the ball so contact comes closer to your body.", feel: "At contact your elbow should stay soft and slightly bent, not stretched.", check: "Watch your hit spot on your next shots. It should move toward the middle."),
            stepsPro: CoachedSteps(change: "Start the unit turn earlier and use small adjustment steps so contact is not at full reach.", feel: "Contact should feel just in front of the body with the arm still bent.", check: "Track the along-racket offset on your next shots. It should converge on the sweet spot."),
            drillFocus: .contactHeight, provenance: "assumed",
            reviewedBy: nil, reviewedOn: nil),
        Tip(
            id: "tip.low_sweet_rate", title: "Few hits in the middle", strokes: [.all, .forehand, .backhand, .volley], kind: .issue,
            priority: 9, when: [TipRule(stat: .sweetPct, op: .less, value: 50.0)],
            cause: "Fewer than half the shots meet the middle of the strings, usually from rushing or swinging too big.", fix: "Use shorter, slower swings to find the middle, then add speed.",
            cueNew: "Only {sweet_pct} of your shots hit the middle of the strings. Swing slower and watch the ball until you hit it.",
            cueClub: "Only {sweet_pct} of your shots reach the sweet spot. Slow the swing down and groove contact first, then add speed.",
            cuePro: "Sweet-spot rate is {sweet_pct}. Reduce swing speed until contact is centred, then rebuild pace.",
            target: TipTarget(stat: .sweetPct, goal: 60.0, cueNew: "Aim for {target_goal} of your shots in the middle of the strings.", cueClub: "Target: reach {target_goal} sweet-spot hits.", cuePro: "Target: raise the sweet-spot rate to {target_goal}.", nounNew: "the share of shots in the middle of the strings", nounClub: "your sweet-spot rate", nounPro: "the sweet-spot rate"),
            measure: TipMeasure(metric: .distance, best: "shots near the middle", worst: "shots far from the middle"),
            stepsNew: CoachedSteps(change: "Swing slower and smoother. Keep your eyes on the ball until you hit it.", feel: "A smooth swing should feel easy and not hurried.", check: "Your middle-of-the-strings rate in the app should rise over your next shots."),
            stepsClub: CoachedSteps(change: "Slow your swing down and groove contact first. Add speed only when the middle feels easy.", feel: "Contact in the middle of the strings should feel solid and quiet in your hand.", check: "Your sweet-spot rate in the app should rise over your next shots."),
            stepsPro: CoachedSteps(change: "Reduce swing speed until contact is centred, then rebuild pace in small increments.", feel: "Centred contact should feel dead and vibration-free.", check: "Watch the sweet-spot rate over the next shots as you add pace back."),
            drillFocus: .sweetSpot, provenance: "assumed",
            reviewedBy: nil, reviewedOn: nil),
        Tip(
            id: "tip.serve_off_middle", title: "Serves miss the middle", strokes: [.serve], kind: .issue,
            priority: 9, when: [TipRule(stat: .sweetPct, op: .less, value: 50.0)],
            cause: "A serve toss that drifts changes where the racket meets the ball.", fix: "Make the toss the same every time: straight up and slightly in front.",
            cueNew: "Only {sweet_pct} of your serves hit the middle of the strings. Throw the ball up the same way every time.",
            cueClub: "Only {sweet_pct} of your serves reach the sweet spot. Make the toss repeatable, same height and same place.",
            cuePro: "Serve sweet-spot rate is {sweet_pct}. Tighten toss consistency in height and placement.",
            target: TipTarget(stat: .sweetPct, goal: 60.0, cueNew: "Aim for {target_goal} of your serves in the middle of the strings.", cueClub: "Target: reach {target_goal} sweet-spot serves.", cuePro: "Target: raise the serve sweet-spot rate to {target_goal}.", nounNew: "the share of serves in the middle of the strings", nounClub: "your serve sweet-spot rate", nounPro: "the serve sweet-spot rate"),
            measure: TipMeasure(metric: .distance, best: "serves near the middle", worst: "serves far from the middle"),
            stepsNew: CoachedSteps(change: "Toss the ball to the same height and the same place every time, a little in front of you.", feel: "The ball should hang for a moment at the top, right where you can reach it.", check: "Your serves in the middle of the strings should go up over your next serves."),
            stepsClub: CoachedSteps(change: "Practise the toss alone: let the ball drop without hitting it. It should land in the same spot, a little in front.", feel: "Release the ball with a soft open hand and no flick.", check: "Your serve sweet-spot rate in the app should rise over your next serves."),
            stepsPro: CoachedSteps(change: "Standardise the toss release and height. Check the toss landing zone without swinging.", feel: "The toss should feel identical every time.", check: "Track the serve sweet-spot rate over your next serves."),
            drillFocus: .serve, provenance: "assumed",
            reviewedBy: nil, reviewedOn: nil),
        Tip(
            id: "tip.hits_off_side", title: "Hits drift to one side", strokes: [.all, .forehand, .backhand, .volley], kind: .issue,
            priority: 8, when: [TipRule(stat: .acrossAbsCm, op: .greaterOrEqual, value: 1.5)],
            cause: "Contact drifts to one side of the strings, often from an unsteady racket face or looking away from the ball too early.", fix: "Keep the head still, watch the ball until contact and keep the swing path steady.",
            cueNew: "On average you hit {across_cm} {across_dir} on the strings. Keep your eyes on the ball right up to the hit.",
            cueClub: "Contact averages {across_cm} {across_dir}. Watch the ball to contact and keep the racket face steady.",
            cuePro: "Lateral contact offset is {across_cm}, {across_dir}. Check face stability and head position through contact.",
            target: TipTarget(stat: .acrossAbsCm, goal: 0.5, cueNew: "Aim to bring your hits {target_change} closer to the middle line of the strings.", cueClub: "Target: bring contact {target_change} closer to the centre line.", cuePro: "Target: cut the lateral offset by {target_change}.", nounNew: "how far your hits are from the middle line", nounClub: "your side offset", nounPro: "the lateral offset"),
            measure: TipMeasure(metric: .acrossAbs, best: "shots near the centre line", worst: "shots far from the centre line"),
            stepsNew: CoachedSteps(change: "Keep your head still and look at the ball until you hit it.", feel: "Your eyes should stay on the hitting spot for a moment after the ball is gone.", check: "Watch your hit spot on your next shots. It should move toward the middle line."),
            stepsClub: CoachedSteps(change: "Keep your head still, watch the ball into the strings and keep your wrist firm at contact.", feel: "The racket face should feel steady and square when you hit.", check: "Watch your hit spot on your next shots. It should move toward the centre line."),
            stepsPro: CoachedSteps(change: "Hold head position through contact and keep the face stable. Avoid opening the shoulders early.", feel: "The face should feel quiet and square at impact.", check: "Track the lateral offset on your next shots. It should shrink."),
            drillFocus: .sweetSpot, provenance: "assumed",
            reviewedBy: nil, reviewedOn: nil),
        Tip(
            id: "tip.late_fade", title: "Swing slows late in a session", strokes: [.all, .forehand, .backhand, .serve, .volley], kind: .issue,
            priority: 7, when: [TipRule(stat: .fadePct, op: .greaterOrEqual, value: 5.0)],
            cause: "Swing speed falls late in a session, usually from tiredness.", fix: "Play shorter sets with more rest, and build leg strength and endurance.",
            cueNew: "Your swing gets {fade_pct} slower after shot {fade_after_shot}. Take a short rest every so often.",
            cueClub: "Swing speed drops {fade_pct} after shot {fade_after_shot}. Play shorter sets with rest in between.",
            cuePro: "Swing speed falls {fade_pct} after shot {fade_after_shot}. Shorten sets and add leg endurance work.",
            target: TipTarget(stat: .fadePct, goal: 3.0, cueNew: "Aim to keep your swing speed within {target_goal} of where it started.", cueClub: "Target: keep the late drop under {target_goal}.", cuePro: "Target: hold late-session drop under {target_goal}.", nounNew: "how much your swing slows late", nounClub: "your late-session fade", nounPro: "the late-session drop"),
            measure: nil,
            stepsNew: CoachedSteps(change: "Play shorter sets and rest between them. Stop a set when your swing feels slow.", feel: "Your last hits in a set should feel as fast as the first.", check: "The swing speed line in Insights should stay level through the session."),
            stepsClub: CoachedSteps(change: "Play shorter sets with full rest in between, and stop a set when your swing speed drops.", feel: "Late in a set your legs should still feel springy.", check: "The swing speed line in Insights should stay level through a session."),
            stepsPro: CoachedSteps(change: "Cap set length before the drop begins and add leg endurance work away from the court.", feel: "Footwork should stay active late in the set.", check: "Track the late-session drop across sessions. It should shrink."),
            drillFocus: .lateFade, provenance: "assumed",
            reviewedBy: nil, reviewedOn: nil),
        Tip(
            id: "tip.low_spin", title: "Little spin on the ball", strokes: [.forehand, .backhand], kind: .issue,
            priority: 6, when: [TipRule(stat: .spinRpm, op: .less, value: 1000.0)],
            cause: "The racket moves mostly forward through the ball instead of low to high, so little spin is made.", fix: "Swing from low to high and brush up the back of the ball with a relaxed wrist.",
            cueNew: "Your shots have little spin, about {spin_rpm}. Swing from low to high, like brushing up the back of the ball.",
            cueClub: "Average spin is {spin_rpm}. Brush up the back of the ball with a low-to-high swing for more topspin.",
            cuePro: "Mean spin is {spin_rpm}. Steepen the swing path from low to high and let the racket release through contact.",
            target: TipTarget(stat: .spinRpm, goal: 1200.0, cueNew: "Aim for about {target_goal} of spin on the ball.", cueClub: "Target: raise your average spin to {target_goal}.", cuePro: "Target: lift mean spin to {target_goal}.", nounNew: "the spin on your shots", nounClub: "your average spin", nounPro: "mean spin"),
            measure: TipMeasure(metric: .spin, best: "shots with the most spin", worst: "shots with the least spin"),
            stepsNew: CoachedSteps(change: "Start with the racket low and swing up to finish high, brushing up the back of the ball.", feel: "It should feel like brushing the ball upward and not pushing it forward.", check: "The spin number in the app should climb over your next shots."),
            stepsClub: CoachedSteps(change: "Drop the racket head below the ball, then swing up and across, finishing high over your shoulder.", feel: "You should feel the strings brush up the back of the ball.", check: "Your average spin in the app should climb over your next shots."),
            stepsPro: CoachedSteps(change: "Increase the low-to-high path and let the racket release freely. Keep the wrist relaxed.", feel: "The head should accelerate upward through contact.", check: "Track mean spin and swing path on your next shots."),
            drillFocus: .topspin, provenance: "assumed",
            reviewedBy: nil, reviewedOn: nil),
        Tip(
            id: "tip.speed_down", title: "Ball speed is down", strokes: [.all, .forehand, .backhand, .serve, .volley], kind: .issue,
            priority: 6, when: [TipRule(stat: .ballChangePct, op: .lessOrEqual, value: -5.0)],
            cause: "Ball speed is lower than the period before, which can come from tiredness, a tight grip or swinging with the arm only.", fix: "Relax the grip and use the legs and body turn.",
            cueNew: "Your ball speed is down {ball_change} from before. Relax your hand and use your legs and body, not just your arm.",
            cueClub: "Ball speed is down {ball_change} from the period before. Loosen your grip and use your legs and hips.",
            cuePro: "Ball speed is down {ball_change} on the previous period. Check grip tension and lower-body drive.",
            target: TipTarget(stat: .ballChangePct, goal: 0.0, cueNew: "Aim to get your ball speed back to where it was before.", cueClub: "Target: get ball speed back to the level of the period before.", cuePro: "Target: recover the lost ball speed.", nounNew: "your ball speed against before", nounClub: "your ball speed against before", nounPro: "ball speed against the period before"),
            measure: TipMeasure(metric: .ballSpeed, best: "your fastest shots", worst: "your slowest shots"),
            stepsNew: CoachedSteps(change: "Loosen your grip and use your legs and body to power the swing, not just your arm.", feel: "Your hand should feel relaxed, like you are holding a small bird.", check: "Your ball speed in the app should come back up over your next shots."),
            stepsClub: CoachedSteps(change: "Loosen your grip and push from the legs and hips through the swing.", feel: "Your forearm should feel loose and the power should start from the ground.", check: "Your ball speed in the app should climb back over your next shots."),
            stepsPro: CoachedSteps(change: "Check grip pressure and lower-body drive. Let the racket accelerate through contact.", feel: "The swing should feel like it starts from the ground.", check: "Track ball speed on your next shots against the period before."),
            drillFocus: .consistency, provenance: "assumed",
            reviewedBy: nil, reviewedOn: nil),
        Tip(
            id: "tip.mostly_flat", title: "Mostly flat shots", strokes: [.forehand, .backhand], kind: .issue,
            priority: 5, when: [TipRule(stat: .flatPct, op: .greaterOrEqual, value: 70.0)],
            cause: "Flat shots have less margin over the net and land long more often.", fix: "Add some forward spin so the ball dips into the court.",
            cueNew: "{flat_pct} of your shots have no spin. Brush up the ball a little so it dips into the court.",
            cueClub: "{flat_pct} of your shots are flat. Add some topspin for more margin over the net.",
            cuePro: "{flat_pct} of strokes are flat. Add topspin for net clearance and depth control.",
            target: TipTarget(stat: .flatPct, goal: 55.0, cueNew: "Aim to have fewer than {target_goal} of your shots with no spin.", cueClub: "Target: get flat shots under {target_goal}.", cuePro: "Target: cut flat strokes below {target_goal}.", nounNew: "the share of shots with no spin", nounClub: "your flat share", nounPro: "the flat share"),
            measure: TipMeasure(metric: .spin, best: "shots with the most spin", worst: "shots with the least spin"),
            stepsNew: CoachedSteps(change: "Swing from low to high so the ball spins forward and dips into the court.", feel: "You should feel the ball roll up the strings.", check: "The share of shots with spin in the app should go up over your next shots."),
            stepsClub: CoachedSteps(change: "Swing from low to high and aim a little higher over the net.", feel: "Contact should feel like a brush, not a punch.", check: "Your topspin share in the app should rise over your next shots."),
            stepsPro: CoachedSteps(change: "Add vertical swing path and aim for more net clearance.", feel: "The racket should travel up through the ball, not straight at it.", check: "Track the flat share on your next shots. It should drop."),
            drillFocus: .topspin, provenance: "assumed",
            reviewedBy: nil, reviewedOn: nil),
        Tip(
            id: "tip.uneven_speed", title: "Uneven ball speed", strokes: [.all, .forehand, .backhand, .volley], kind: .issue,
            priority: 4, when: [TipRule(stat: .spreadPct, op: .greaterOrEqual, value: 20.0)],
            cause: "Ball speed varies a lot from shot to shot, so the swing is not repeating.", fix: "Use a steady rhythm and aim at one target.",
            cueNew: "Your ball speed changes a lot from shot to shot, by about {spread_pct}. Hit at the same easy pace and aim at the same spot.",
            cueClub: "Ball speed varies by {spread_pct} from shot to shot. Pick a target and repeat the same rhythm.",
            cuePro: "Ball speed varies {spread_pct} shot to shot. Fix a target and repeat the same swing tempo.",
            target: TipTarget(stat: .spreadPct, goal: 15.0, cueNew: "Aim to make your ball speed more even, within {target_goal} from shot to shot.", cueClub: "Target: bring the ball-speed spread under {target_goal}.", cuePro: "Target: bring the spread below {target_goal}.", nounNew: "how much your ball speed varies", nounClub: "your ball-speed spread", nounPro: "the ball-speed spread"),
            measure: nil,
            stepsNew: CoachedSteps(change: "Pick a target and hit every ball to it at the same easy pace.", feel: "Your swing should feel the same each time, like a steady beat.", check: "Your ball speed in the app should vary less from shot to shot."),
            stepsClub: CoachedSteps(change: "Pick a target and repeat the same rhythm on every ball.", feel: "The swing should feel like a metronome.", check: "Your ball-speed spread in the app should shrink over your next shots."),
            stepsPro: CoachedSteps(change: "Fix a target and repeat the same swing tempo.", feel: "Preparation and rhythm should feel identical on each ball.", check: "Track the ball-speed spread on your next shots."),
            drillFocus: .consistency, provenance: "assumed",
            reviewedBy: nil, reviewedOn: nil),
        Tip(
            id: "tip.speed_up", title: "Ball speed is up", strokes: [.all, .forehand, .backhand, .serve, .volley], kind: .praise,
            priority: 3, when: [TipRule(stat: .ballChangePct, op: .greaterOrEqual, value: 5.0)],
            cause: "Ball speed is higher than the period before. This is progress worth keeping.", fix: "Keep the current routine and check that contact stays in the middle of the strings.",
            cueNew: "Good news: your ball speed is up {ball_change} from before. Keep doing what you are doing.",
            cueClub: "Ball speed is up {ball_change} from the period before. Keep your routine and keep hitting the middle of the strings.",
            cuePro: "Ball speed is up {ball_change} on the previous period. Keep the routine and watch contact quality.",
            target: nil,
            measure: TipMeasure(metric: .ballSpeed, best: "your fastest shots", worst: "your slowest shots"),
            stepsNew: CoachedSteps(change: "Keep the same routine and keep your legs working.", feel: "Stay loose in your hand and arm as the ball gets faster.", check: "Watch that your hits stay in the middle of the strings while the ball gets faster."),
            stepsClub: CoachedSteps(change: "Keep your routine and keep your legs working.", feel: "Stay relaxed as the pace goes up.", check: "Watch that your sweet-spot rate holds while the ball speed rises."),
            stepsPro: CoachedSteps(change: "Keep the routine and protect contact quality as pace rises.", feel: "Stay loose through the swing.", check: "Watch the sweet-spot rate as ball speed climbs."),
            drillFocus: .consistency, provenance: "assumed",
            reviewedBy: nil, reviewedOn: nil),
        Tip(
            id: "tip.sweet_rate_up", title: "Most hits in the middle", strokes: [.all, .forehand, .backhand, .serve, .volley], kind: .praise,
            priority: 2, when: [TipRule(stat: .sweetPct, op: .greaterOrEqual, value: 70.0)],
            cause: "Most shots meet the middle of the strings. Contact is solid.", fix: "Keep the same easy swing and start adding pace.",
            cueNew: "Nice work. {sweet_pct} of your shots hit the middle of the strings. Keep the same easy swing.",
            cueClub: "{sweet_pct} of your shots hit the sweet spot. Keep that rhythm and start adding pace.",
            cuePro: "Sweet-spot rate is {sweet_pct}. Start adding pace while holding that centring.",
            target: nil,
            measure: nil,
            stepsNew: CoachedSteps(change: "Keep the same easy swing. Add pace a little at a time.", feel: "Contact in the middle of the strings should still feel solid.", check: "Watch that your hits stay in the middle as you swing faster."),
            stepsClub: CoachedSteps(change: "Keep that rhythm and start adding pace gradually.", feel: "Centred contact should still feel solid at higher speed.", check: "Watch that your sweet-spot rate holds as you add pace."),
            stepsPro: CoachedSteps(change: "Add pace gradually while holding that centring.", feel: "Contact should stay quiet as speed rises.", check: "Watch the sweet-spot rate as you raise swing speed."),
            drillFocus: .sweetSpot, provenance: "assumed",
            reviewedBy: nil, reviewedOn: nil),
    ]

    /// The tips the app may show. A tip nobody has signed is a draft: release builds leave it out (CQ-6).
    public static var shipped: [Tip] {
        #if DEBUG
        all
        #else
        all.filter { $0.reviewedBy != nil }
        #endif
    }
}
