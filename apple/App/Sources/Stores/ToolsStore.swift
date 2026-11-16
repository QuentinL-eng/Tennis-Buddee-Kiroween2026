import Foundation
import Observation
import RacketKit
#if canImport(UIKit)
import UIKit
#endif

/// Racket tools that use the raw debug stream: still calibration (APP-7) and recording (APP-17).
/// Both switch the racket to raw mode and always switch it back to production mode.
@MainActor @Observable
final class ToolsStore {
    enum CalibrationState: Equatable {
        case idle, collecting(Double), moved, sent(version: Int), failed(String)
    }

    private(set) var calibration: CalibrationState = .idle
    private(set) var recordingSeconds: Double?
    private(set) var recordings: [URL] = []

    @ObservationIgnored private let racket: RacketStore
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let players: PlayerStore
    @ObservationIgnored private var cal: StillCalibration?
    /// Observed (not ignored): the recorder screen switches on `isRecording`, which reads this.
    private var recorder: RawRecorder?

    init(racket: RacketStore, settings: SettingsStore, players: PlayerStore) {
        self.racket = racket
        self.settings = settings
        self.players = players
        loadRecordings()
    }

    // MARK: Calibration

    func startCalibration() {
        guard racket.isConnected else { calibration = .failed("Connect the racket first."); return }
        cal = StillCalibration()
        calibration = .collecting(0)
        racket.rawSink = { [weak self] b in self?.calibrationBlock(b) }
        racket.send(.setMode(.rawDebug))
    }

    func cancelCalibration() {
        finishRaw()
        cal = nil
        calibration = .idle
    }

    private func calibrationBlock(_ b: RawBlock) {
        guard var c = cal else { return }
        let out = c.add(b)
        cal = c
        switch out {
        case .collecting(let p): calibration = .collecting(p)
        case .moved:
            finishRaw()
            calibration = .moved
        case .done(let bias):
            finishRaw()
            let version = settings.nextCalibrationVersion()
            let cfg = StillCalibration.shotConfig(gyroBias: bias, rightHanded: players.active?.rightHanded ?? true,
                                                  version: UInt16(truncatingIfNeeded: version))
            racket.send(.setShotConfig(cfg))
            calibration = .sent(version: version)
        }
    }

    // MARK: Recording

    var isRecording: Bool { recorder != nil }

    func startRecording() {
        guard racket.isConnected else { return }
        recorder = RawRecorder()
        recordingSeconds = 0
        racket.rawSink = { [weak self] b in
            guard let self, var r = self.recorder else { return }
            try? r.append(b)
            self.recorder = r
            self.recordingSeconds = r.seconds
        }
        racket.send(.setMode(.rawDebug))
    }

    func stopRecording() {
        finishRaw()
        guard let r = recorder else { return }
        recorder = nil
        recordingSeconds = nil
        guard r.sampleCount > 0 else { return }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd_HHmmss"
        let name = "rec_\(f.string(from: Date()))"  // matches the manifest name pattern ^[a-z0-9_]+$
        let dir = Self.directory
        let manifest = r.manifest(name: name, dataFile: "\(name).bin", status: racket.status, device: Self.device,
                                  appVersion: Self.appVersion, simulated: racket.isSimulated)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try r.data.write(to: dir.appendingPathComponent("\(name).bin"))
            let json = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
            try json.write(to: dir.appendingPathComponent("\(name).manifest.json"))
        } catch {
            racket.rawSink = nil
        }
        loadRecordings()
    }

    func deleteRecording(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
        try? FileManager.default.removeItem(at: url.deletingPathExtension().appendingPathExtension("manifest.json"))
        loadRecordings()
    }

    private func finishRaw() {
        racket.rawSink = nil
        racket.send(.setMode(.production))
    }

    private func loadRecordings() {
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.directory, includingPropertiesForKeys: nil))
            ?? []
        recordings = files.filter { $0.pathExtension == "bin" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    static var directory: URL {
        URL.documentsDirectory.appendingPathComponent("Recordings", isDirectory: true)
    }

    static var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        return "\(v) (\(b))"
    }

    static var device: String {
        #if canImport(UIKit)
        return "\(UIDevice.current.model) \(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
        #else
        return "Mac \(ProcessInfo.processInfo.operatingSystemVersionString)"
        #endif
    }
}
