import Foundation
import RacketKit
import TBProtocol

/// One typed demo hit in the units a person reads (mph, rpm, cm). Converted to SI in this one place.
/// Used by the Demo shot panel and by `-demoScript <file.json>` (a JSON array of these) for demo footage.
struct DemoShotSpec: Codable, Equatable {
    var stroke: String = "serve"  // serve | forehand | backhand | volley
    var spin: String = "topspin"  // topspin | flat | slice
    var mph: Double
    var rpm: Double
    var alongCm: Double = 0
    var acrossCm: Double = 0
    var sweet: Bool = true

    var customShot: CustomShot {
        let ms = Measurement(value: mph, unit: UnitSpeed.milesPerHour).converted(to: .metersPerSecond).value
        let strokeType: StrokeType = ["forehand": .forehand, "backhand": .backhand, "volley": .volley][stroke] ?? .serve
        let spinType: SpinType = ["flat": .flat, "slice": .slice][spin] ?? .topspin
        let a = ShotSummaryAnalysisAvailable(
            stroke: strokeType, spinType: spinType, swingSpeed: Float(ms * 0.6), ballSpeed: Float(ms),
            ballSpin: Float(rpm * 2 * .pi / 60), faceAngle: 0, swingPath: 0,
            impactAlong: Float(alongCm / 100), impactAcross: Float(acrossCm / 100))
        return CustomShot(analysis: a, sweet: ShotSummarySweetAvailable(isSweet: sweet, towardFrame: 0, loudness: -20))
    }

    static func load(_ path: String) throws -> [DemoShotSpec] {
        try JSONDecoder().decode([DemoShotSpec].self, from: Data(contentsOf: URL(fileURLWithPath: path)))
    }
}
