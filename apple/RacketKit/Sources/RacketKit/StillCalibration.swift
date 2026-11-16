import TBCore
import TBProtocol

/// Gyro bias from the racket lying still (APP-7). Collects raw-stream samples, refuses if the racket moved,
/// and returns the mean gyro reading as the bias. The result goes to the racket in SetShotConfig.
public struct StillCalibration: Sendable {
    public enum Outcome: Equatable, Sendable {
        case collecting(progress: Double)
        case moved
        case done(gyroBias: SIMD3<Float>)
    }

    /// Samples needed (3 s at 1 kHz).
    public let needed: Int
    /// Largest gyro deviation from the running mean that still counts as still, rad/s. Assumed, not fitted.
    public let maxGyroDeviation: Float
    private var sum = SIMD3<Float>.zero
    private var count = 0
    private var samples: [SIMD3<Float>] = []

    public init(seconds: Double = 3, maxGyroDeviation: Float = 0.05) {
        needed = Int(seconds * Double(CoreConfig.sampleRateHz))
        self.maxGyroDeviation = maxGyroDeviation
    }

    public mutating func add(_ block: RawBlock) -> Outcome {
        for s in block.samples where count < needed {
            let g = SIMD3(s.gx, s.gy, s.gz)
            samples.append(g)
            sum += g
            count += 1
        }
        guard count >= needed else { return .collecting(progress: Double(count) / Double(needed)) }
        let mean = sum / Float(count)
        for g in samples {
            let d = g - mean
            if (d * d).sum().squareRoot() > maxGyroDeviation { return .moved }
        }
        return .done(gyroBias: mean)
    }

    /// The full config the racket stores. Lengths and the swing radius come from config.h; the radius is sent
    /// as assumed until a swing-radius calibration fits it.
    public static func shotConfig(gyroBias: SIMD3<Float>, rightHanded: Bool, version: UInt16) -> SetShotConfig {
        SetShotConfig(configVersion: version, sensorToRacket: CoreConfig.defaultSensorToRacket,
                      handedness: rightHanded ? .right : .left, racketLength: CoreConfig.racketLengthM,
                      sweetSpotDistance: CoreConfig.sweetSpotDistanceM, swingRadius: CoreConfig.swingRadiusM,
                      swingRadiusProvenance: .assumed, gyroBias: [gyroBias.x, gyroBias.y, gyroBias.z],
                      accelBias: [0, 0, 0])
    }
}
