import CryptoKit
import Foundation
import TBCore
import TBProtocol

/// Records the raw debug stream into a fixture-format file plus a self-describing manifest
/// (APP-17, principle 6, fixtures/manifest.schema.json). The data file holds the RawBlock bytes exactly as
/// received, each prefixed by its u16 little-endian length (replay/FORMAT.md).
public struct RawRecorder: Sendable {
    public private(set) var data = Data()
    public private(set) var sampleCount = 0
    public private(set) var gaps: [(atSample: UInt32, missing: UInt32)] = []
    private var nextExpected: UInt32?
    private var lastScales: (Float, Float, Float)?

    public init() {}

    public mutating func append(_ block: RawBlock) throws {
        let bytes = try block.encode()
        let n = UInt16(bytes.count)
        data.append(contentsOf: [UInt8(n & 0xFF), UInt8(n >> 8)])
        data.append(contentsOf: bytes)
        if let e = nextExpected, block.firstSample > e { gaps.append((e, block.firstSample - e)) }
        nextExpected = block.firstSample + UInt32(block.samples.count)
        sampleCount += block.samples.count
        lastScales = (block.accelScale, block.gyroScale, block.highgScale)
    }

    public var seconds: Double { Double(sampleCount) / Double(CoreConfig.sampleRateHz) }

    /// Manifest per fixtures/manifest.schema.json. Ranges come from the racket's Status, never guessed.
    public func manifest(name: String, dataFile: String, status: Status?, device: String, appVersion: String,
                         simulated: Bool) -> [String: Any] {
        let sha = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let g: Float = CoreConfig.standardGravity
        let m = CoreConfig.defaultSensorToRacket
        var out: [String: Any] = [
            "manifest_version": 1,
            "name": name,
            "data_file": dataFile,
            "data_sha256": sha,
            "firmware_version": status.map { "\($0.fwMajor).\($0.fwMinor).\($0.fwPatch)" } ?? "unknown",
            "protocol_version": TBProto.major,
            "sample_rate_hz": CoreConfig.sampleRateHz,
            "scales": [
                "accel_range_g": Double((status?.accelFullScale ?? 0) / g),
                "gyro_range_dps": Double((status?.gyroFullScale ?? 0) * 180 / Float.pi),
                "highg_range_g": Double((status?.highgFullScale ?? 0) / g),
            ],
            "sensor_to_racket": [[m[0], m[1], m[2]], [m[3], m[4], m[5]], [m[6], m[7], m[8]]].map { $0.map(Double.init) },
            "gaps": gaps.map { ["at_sample": Int($0.atSample), "missing_samples": Int($0.missing)] },
            "device": device,
            "app_version": appVersion,
        ]
        if simulated { out["notes"] = "Recorded from the app's simulated racket, not real hardware." }
        return out
    }
}
