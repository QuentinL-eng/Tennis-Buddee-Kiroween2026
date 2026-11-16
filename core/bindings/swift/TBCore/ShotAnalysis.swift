// Swift view of rk_shot (core/include/rk/shot.h). Only argument and result conversion; the analysis runs in C.
// Ball speed, ball spin and impact location are ESTIMATES (see shot.h).

import CCore

public struct ShotProfile: Sendable {
    var c = rk_shot_profile_t()

    /// Defaults from config.h: assumed swing radius, right-handed, forehand sign not taught.
    public init() { rk_shot_profile_default(&c) }

    public var effectiveRadiusM: Float {
        get { c.effective_radius_m }
        set { c.effective_radius_m = newValue }
    }

    public var rightHanded: Bool {
        get { c.right_handed }
        set { c.right_handed = newValue }
    }
}

public struct ShotAnalysis: Equatable, Sendable {
    /// Raw values equal the protocol's StrokeType and SpinType.
    public let strokeRaw: UInt8
    public let spinRaw: UInt8
    public let swingSpeedMps: Float
    public let ballSpeedMps: Float
    public let ballSpinRads: Float
    public let faceAngleRad: Float
    public let swingPathRad: Float
    public let impactAlongM: Float
    public let impactAcrossM: Float
    public let alongValid: Bool

    init(_ r: rk_shot_t) {
        strokeRaw = UInt8(r.stroke.rawValue)
        spinRaw = UInt8(r.spin.rawValue)
        swingSpeedMps = r.swing_speed_mps
        ballSpeedMps = r.ball_speed_mps
        ballSpinRads = r.ball_spin_rads
        faceAngleRad = r.face_angle_rad
        swingPathRad = r.swing_path_rad
        impactAlongM = r.impact_along_m
        impactAcrossM = r.impact_across_m
        alongValid = r.along_valid
    }
}
