import Foundation

// Plain value types the views show. Stores build them from records and the racket link, so views never see
// SwiftData or Bluetooth. Physical values are SI (principle 3); views convert to display units.

struct Player: Sendable, Identifiable, Equatable {
    let id: UUID
    let name: String
    let rightHanded: Bool

    var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }
    var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        let s = parts.compactMap(\.first).map(String.init).joined().uppercased()
        return s.isEmpty ? "?" : s
    }
}

enum BatteryReading: Sendable, Equatable {
    /// No voltage divider on the board, so there is no reading (principle: honest data).
    case notFitted
    case volts(Double)
    case unknown
}

struct RacketStatus: Sendable, Equatable {
    let name: String
    let isConnected: Bool
    let battery: BatteryReading
    let isSimulated: Bool
}

struct WeeklySummary: Sendable, Equatable {
    let totalSwings: Int
    /// nil when no shot this week has an analysis.
    let averageSpeedMetersPerSecond: Double?
    /// Fraction of shots on the sweet spot, 0...1; nil when no shot had audio.
    let sweetSpotRate: Double?
    let courtTimeSeconds: Double
}

struct SessionSummary: Sendable, Identifiable, Equatable {
    let id: UUID
    let date: Date
    let title: String
    let durationSeconds: Double
    let swingCount: Int
    /// Mean swing speed of analysed shots, nil when none were analysed.
    let averageSwingSpeed: Double?
    let simulated: Bool
}

struct ShotItem: Sendable, Identifiable, Equatable {
    let id: String
    let index: Int
    let receivedAt: Date
    let analysed: Bool
    let stroke: String
    let spin: String
    let swingSpeed: Double
    let ballSpeed: Double
    let ballSpin: Double
    let faceAngle: Double
    let swingPath: Double
    let impactAlong: Double
    let impactAcross: Double
    /// nil when the racket had no audio verdict for this shot.
    let isSweet: Bool?
    let saturated: Bool
}

/// Everything the Home screen shows.
struct HomeContent: Sendable {
    let today: Date
    let player: Player?
    let racket: RacketStatus
    let week: WeeklySummary
    let recentSession: SessionSummary?
}

/// Racket orientation as a unit quaternion (racket -> world, z up).
struct Orientation: Sendable, Equatable {
    var w: Double = 1, x: Double = 0, y: Double = 0, z: Double = 0

    /// Rotate a racket-frame vector into the world frame.
    func rotate(_ v: (Double, Double, Double)) -> (Double, Double, Double) {
        let (vx, vy, vz) = v
        // t = 2 * cross(q.xyz, v); v' = v + w t + cross(q.xyz, t)
        let tx = 2 * (y * vz - z * vy), ty = 2 * (z * vx - x * vz), tz = 2 * (x * vy - y * vx)
        return (vx + w * tx + (y * tz - z * ty), vy + w * ty + (z * tx - x * tz), vz + w * tz + (x * ty - y * tx))
    }

    /// Only the heading (rotation about world z) of this orientation, for the Recenter button.
    var headingOnly: Orientation {
        let yaw = atan2(2 * (w * z + x * y), 1 - 2 * (y * y + z * z))
        return Orientation(w: cos(yaw / 2), x: 0, y: 0, z: sin(yaw / 2))
    }

    /// `other⁻¹ · self`: this orientation seen from `other` (display only).
    func relative(to other: Orientation) -> Orientation {
        let (aw, ax, ay, az) = (other.w, -other.x, -other.y, -other.z)
        return Orientation(w: aw * w - ax * x - ay * y - az * z, x: aw * x + ax * w + ay * z - az * y,
                           y: aw * y - ax * z + ay * w + az * x, z: aw * z + ax * y - ay * x + az * w)
    }
}

enum SpeedUnit: String, Sendable, CaseIterable, Codable {
    case mph, kmh

    var label: String { self == .mph ? "mph" : "km/h" }

    func format(_ metersPerSecond: Double) -> String {
        let m = Measurement(value: metersPerSecond, unit: UnitSpeed.metersPerSecond)
        let v = m.converted(to: self == .mph ? .milesPerHour : .kilometersPerHour).value
        return "\(Int(v.rounded()))"
    }
}
