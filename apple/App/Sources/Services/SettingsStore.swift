import Foundation
import Observation

/// The one typed settings store (principle 5). Each setting is a typed property; nothing else in the app
/// touches UserDefaults.
@MainActor @Observable
final class SettingsStore {
    private let defaults: UserDefaults

    private enum Key: String {
        case useSimulatedRacket, rememberedRacketId, activePlayerId, speedUnit, speakScore, calibrationVersion
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        useSimulatedRacket = defaults.object(forKey: Key.useSimulatedRacket.rawValue) as? Bool ?? true
        rememberedRacketId = defaults.string(forKey: Key.rememberedRacketId.rawValue).flatMap(UUID.init)
        activePlayerId = defaults.string(forKey: Key.activePlayerId.rawValue).flatMap(UUID.init)
        speedUnit = defaults.string(forKey: Key.speedUnit.rawValue).flatMap(SpeedUnit.init) ?? .mph
        speakScore = defaults.object(forKey: Key.speakScore.rawValue) as? Bool ?? true
        calibrationVersion = defaults.integer(forKey: Key.calibrationVersion.rawValue)
    }

    private(set) var useSimulatedRacket: Bool
    private(set) var rememberedRacketId: UUID?
    private(set) var activePlayerId: UUID?
    private(set) var speedUnit: SpeedUnit
    private(set) var speakScore: Bool
    /// Bumped on every calibration sent to the racket; becomes SetShotConfig.configVersion.
    private(set) var calibrationVersion: Int

    func setUseSimulatedRacket(_ v: Bool) { useSimulatedRacket = v; defaults.set(v, forKey: Key.useSimulatedRacket.rawValue) }
    func setRememberedRacketId(_ v: UUID?) {
        rememberedRacketId = v
        defaults.set(v?.uuidString, forKey: Key.rememberedRacketId.rawValue)
    }
    func setActivePlayerId(_ v: UUID?) { activePlayerId = v; defaults.set(v?.uuidString, forKey: Key.activePlayerId.rawValue) }
    func setSpeedUnit(_ v: SpeedUnit) { speedUnit = v; defaults.set(v.rawValue, forKey: Key.speedUnit.rawValue) }
    func setSpeakScore(_ v: Bool) { speakScore = v; defaults.set(v, forKey: Key.speakScore.rawValue) }
    func nextCalibrationVersion() -> Int {
        calibrationVersion += 1
        defaults.set(calibrationVersion, forKey: Key.calibrationVersion.rawValue)
        return calibrationVersion
    }
}
