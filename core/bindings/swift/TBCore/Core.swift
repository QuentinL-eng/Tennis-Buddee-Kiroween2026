// Swift binding over core/ (requirement C-12). Every computation runs in the C library (module CCore);
// this file only converts arguments and results.

import CCore

public typealias Sample = rk_sample_t
public typealias Scales = rk_scales_t
public typealias Quaternion = rk_quat_t

public struct CoreError: Error, Equatable, CustomStringConvertible {
    public let code: String
    public var description: String { code }

    static func check(_ s: rk_status_t) throws -> rk_status_t {
        switch s {
        case RK_ERR_ARG: throw CoreError(code: "ERR_ARG")
        case RK_ERR_RANGE_CODE: throw CoreError(code: "ERR_RANGE_CODE")
        case RK_ERR_NOT_ROTATION: throw CoreError(code: "ERR_NOT_ROTATION")
        case RK_ERR_DT: throw CoreError(code: "ERR_DT")
        case RK_ERR_NOT_READY: throw CoreError(code: "ERR_NOT_READY")
        case RK_ERR_TOO_OLD: throw CoreError(code: "ERR_TOO_OLD")
        case RK_ERR_NO_DATA: throw CoreError(code: "ERR_NO_DATA")
        default: return s
        }
    }
}

public enum Core {
    public static var version: UInt { UInt(rk_core_version()) }

    public static func scales(fsXL: UInt8, fsG: UInt8, fsHG: UInt8) throws -> Scales {
        var out = Scales()
        _ = try CoreError.check(rk_scales_from_codes(fsXL, fsG, fsHG, &out))
        return out
    }

    /// The scales for the full-scale codes the firmware pins (config.h).
    public static func pinnedScales() throws -> Scales {
        try scales(fsXL: UInt8(CoreConfig.accelFsCode), fsG: UInt8(CoreConfig.gyroFsCode),
                   fsHG: UInt8(CoreConfig.highgFsCode))
    }

    public static func sample(raw: [Int16], scales: Scales) -> Sample {
        precondition(raw.count == 9, "raw sample needs 9 channels")
        var out = Sample()
        var s = scales
        raw.withUnsafeBufferPointer { rk_sample_from_raw($0.baseAddress, &s, &out) }
        return out
    }
}

public struct Frame: Sendable {
    var c = rk_frame_t()

    public init(matrix: [Float] = CoreConfig.defaultSensorToRacket) throws {
        precondition(matrix.count == 9, "matrix needs 9 entries")
        _ = try CoreError.check(matrix.withUnsafeBufferPointer { rk_frame_init(&c, $0.baseAddress) })
    }

    public func apply(_ v: SIMD3<Float>) -> SIMD3<Float> {
        var frame = c
        var inp = [v.x, v.y, v.z]
        var out = [Float](repeating: 0, count: 3)
        rk_frame_apply(&frame, &inp, &out)
        return SIMD3(out[0], out[1], out[2])
    }

    public func sample(_ s: Sample) -> Sample {
        var frame = c, inp = s, out = Sample()
        rk_frame_sample(&frame, &inp, &out)
        return out
    }
}

public struct Orient: Sendable {
    private var c = rk_orient_t()

    public init() { rk_orient_init(&c) }

    /// Returns true when the filter (re)started from gravity.
    @discardableResult
    public mutating func update(accel: SIMD3<Float>, gyro: SIMD3<Float>, dt: Float) throws -> Bool {
        var a = [accel.x, accel.y, accel.z], g = [gyro.x, gyro.y, gyro.z]
        return try CoreError.check(rk_orient_update(&c, &a, &g, dt)) == RK_ORIENT_RESTARTED
    }

    public var q: Quaternion { c.q }

    public var up: SIMD3<Float> {
        var state = c
        var out = [Float](repeating: 0, count: 3)
        rk_orient_up(&state, &out)
        return SIMD3(out[0], out[1], out[2])
    }
}

public struct Impact: Equatable, Sendable {
    public enum Detector: Sendable { case highgJump, micConfirmed }
    public let sampleIndex: UInt32
    public let detector: Detector
    public let jumpMps2: Float

    init(_ e: rk_impact_t) {
        sampleIndex = e.sample_index
        detector = e.detector == RK_DETECTOR_MIC_CONFIRMED ? .micConfirmed : .highgJump
        jumpMps2 = e.jump_mps2
    }
}

public struct ImpactDetector: Sendable {
    private var c = rk_impact_det_t()

    public init() { rk_impact_init(&c) }

    public mutating func feed(index: UInt32, sample: Sample) -> Impact? {
        var s = sample, ev = rk_impact_t()
        return rk_impact_feed(&c, index, &s, &ev) ? Impact(ev) : nil
    }

    public mutating func mic(index: UInt32) -> Impact? {
        var ev = rk_impact_t()
        return rk_impact_mic(&c, index, &ev) ? Impact(ev) : nil
    }
}

