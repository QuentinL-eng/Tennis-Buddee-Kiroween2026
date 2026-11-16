import Foundation
import Testing
import TBProtocol
@testable import RacketKit

@MainActor @Suite struct RawModeTests {
    func connectedSim() async throws -> SimulatedRacketLink {
        let link = try SimulatedRacketLink(fixtures: [try fixture("indoor_fh_8.bin")])
        link.connect()
        for _ in 0..<100 where !link.state.isConnected { try await Task.sleep(for: .milliseconds(10)) }
        return link
    }

    @Test func calibrationFindsSimulatedBias() async throws {
        let link = try await connectedSim()
        var cal = StillCalibration(seconds: 0.2)
        var result: StillCalibration.Outcome = .collecting(progress: 0)
        link.onPacket = { p in
            if case .rawBlock(let b) = p, case .collecting = result { result = cal.add(b) }
        }
        try link.send(.setMode(.rawDebug))
        for _ in 0..<200 {
            if case .done = result { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        guard case .done(let bias) = result else { Issue.record("no result: \(result)"); return }
        let want = SimulatedRacketLink.simulatedGyroBias
        #expect(abs(bias.x - want.x) < 0.002 && abs(bias.y - want.y) < 0.002 && abs(bias.z - want.z) < 0.002)
        let cfg = StillCalibration.shotConfig(gyroBias: bias, rightHanded: true, version: 1)
        try link.send(.setShotConfig(cfg))
        #expect(link.shotConfig?.gyroBias.count == 3)
        try link.send(.setMode(.production))
    }

    @Test func movingRacketIsRefused() {
        var cal = StillCalibration(seconds: 0.008)
        let a = Sample9(gx: 0), b = Sample9(gx: 1)
        #expect(cal.add(RawBlock(samples: [a, b, a, b, a, b, a, b])) == .moved)
    }

    @Test func recordingHasManifestAndReplayableBytes() async throws {
        let link = try await connectedSim()
        var rec = RawRecorder()
        var status: Status?
        link.onPacket = { p in
            if case .rawBlock(let b) = p { try? rec.append(b) }
            if case .status(let s) = p { status = s }
        }
        try link.send(.setTime(unixMs: 1))
        try link.send(.setMode(.rawDebug))
        try await Task.sleep(for: .milliseconds(120))
        try link.send(.setMode(.production))
        #expect(rec.sampleCount >= 16)
        let m = rec.manifest(name: "test_rec", dataFile: "test_rec.bin", status: status, device: "test",
                             appVersion: "0", simulated: true)
        let scales = try #require(m["scales"] as? [String: Double])
        #expect(abs(scales["accel_range_g"]! - 16) < 0.01)
        #expect(abs(scales["gyro_range_dps"]! - 2000) < 0.5)
        #expect((m["data_sha256"] as? String)?.count == 64)
        // first record is a decodable RawBlock
        let bytes = [UInt8](rec.data)
        let n = Int(bytes[0]) | Int(bytes[1]) << 8
        _ = try RawBlock.decode(Array(bytes[2..<(2 + n)]))
    }

    @Test func swingFilmCoversWholeWindow() async throws {
        let w = try #require(try FixtureWindows.load(try fixture("indoor_fh_8.bin")).first)
        let shot = Shot(summary: ShotSummary(sampleRate: 1000), window: w.samples, accelScale: 0, gyroScale: 0,
                        highgScale: 0)
        let qs = try SwingFilm.orientations(shot)
        #expect(qs.count == 448)
        #expect(qs.last.map { abs($0.w * $0.w + $0.x * $0.x + $0.y * $0.y + $0.z * $0.z - 1) < 1e-3 } == true)
    }
}
