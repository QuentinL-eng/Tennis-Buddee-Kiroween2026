import Foundation
import TBCore
import TBProtocol

/// The shot windows in a WindowChunk fixture (`[u16 LE length][message]` repeated, replay/FORMAT.md),
/// each analysed by core exactly as replay/c/shots.c does in window mode: orientation from gravity at the
/// window's first sample, contact orientation 3 samples before impact, then rk_shot_analyze.
public struct FixtureWindow: Sendable {
    public let chunks: [WindowChunk]
    public let samples: [Sample9]
    public let analysis: ShotAnalysis?
    /// Orientation after every sample (racket -> world), for the pose stream and the swing film.
    public let orientation: [Quaternion]
}

public enum FixtureWindows {
    public static func load(_ data: Data) throws -> [FixtureWindow] {
        let bytes = [UInt8](data)
        var groups: [(UInt32, [WindowChunk])] = []
        var at = 0
        while at + 2 <= bytes.count {
            let n = Int(bytes[at]) | (Int(bytes[at + 1]) << 8)
            guard at + 2 + n <= bytes.count else { throw ProtoError("ERR_SHORT") }
            let msg = Array(bytes[(at + 2)..<(at + 2 + n)])
            at += 2 + n
            guard msg.first == WindowChunk.id else { continue }
            let c = try WindowChunk.decode(msg)
            if groups.last?.0 == c.shotId { groups[groups.count - 1].1.append(c) } else { groups.append((c.shotId, [c])) }
        }
        let frame = try Frame()
        return try groups.map { try analyse($0.1, frame: frame) }
    }

    static func sample(_ s: Sample9) -> Sample {
        Sample(ax: s.ax, ay: s.ay, az: s.az, gx: s.gx, gy: s.gy, gz: s.gz, hx: s.hx, hy: s.hy, hz: s.hz)
    }

    static func analyse(_ chunks: [WindowChunk], frame: Frame) throws -> FixtureWindow {
        let ordered = chunks.sorted { $0.index < $1.index }
        var indexed: [(UInt32, Sample9)] = []
        for c in ordered {
            for (i, s) in c.samples.enumerated() { indexed.append((UInt32(c.firstSample) + UInt32(i), s)) }
        }
        let first = indexed.first?.0 ?? 0
        var orient = Orient()
        var qs: [Quaternion] = []
        var prev: UInt32?
        for (idx, s) in indexed {
            let r = frame.sample(sample(s))
            let dt = Float(prev.map { idx - $0 } ?? 1) / Float(CoreConfig.sampleRateHz)
            try orient.update(accel: SIMD3(r.ax, r.ay, r.az), gyro: SIMD3(r.gx, r.gy, r.gz), dt: dt)
            qs.append(orient.q)
            prev = idx
        }
        let impact = first + UInt32(CoreConfig.windowPreSamples)
        var analysis: ShotAnalysis?
        if let contact = indexed.lastIndex(where: { $0.0 <= impact - 3 }), let c0 = ordered.first {
            let history = History()
            for (idx, s) in indexed { history.push(index: idx, sample: sample(s)) }
            let scales = Scales(accel_mps2_per_count: c0.accelScale, gyro_rads_per_count: c0.gyroScale,
                                highg_mps2_per_count: c0.highgScale)
            if (try? history.extract(impactIndex: impact, scales: scales)) != nil {
                analysis = try? history.analyzeLast(frame: frame, contact: qs[contact])
            }
        }
        return FixtureWindow(chunks: ordered, samples: indexed.map(\.1), analysis: analysis, orientation: qs)
    }
}

/// Racket orientation through a delivered shot's window, from core's orientation filter (the swing film).
public enum SwingFilm {
    /// Index of the contact sample in a window (core config).
    public static let impactIndex = CoreConfig.windowPreSamples

    public static func orientations(_ shot: Shot, matrix: [Float] = CoreConfig.defaultSensorToRacket) throws
        -> [Quaternion] {
        let frame = try Frame(matrix: matrix)
        var orient = Orient()
        let dt = 1 / Float(shot.summary.sampleRate == 0 ? UInt16(CoreConfig.sampleRateHz) : shot.summary.sampleRate)
        return try shot.window.map { s in
            let r = frame.sample(FixtureWindows.sample(s))
            try orient.update(accel: SIMD3(r.ax, r.ay, r.az), gyro: SIMD3(r.gx, r.gy, r.gz), dt: dt)
            return orient.q
        }
    }
}