public struct Window: Sendable {
    public let firstIndex: UInt32
    public let samples: [Sample]
    public let missing: Int
    public let saturation: UInt8 // bits: 1 accel, 2 gyro, 4 high-g
}

/// Sample history and impact windows. A class because rk_history_t is ~23 KB; it is heap-allocated once.
public final class History {
    public static let windowSamples = CoreConfig.windowSamples
    private let h: UnsafeMutablePointer<rk_history_t>
    private let w: UnsafeMutablePointer<rk_window_t>

    public init() {
        h = .allocate(capacity: 1)
        w = .allocate(capacity: 1)
        rk_history_init(h)
    }

    deinit {
        h.deallocate()
        w.deallocate()
    }

    public func push(index: UInt32, sample: Sample) {
        var s = sample
        rk_history_push(h, index, &s)
    }

    /// rk_shot_analyze on the most recently extracted window (see ShotAnalysis.swift).
    public func analyzeLast(frame: Frame, contact: Quaternion, profile: ShotProfile = ShotProfile()) throws
        -> ShotAnalysis {
        var f = frame.c, q = contact, p = profile.c, out = rk_shot_t()
        _ = try CoreError.check(rk_shot_analyze(w, &f, &q, &p, &out))
        return ShotAnalysis(out)
    }

    public func extract(impactIndex: UInt32, scales: Scales) throws -> Window {
        var sc = scales
        _ = try CoreError.check(rk_window_extract(h, impactIndex, &sc, w))
        let samples = withUnsafeBytes(of: &w.pointee.s) { Array($0.bindMemory(to: Sample.self)) }
        return Window(firstIndex: w.pointee.first_index, samples: samples, missing: Int(w.pointee.missing),
                      saturation: w.pointee.saturation)
    }

    /// Pack the most recently extracted window: 448 x 9 counts (row-major) and how many values were clamped.
    public func packLast(scales: Scales) -> (counts: [Int16], clamped: Int) {
        var sc = scales
        var counts = [Int16](repeating: 0, count: Self.windowSamples * 9)
        let clamped = counts.withUnsafeMutableBytes { buf in
            rk_window_pack(w, &sc, buf.baseAddress!.assumingMemoryBound(to: (Int16, Int16, Int16, Int16, Int16,
                                                                             Int16, Int16, Int16, Int16).self))
        }
        return (counts, Int(clamped))
    }
}

public struct PipelineEvents: Sendable {
    public let impact: Impact?
    public let windowReady: Bool
    public let windowDropped: Bool
    public let orientRestarted: Bool
    /// Taps in a tap gesture completed at this step (1 single, 2 double, 3 triple), nil if none.
    public let tapCount: Int?
    /// Sample index where that gesture's last tap ended.
    public let tapIndex: UInt32
    /// Side that gesture hit (0 unknown, 1 face = wide side, 2 edge = short side; rk_tap_side_t).
    public let tapSide: Int

    init(_ e: rk_pipeline_events_t) {
        impact = e.impact ? Impact(e.impact_event) : nil
        windowReady = e.window_ready
        windowDropped = e.window_dropped
        orientRestarted = e.orient_restarted
        tapCount = e.tap ? Int(e.tap_event.count) : nil
        tapIndex = e.tap_event.last_tap_index
        tapSide = Int(e.tap_event.side)
    }
}

/// rk_pipeline: sensor sample -> history -> racket frame -> orientation -> impact -> window.
/// A class because rk_pipeline_t is ~40 KB; it is heap-allocated once.
public final class Pipeline {
    private let p: UnsafeMutablePointer<rk_pipeline_t>

    public init(scales: Scales, matrix: [Float] = CoreConfig.defaultSensorToRacket) throws {
        precondition(matrix.count == 9, "matrix needs 9 entries")
        p = .allocate(capacity: 1)
        var sc = scales
        do {
            _ = try CoreError.check(matrix.withUnsafeBufferPointer { rk_pipeline_init(p, &sc, $0.baseAddress) })
        } catch {
            p.deallocate()
            throw error
        }
    }

    deinit { p.deallocate() }

    public func feed(index: UInt32, sample: Sample) throws -> PipelineEvents {
        var s = sample, ev = rk_pipeline_events_t()
        _ = try CoreError.check(rk_pipeline_feed(p, index, &s, &ev))
        return PipelineEvents(ev)
    }

    public func mic(index: UInt32) -> PipelineEvents {
        var ev = rk_pipeline_events_t()
        rk_pipeline_mic(p, index, &ev)
        return PipelineEvents(ev)
    }

    public var q: Quaternion { p.pointee.orient.q }

    /// The window of the last impact (valid after an event with windowReady).
    public var window: Window {
        let samples = withUnsafeBytes(of: &p.pointee.window.s) { Array($0.bindMemory(to: Sample.self)) }
        return Window(firstIndex: p.pointee.window.first_index, samples: samples, missing: Int(p.pointee.window.missing),
                      saturation: p.pointee.window.saturation)
    }
}
