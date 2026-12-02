import Foundation
import SwiftData

// SwiftData records (APP-16, principle 5). CloudKit-compatible: every attribute has a default, relationships are
// optional, no unique constraints. Only services and stores touch these; views get plain value types.

@Model
final class SessionRecord {
    var id = UUID()
    var startedAt = Date()
    var endedAt: Date?
    var title = "Practice"
    var simulated = false
    var playerId: UUID?
    @Relationship(deleteRule: .cascade, inverse: \ShotRecord.session) var shots: [ShotRecord]? = []

    init(title: String, simulated: Bool, playerId: UUID?) {
        self.title = title
        self.simulated = simulated
        self.playerId = playerId
    }
}

@Model
final class ShotRecord {
    /// The racket's shot id; with `simulated` it identifies the shot for exactly-once delivery.
    var racketShotId = 0
    var simulated = false
    var receivedAt = Date()
    var analysisAvailable = false
    var strokeRaw = 255
    var spinRaw = 255
    var swingSpeed = 0.0  // m/s
    var ballSpeed = 0.0  // m/s, estimate
    var ballSpin = 0.0  // rad/s, estimate
    var faceAngle = 0.0  // rad
    var swingPath = 0.0  // rad
    var impactAlong = 0.0  // m, estimate
    var impactAcross = 0.0  // m, estimate
    var sweetAvailable = false
    var isSweet = false
    var saturated = false
    var sampleRate = 1000
    /// The 448-sample window as Sample9 float32 values, 9 per sample, little-endian.
    @Attribute(.externalStorage) var window = Data()
    var session: SessionRecord?

    init(racketShotId: Int, simulated: Bool) {
        self.racketShotId = racketShotId
        self.simulated = simulated
    }
}

@Model
final class PlayerRecord {
    var id = UUID()
    var name = ""
    var rightHanded = true
    var createdAt = Date()

    init(name: String, rightHanded: Bool) {
        self.name = name
        self.rightHanded = rightHanded
    }
}

@Model
final class MatchRecord {
    var id = UUID()
    var playedAt = Date()
    var opponent = ""
    var playerId: UUID?
    var wonByMe = false
    /// Set scores as text, e.g. "6-4 3-6 7-6". Computed by TennisScore, never typed by hand.
    var setsText = ""
    var pointsPlayed = 0

    init(opponent: String, playerId: UUID?) {
        self.opponent = opponent
        self.playerId = playerId
    }
}

/// One check of a coach tip's stat for one stroke on one day (CV-10): what the tip was about and where it stood. The next
/// check compares with the last one from an earlier day, so progress is code-made numbers, never a guess.
@Model
final class TipCheckRecord {
    var id = UUID()
    var tipId = ""
    /// `ToolStroke.rawValue`.
    var stroke = ""
    var day = Date()
    /// The tip target's stat in its own unit (cm, percent or rpm).
    var value = 0.0

    init(tipId: String, stroke: String, day: Date, value: Double) {
        self.tipId = tipId
        self.stroke = stroke
        self.day = day
        self.value = value
    }
}

/// One day's Drill of the Day outcome, best attempt kept (DC-3a). Real and simulated rackets are never
/// mixed (DC-3e): `simulated` is part of the key with `day`.
@Model
final class ChallengeRecord {
    /// "yyyy-MM-dd" in the player's LOCAL calendar, computed once by ChallengeStore (DC-3a). A string key
    /// is stable across time-zone and DST changes when grouping by calendar day.
    var day = ""
    var simulated = false
    /// Whether the best attempt of the day passed the drill's target (DC-3d).
    var passed = false
    /// Counted hits of the day's best attempt.
    var counted = 0
    /// The target that best attempt played to.
    var target = 0

    init(day: String, simulated: Bool, passed: Bool, counted: Int, target: Int) {
        self.day = day
        self.simulated = simulated
        self.passed = passed
        self.counted = counted
        self.target = target
    }
}
