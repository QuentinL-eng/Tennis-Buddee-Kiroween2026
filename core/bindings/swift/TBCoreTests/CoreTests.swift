// core/ through the Swift binding gives the same answers as the C and Python tests (requirement C-12).
import Foundation
import Testing
@testable import TBCore

private let g: Float = 9.80665

@Test func scalesMatchCUnitTest() throws {
    let s = try Core.pinnedScales()
    #expect(abs(32767 * s.gyro_rads_per_count - 40.0326) < 1e-3)   // ~2293.7 dps, the real clip point
    #expect(abs(32767 * s.accel_mps2_per_count - 156.81) < 0.01)
    #expect(abs(32767 * s.highg_mps2_per_count - 3347.3) < 0.1)
    // bit-equal to C's float32 expression a * 0.001f * g
    #expect(s.accel_mps2_per_count == Float(0.488) * Float(0.001) * g)
}

@Test(arguments: [(UInt8(3), UInt8(0), UInt8(4)), (3, 5, 4), (3, 7, 4), (4, 4, 4), (3, 4, 5)])
func refusedCodes(codes: (UInt8, UInt8, UInt8)) {
    #expect(throws: CoreError(code: "ERR_RANGE_CODE")) {
        try Core.scales(fsXL: codes.0, fsG: codes.1, fsHG: codes.2)
    }
}

@Test func rawToSI() throws {
    let s = Core.sample(raw: [2049, -2049, 32767, 0, -32768, 1000, 96, -96, 32767], scales: try Core.pinnedScales())
    #expect(abs(s.ax - g) < 0.01 && abs(s.ay + g) < 0.01)
    #expect(abs(s.gy + 40.0336) < 0.01)
}

@Test func frameDefaultAndRefusal() throws {
    let f = try Frame()
    #expect(f.apply(SIMD3(0, 1, 0)) == SIMD3(-1, 0, 0))
    let out = f.sample(Sample(ax: 1, ay: 2, az: 3, gx: 4, gy: 5, gz: 6, hx: 7, hy: 8, hz: 9))
    #expect([out.ax, out.ay, out.az, out.gx, out.gy, out.gz, out.hx, out.hy, out.hz] == [-2, -1, -3, -5, -4, -6, -8, -7, -9])
    #expect(throws: CoreError(code: "ERR_NOT_ROTATION")) { try Frame(matrix: [0, -1, 0, -1, 0, 0, 0, 0, 1]) }
}

@Test func orientConvergesLikeC() throws {
    var o = Orient()
    #expect(try o.update(accel: SIMD3(0, 0, g), gyro: .zero, dt: 0.001))
    let tilted = SIMD3<Float>(0, g * 0.8660254, g * 0.5)
    for _ in 0..<5000 { try o.update(accel: tilted, gyro: .zero, dt: 0.001) }
    let cosine = (o.up * tilted).sum() / g
    #expect(acos(min(1, cosine)) * 180 / .pi < 0.5)
    #expect(throws: CoreError(code: "ERR_DT")) { try o.update(accel: tilted, gyro: .zero, dt: 0) }
}

private func trace(rate: Float, hit: UInt32, stepG: Float, _ i: UInt32) -> Sample {
    let hz = (hit > 0 && i >= hit && i < hit + 5) ? g + stepG * g : g
    return Sample(ax: 0, ay: 0, az: 0, gx: 0, gy: 0, gz: rate, hx: 0, hy: 0, hz: hz)
}

@Test func impactHighgLikeC() {
    var d = ImpactDetector()
    let events = (1..<1000).compactMap { d.feed(index: $0, sample: trace(rate: 10, hit: 500, stepG: 15, $0)) }
    #expect(events.count == 1 && events.first?.sampleIndex == 500 && events.first?.detector == .highgJump)
    var quiet = ImpactDetector()
    #expect((1..<1000).compactMap { quiet.feed(index: $0, sample: trace(rate: 1, hit: 500, stepG: 15, $0)) }.isEmpty)
}

@Test func impactLateMicLikeC() {
    var d = ImpactDetector()
    // 3 rad/s: a block, above the mic swing gate
    for i in UInt32(1)..<512 { #expect(d.feed(index: i, sample: trace(rate: 3, hit: 500, stepG: 5, i)) == nil) }
    let ev = d.mic(index: 512)
    #expect(ev?.sampleIndex == 500 && ev?.detector == .micConfirmed)
}

@Test func windowExtractAndLosslessPack() throws {
    let sc = try Core.pinnedScales()
    let h = History()
    func raw(_ i: UInt32, _ c: UInt32) -> Int16 { Int16(Int32((i &* 7919 &+ c &* 104729) % 60001) - 30000) }
    for i in UInt32(0)..<600 where !(300..<310).contains(i) {
        h.push(index: i, sample: Core.sample(raw: (0..<9).map { raw(i, $0) }, scales: sc))
    }
    #expect(throws: CoreError(code: "ERR_NOT_READY")) { try h.extract(impactIndex: 600, scales: sc) }
    let w = try h.extract(impactIndex: 500, scales: sc)
    #expect(w.firstIndex == 116 && w.samples.count == 448 && w.missing == 10)
    let (counts, clamped) = h.packLast(scales: sc)
    #expect(clamped == 0)
    for k in 0..<448 {
        let i = w.firstIndex + UInt32(k)
        let expect: [Int16] = (300..<310).contains(i) ? Array(repeating: 0, count: 9) : (0..<9).map { raw(i, $0) }
        #expect(Array(counts[(k * 9)..<(k * 9 + 9)]) == expect)
    }
}

@Test func configViewMatchesBinding() {
    #expect(CoreConfig.windowSamples == 448 && History.windowSamples == 448)
    #expect(Core.version == 0x000100)
}
