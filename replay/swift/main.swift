// Swift fixture replay runner (format: replay/FORMAT.md). Usage: tb-replay <fixture.bin>
import Foundation
import TBCore
import TBProtocol

func hex(_ f: Float) -> String { String(format: "%08x", f.bitPattern) }

let args = CommandLine.arguments
guard args.count == 2, let data = FileManager.default.contents(atPath: args[1]) else {
    FileHandle.standardError.write("usage: tb-replay <fixture.bin>\n".data(using: .utf8)!)
    exit(2)
}
let bytes = [UInt8](data)
var out = ""
var pipe: Pipeline?
var scales: Scales?
var shot: UInt32?
var at = 0

func same(_ a: Scales, _ b: Scales) -> Bool {
    a.accel_mps2_per_count.bitPattern == b.accel_mps2_per_count.bitPattern
        && a.gyro_rads_per_count.bitPattern == b.gyro_rads_per_count.bitPattern
        && a.highg_mps2_per_count.bitPattern == b.highg_mps2_per_count.bitPattern
}

do {
    while at < bytes.count {
        let n = Int(bytes[at]) | (Int(bytes[at + 1]) << 8)
        let msg = Array(bytes[(at + 2)..<(at + 2 + n)])
        at += 2 + n
        let samples: [Sample9], first: UInt32, sc: Scales
        if msg.first == WindowChunk.id {
            let m = try WindowChunk.decode(msg)
            sc = Scales(accel_mps2_per_count: m.accelScale, gyro_rads_per_count: m.gyroScale,
                        highg_mps2_per_count: m.highgScale)
            if m.shotId != shot {
                shot = m.shotId
                pipe = try Pipeline(scales: sc)
                scales = sc
                out += "window \(m.shotId)\n"
            }
            samples = m.samples; first = UInt32(m.firstSample)
        } else {
            let m = try RawBlock.decode(msg)
            sc = Scales(accel_mps2_per_count: m.accelScale, gyro_rads_per_count: m.gyroScale,
                        highg_mps2_per_count: m.highgScale)
            if pipe == nil { pipe = try Pipeline(scales: sc); scales = sc }
            samples = m.samples; first = m.firstSample
        }
        guard let p = pipe, let base = scales, same(sc, base) else {
            FileHandle.standardError.write("scales change inside one pipeline\n".data(using: .utf8)!)
            exit(1)
        }
        for (i, s) in samples.enumerated() {
            let idx = first + UInt32(i)
            let ev = try p.feed(index: idx, sample: Sample(ax: s.ax, ay: s.ay, az: s.az, gx: s.gx, gy: s.gy, gz: s.gz,
                                                           hx: s.hx, hy: s.hy, hz: s.hz))
            if ev.orientRestarted { out += "restart \(idx)\n" }
            if let imp = ev.impact {
                out += "impact \(imp.sampleIndex) \(imp.detector == .micConfirmed ? "mic_confirmed" : "highg_jump") \(hex(imp.jumpMps2))\n"
            }
            if ev.windowReady {
                let w = p.window
                out += "ready \(w.firstIndex) \(w.missing) \(w.saturation)\n"
            }
            if ev.windowDropped { out += "dropped \(idx)\n" }
            if let n = ev.tapCount { out += "tap \(ev.tapIndex) \(n)\n" }
            if idx % 64 == 0 {
                let q = p.q
                out += "q \(idx) \(hex(q.w)) \(hex(q.x)) \(hex(q.y)) \(hex(q.z))\n"
            }
        }
    }
} catch {
    FileHandle.standardError.write("replay failed: \(error)\n".data(using: .utf8)!)
    exit(1)
}
FileHandle.standardOutput.write(out.data(using: .utf8)!)
