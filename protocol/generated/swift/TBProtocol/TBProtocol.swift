// GENERATED, DO NOT EDIT. Source: protocol/racket.proto.yaml
// schema sha256 7bd8a87cdeaf6b6f2acd9c9638b3c4905b9d160a8f177fabed51387970a401f2
// Regenerate with `make protocol`.

public enum TBProto {
    public static let major = 2
    public static let minor = 1
    public static let schemaSHA256 = "7bd8a87cdeaf6b6f2acd9c9638b3c4905b9d160a8f177fabed51387970a401f2"
    public static let mtuPayload = 182
}

public struct ProtoError: Error, Equatable, CustomStringConvertible {
    /// Matches the C tb_err_t name without TB_ (for example "ERR_SHORT").
    public let code: String
    public init(_ code: String) { self.code = code }
    public var description: String { code }
}

struct _W {
    var bytes: [UInt8] = []
    mutating func u8(_ v: UInt8) { bytes.append(v) }
    mutating func u16(_ v: UInt16) { for i in 0..<2 { bytes.append(UInt8(truncatingIfNeeded: v >> (8 * i))) } }
    mutating func u32(_ v: UInt32) { for i in 0..<4 { bytes.append(UInt8(truncatingIfNeeded: v >> (8 * i))) } }
    mutating func u64(_ v: UInt64) { for i in 0..<8 { bytes.append(UInt8(truncatingIfNeeded: v >> (8 * i))) } }
    mutating func f32(_ v: Float) { u32(v.bitPattern) }
    mutating func bool(_ v: Bool) { u8(v ? 1 : 0) }
}

struct _R {
    let b: [UInt8]
    var n = 0
    init(_ b: [UInt8]) { self.b = b }
    mutating func take(_ k: Int) throws -> UInt64 {
        guard b.count - n >= k else { throw ProtoError("ERR_SHORT") }
        var x: UInt64 = 0
        for i in 0..<k { x |= UInt64(b[n + i]) << (8 * UInt64(i)) }
        n += k
        return x
    }
    mutating func u8() throws -> UInt8 { UInt8(try take(1)) }
    mutating func u16() throws -> UInt16 { UInt16(try take(2)) }
    mutating func u32() throws -> UInt32 { UInt32(try take(4)) }
    mutating func u64() throws -> UInt64 { try take(8) }
    mutating func f32() throws -> Float { Float(bitPattern: try u32()) }
    mutating func bool() throws -> Bool {
        let v = try u8()
        guard v <= 1 else { throw ProtoError("ERR_BOOL") }
        return v == 1
    }
    func end() throws { guard n == b.count else { throw ProtoError("ERR_LONG") } }
}

@inline(__always) func _si<T: BinaryInteger>(_ raw: T, _ scale: Float) -> Float { Float(raw) * scale }

func _q(_ value: Float, _ scale: Float, _ lo: Float, _ hi: Float) throws -> Int64 {
    var q = value / scale
    guard !q.isNaN else { throw ProtoError("ERR_RANGE") }
    q += q >= 0 ? 0.5 : -0.5
    guard q > lo - 1, q < hi + 1 else { throw ProtoError("ERR_RANGE") }
    return Int64(q)
}

public enum StrokeType: UInt8, Equatable, Sendable, CaseIterable {
    case forehand = 0
    case backhand = 1
    case serve = 2
    case volley = 3
    case unknown = 255
}

public enum SpinType: UInt8, Equatable, Sendable, CaseIterable {
    case topspin = 0
    case flat = 1
    case slice = 2
    case unknown = 255
}

public enum Detector: UInt8, Equatable, Sendable, CaseIterable {
    case highgJump = 0
    case micConfirmed = 1
}

public enum Mode: UInt8, Equatable, Sendable, CaseIterable {
    case production = 0
    case rawDebug = 1
}

public enum TapGesture: UInt8, Equatable, Sendable, CaseIterable {
    case single = 1
    case double = 2
    case triple = 3
}

public enum TapSide: UInt8, Equatable, Sendable, CaseIterable {
    case unknown = 0
    case face = 1
    case edge = 2
}

public enum Handedness: UInt8, Equatable, Sendable, CaseIterable {
    case right = 0
    case left = 1
}

public enum Provenance: UInt8, Equatable, Sendable, CaseIterable {
    case measured = 0
    case fitted = 1
    case assumed = 2
}

public enum ResetReason: UInt8, Equatable, Sendable, CaseIterable {
    case unknown = 0
    case powerOn = 1
    case external = 2
    case software = 3
    case panic = 4
    case intWatchdog = 5
    case taskWatchdog = 6
    case otherWatchdog = 7
    case deepSleep = 8
    case brownout = 9
}

public enum CommandResult: UInt8, Equatable, Sendable, CaseIterable {
    case ok = 0
    case badVersion = 1
    case outOfRange = 2
    case busy = 3
    case unknownShot = 4
    case invalidState = 5
    case storageError = 6
}

public struct Sample9: Equatable, Sendable {
    public var ax: Float  // m/s2
    public var ay: Float  // m/s2
    public var az: Float  // m/s2
    public var gx: Float  // rad/s
    public var gy: Float  // rad/s
    public var gz: Float  // rad/s
    public var hx: Float  // m/s2
    public var hy: Float  // m/s2
    public var hz: Float  // m/s2
    public init(ax: Float = 0, ay: Float = 0, az: Float = 0, gx: Float = 0, gy: Float = 0, gz: Float = 0, hx: Float = 0, hy: Float = 0, hz: Float = 0) {
        self.ax = ax
        self.ay = ay
        self.az = az
        self.gx = gx
        self.gy = gy
        self.gz = gz
        self.hx = hx
        self.hy = hy
        self.hz = hz
    }
}

func _encSample9(_ w: inout _W, _ v: Sample9, _ sc: [String: Float]) throws {
    w.u16(UInt16(bitPattern: Int16(try _q(v.ax, sc["accel_scale"]!, -32768, 32767))))
    w.u16(UInt16(bitPattern: Int16(try _q(v.ay, sc["accel_scale"]!, -32768, 32767))))
    w.u16(UInt16(bitPattern: Int16(try _q(v.az, sc["accel_scale"]!, -32768, 32767))))
    w.u16(UInt16(bitPattern: Int16(try _q(v.gx, sc["gyro_scale"]!, -32768, 32767))))
    w.u16(UInt16(bitPattern: Int16(try _q(v.gy, sc["gyro_scale"]!, -32768, 32767))))
    w.u16(UInt16(bitPattern: Int16(try _q(v.gz, sc["gyro_scale"]!, -32768, 32767))))
    w.u16(UInt16(bitPattern: Int16(try _q(v.hx, sc["highg_scale"]!, -32768, 32767))))
    w.u16(UInt16(bitPattern: Int16(try _q(v.hy, sc["highg_scale"]!, -32768, 32767))))
    w.u16(UInt16(bitPattern: Int16(try _q(v.hz, sc["highg_scale"]!, -32768, 32767))))
}

func _decSample9(_ r: inout _R, _ sc: [String: Float]) throws -> Sample9 {
    let v1_ax = _si(Int16(bitPattern: try r.u16()), sc["accel_scale"]!)
    let v2_ay = _si(Int16(bitPattern: try r.u16()), sc["accel_scale"]!)
    let v3_az = _si(Int16(bitPattern: try r.u16()), sc["accel_scale"]!)
    let v4_gx = _si(Int16(bitPattern: try r.u16()), sc["gyro_scale"]!)
    let v5_gy = _si(Int16(bitPattern: try r.u16()), sc["gyro_scale"]!)
    let v6_gz = _si(Int16(bitPattern: try r.u16()), sc["gyro_scale"]!)
    let v7_hx = _si(Int16(bitPattern: try r.u16()), sc["highg_scale"]!)
    let v8_hy = _si(Int16(bitPattern: try r.u16()), sc["highg_scale"]!)
    let v9_hz = _si(Int16(bitPattern: try r.u16()), sc["highg_scale"]!)
    return Sample9(ax: v1_ax, ay: v2_ay, az: v3_az, gx: v4_gx, gy: v5_gy, gz: v6_gz, hx: v7_hx, hy: v8_hy, hz: v9_hz)
}

public struct ShotSummaryTimeBootRelative: Equatable, Sendable {
    public var uptimeMs: UInt32  // ms
    public init(uptimeMs: UInt32 = 0) {
        self.uptimeMs = uptimeMs
    }
}

public struct ShotSummaryTimeWallClock: Equatable, Sendable {
    public var unixMs: UInt64  // ms
    public init(unixMs: UInt64 = 0) {
        self.unixMs = unixMs
    }
}

public enum ShotSummaryTime: Equatable, Sendable {
    case bootRelative(_ value: ShotSummaryTimeBootRelative)
    case wallClock(_ value: ShotSummaryTimeWallClock)
}

public struct ShotSummaryAnalysisAvailable: Equatable, Sendable {
    public var stroke: StrokeType
    public var spinType: SpinType
    public var swingSpeed: Float  // m/s
    public var ballSpeed: Float  // m/s, estimate
    public var ballSpin: Float  // rad/s, estimate
    public var faceAngle: Float  // rad
    public var swingPath: Float  // rad
    public var impactAlong: Float  // m, estimate
    public var impactAcross: Float  // m, estimate
    public init(stroke: StrokeType = .forehand, spinType: SpinType = .topspin, swingSpeed: Float = 0, ballSpeed: Float = 0, ballSpin: Float = 0, faceAngle: Float = 0, swingPath: Float = 0, impactAlong: Float = 0, impactAcross: Float = 0) {
        self.stroke = stroke
        self.spinType = spinType
        self.swingSpeed = swingSpeed
        self.ballSpeed = ballSpeed
        self.ballSpin = ballSpin
        self.faceAngle = faceAngle
        self.swingPath = swingPath
        self.impactAlong = impactAlong
        self.impactAcross = impactAcross
    }
}

public enum ShotSummaryAnalysis: Equatable, Sendable {
    case notAvailable
    case available(_ value: ShotSummaryAnalysisAvailable)
}

public struct ShotSummarySweetAvailable: Equatable, Sendable {
    public var isSweet: Bool
    public var towardFrame: UInt8  // percent
    public var loudness: Float  // dBFS
    public init(isSweet: Bool = false, towardFrame: UInt8 = 0, loudness: Float = 0) {
        self.isSweet = isSweet
        self.towardFrame = towardFrame
        self.loudness = loudness
    }
}

public enum ShotSummarySweet: Equatable, Sendable {
    case notAvailable
    case available(_ value: ShotSummarySweetAvailable)
}

public struct ShotSummary: Equatable, Sendable {
    /// Sent first for every hit; the window follows as WindowChunks. Resent until AckShot. (characteristic "shots").
    public static let id: UInt8 = 0x01
    public static let maxSize = 57
    public var shotId: UInt32
    public var time: ShotSummaryTime
    public var detector: Detector
    public var analysis: ShotSummaryAnalysis
    public var accelSaturated: Bool
    public var gyroSaturated: Bool
    public var highgSaturated: Bool
    public var micClipped: Bool
    public var sweet: ShotSummarySweet
    public var sampleRate: UInt16  // Hz
    public var windowSamples: UInt16
    public var impactIndex: UInt16
    public var windowChunks: UInt8
    public var windowGap: Bool
    public var configCrc: UInt32
    public var computeUs: UInt32  // us
    public init(shotId: UInt32 = 0, time: ShotSummaryTime = .bootRelative(ShotSummaryTimeBootRelative()), detector: Detector = .highgJump, analysis: ShotSummaryAnalysis = .notAvailable, accelSaturated: Bool = false, gyroSaturated: Bool = false, highgSaturated: Bool = false, micClipped: Bool = false, sweet: ShotSummarySweet = .notAvailable, sampleRate: UInt16 = 0, windowSamples: UInt16 = 0, impactIndex: UInt16 = 0, windowChunks: UInt8 = 0, windowGap: Bool = false, configCrc: UInt32 = 0, computeUs: UInt32 = 0) {
        self.shotId = shotId
        self.time = time
        self.detector = detector
        self.analysis = analysis
        self.accelSaturated = accelSaturated
        self.gyroSaturated = gyroSaturated
        self.highgSaturated = highgSaturated
        self.micClipped = micClipped
        self.sweet = sweet
        self.sampleRate = sampleRate
        self.windowSamples = windowSamples
        self.impactIndex = impactIndex
        self.windowChunks = windowChunks
        self.windowGap = windowGap
        self.configCrc = configCrc
        self.computeUs = computeUs
    }
}

extension ShotSummary {
    public func encode() throws -> [UInt8] {
        var w = _W()
        w.u8(Self.id)
        w.u32(self.shotId)
        switch self.time {
        case .bootRelative(let c):
            w.u8(0)
            w.u32(c.uptimeMs)
        case .wallClock(let c):
            w.u8(1)
            w.u64(c.unixMs)
        }
        w.u8(self.detector.rawValue)
        switch self.analysis {
        case .notAvailable:
            w.u8(0)
        case .available(let c):
            w.u8(1)
            w.u8(c.stroke.rawValue)
            w.u8(c.spinType.rawValue)
            w.u16(UInt16(bitPattern: Int16(try _q(c.swingSpeed, Float(0.01), -32768, 32767))))
            w.u16(UInt16(bitPattern: Int16(try _q(c.ballSpeed, Float(0.01), -32768, 32767))))
            w.u16(UInt16(bitPattern: Int16(try _q(c.ballSpin, Float(0.1), -32768, 32767))))
            w.u16(UInt16(bitPattern: Int16(try _q(c.faceAngle, Float(0.0001), -32768, 32767))))
            w.u16(UInt16(bitPattern: Int16(try _q(c.swingPath, Float(0.0001), -32768, 32767))))
            w.u16(UInt16(bitPattern: Int16(try _q(c.impactAlong, Float(0.0001), -32768, 32767))))
            w.u16(UInt16(bitPattern: Int16(try _q(c.impactAcross, Float(0.0001), -32768, 32767))))
        }
        w.bool(self.accelSaturated)
        w.bool(self.gyroSaturated)
        w.bool(self.highgSaturated)
        w.bool(self.micClipped)
        switch self.sweet {
        case .notAvailable:
            w.u8(0)
        case .available(let c):
            w.u8(1)
            w.bool(c.isSweet)
            w.u8(c.towardFrame)
            w.u16(UInt16(bitPattern: Int16(try _q(c.loudness, Float(0.01), -32768, 32767))))
        }
        w.u16(self.sampleRate)
        w.u16(self.windowSamples)
        w.u16(self.impactIndex)
        w.u8(self.windowChunks)
        w.bool(self.windowGap)
        w.u32(self.configCrc)
        w.u32(self.computeUs)
        return w.bytes
    }

    public static func decode(_ buf: [UInt8]) throws -> Self {
        var r = _R(buf)
        guard try r.u8() == id else { throw ProtoError("ERR_ID") }
        let v10_shotId = try r.u32()
        let v11_time: ShotSummaryTime
        switch try r.u8() {
        case 0:
            let v12_uptimeMs = try r.u32()
            v11_time = .bootRelative(ShotSummaryTimeBootRelative(uptimeMs: v12_uptimeMs))
        case 1:
            let v13_unixMs = try r.u64()
            v11_time = .wallClock(ShotSummaryTimeWallClock(unixMs: v13_unixMs))
        default: throw ProtoError("ERR_TAG")
        }
        let v14_detector = try { let raw = try r.u8(); guard let v = Detector(rawValue: raw) else { throw ProtoError("ERR_ENUM") }; return v }()
        let v15_analysis: ShotSummaryAnalysis
        switch try r.u8() {
        case 0:
            v15_analysis = .notAvailable
        case 1:
            let v16_stroke = try { let raw = try r.u8(); guard let v = StrokeType(rawValue: raw) else { throw ProtoError("ERR_ENUM") }; return v }()
            let v17_spinType = try { let raw = try r.u8(); guard let v = SpinType(rawValue: raw) else { throw ProtoError("ERR_ENUM") }; return v }()
            let v18_swingSpeed = _si(Int16(bitPattern: try r.u16()), Float(0.01))
            let v19_ballSpeed = _si(Int16(bitPattern: try r.u16()), Float(0.01))
            let v20_ballSpin = _si(Int16(bitPattern: try r.u16()), Float(0.1))
            let v21_faceAngle = _si(Int16(bitPattern: try r.u16()), Float(0.0001))
            let v22_swingPath = _si(Int16(bitPattern: try r.u16()), Float(0.0001))
            let v23_impactAlong = _si(Int16(bitPattern: try r.u16()), Float(0.0001))
            let v24_impactAcross = _si(Int16(bitPattern: try r.u16()), Float(0.0001))
            v15_analysis = .available(ShotSummaryAnalysisAvailable(stroke: v16_stroke, spinType: v17_spinType, swingSpeed: v18_swingSpeed, ballSpeed: v19_ballSpeed, ballSpin: v20_ballSpin, faceAngle: v21_faceAngle, swingPath: v22_swingPath, impactAlong: v23_impactAlong, impactAcross: v24_impactAcross))
        default: throw ProtoError("ERR_TAG")
        }
        let v25_accelSaturated = try r.bool()
        let v26_gyroSaturated = try r.bool()
        let v27_highgSaturated = try r.bool()
        let v28_micClipped = try r.bool()
        let v29_sweet: ShotSummarySweet
        switch try r.u8() {
        case 0:
            v29_sweet = .notAvailable
        case 1:
            let v30_isSweet = try r.bool()
            let v31_towardFrame = try r.u8()
            let v32_loudness = _si(Int16(bitPattern: try r.u16()), Float(0.01))
            v29_sweet = .available(ShotSummarySweetAvailable(isSweet: v30_isSweet, towardFrame: v31_towardFrame, loudness: v32_loudness))
        default: throw ProtoError("ERR_TAG")
        }
        let v33_sampleRate = try r.u16()
        let v34_windowSamples = try r.u16()
        let v35_impactIndex = try r.u16()
        let v36_windowChunks = try r.u8()
        let v37_windowGap = try r.bool()
        let v38_configCrc = try r.u32()
        let v39_computeUs = try r.u32()
        try r.end()
        return Self(shotId: v10_shotId, time: v11_time, detector: v14_detector, analysis: v15_analysis, accelSaturated: v25_accelSaturated, gyroSaturated: v26_gyroSaturated, highgSaturated: v27_highgSaturated, micClipped: v28_micClipped, sweet: v29_sweet, sampleRate: v33_sampleRate, windowSamples: v34_windowSamples, impactIndex: v35_impactIndex, windowChunks: v36_windowChunks, windowGap: v37_windowGap, configCrc: v38_configCrc, computeUs: v39_computeUs)
    }
}

public struct WindowChunk: Equatable, Sendable {
    /// Part of a shot's 448-sample window. Every chunk states its own scales. (characteristic "shots").
    public static let id: UInt8 = 0x02
    public static let maxSize = 165
    public var shotId: UInt32
    public var index: UInt8
    public var firstSample: UInt16
    public var accelScale: Float  // m/s2/count
    public var gyroScale: Float  // rad/s/count
    public var highgScale: Float  // m/s2/count
    public var samples: [Sample9]
    public init(shotId: UInt32 = 0, index: UInt8 = 0, firstSample: UInt16 = 0, accelScale: Float = 0, gyroScale: Float = 0, highgScale: Float = 0, samples: [Sample9] = []) {
        self.shotId = shotId
        self.index = index
        self.firstSample = firstSample
        self.accelScale = accelScale
        self.gyroScale = gyroScale
        self.highgScale = highgScale
        self.samples = samples
    }
}

extension WindowChunk {
    public func encode() throws -> [UInt8] {
        var w = _W()
        w.u8(Self.id)
        w.u32(self.shotId)
        w.u8(self.index)
        w.u16(self.firstSample)
        w.f32(self.accelScale)
        w.f32(self.gyroScale)
        w.f32(self.highgScale)
        guard self.samples.count <= 8 else { throw ProtoError("ERR_COUNT") }
        w.u8(UInt8(self.samples.count))
        for x in self.samples {
            try _encSample9(&w, x, ["accel_scale": self.accelScale, "gyro_scale": self.gyroScale, "highg_scale": self.highgScale])
        }
        return w.bytes
    }

    public static func decode(_ buf: [UInt8]) throws -> Self {
        var r = _R(buf)
        guard try r.u8() == id else { throw ProtoError("ERR_ID") }
        let v40_shotId = try r.u32()
        let v41_index = try r.u8()
        let v42_firstSample = try r.u16()
        let v43_accelScale = try r.f32()
        let v44_gyroScale = try r.f32()
        let v45_highgScale = try r.f32()
        let v47_n = Int(try r.u8())
        guard v47_n <= 8 else { throw ProtoError("ERR_COUNT") }
        var v46_samples: [Sample9] = []
        v46_samples.reserveCapacity(v47_n)
        for _ in 0..<v47_n { v46_samples.append(try _decSample9(&r, ["accel_scale": v43_accelScale, "gyro_scale": v44_gyroScale, "highg_scale": v45_highgScale])) }
        try r.end()
        return Self(shotId: v40_shotId, index: v41_index, firstSample: v42_firstSample, accelScale: v43_accelScale, gyroScale: v44_gyroScale, highgScale: v45_highgScale, samples: v46_samples)
    }
}

public struct RawBlock: Equatable, Sendable {
    /// Debug mode only (raw_debug). Up to 8 consecutive samples starting at the running sample index first_sample, in raw counts with their scales. Blocks are not in time order: after each shot the racket sends the samples nearest the impact first, alternating before and after, then outward until the next shot (middle out). Best effort, never acknowledged or resent. gaps_total counts the samples the racket wanted to send but did not, since boot. (characteristic "shots").
    public static let id: UInt8 = 0x03
    public static let maxSize = 170
    public var seq: UInt32
    public var firstSample: UInt32
    public var gapsTotal: UInt32
    public var accelScale: Float  // m/s2/count
    public var gyroScale: Float  // rad/s/count
    public var highgScale: Float  // m/s2/count
    public var samples: [Sample9]
    public init(seq: UInt32 = 0, firstSample: UInt32 = 0, gapsTotal: UInt32 = 0, accelScale: Float = 0, gyroScale: Float = 0, highgScale: Float = 0, samples: [Sample9] = []) {
        self.seq = seq
        self.firstSample = firstSample
        self.gapsTotal = gapsTotal
        self.accelScale = accelScale
        self.gyroScale = gyroScale
        self.highgScale = highgScale
        self.samples = samples
    }
}

extension RawBlock {
    public func encode() throws -> [UInt8] {
        var w = _W()
        w.u8(Self.id)
        w.u32(self.seq)
        w.u32(self.firstSample)
        w.u32(self.gapsTotal)
        w.f32(self.accelScale)
        w.f32(self.gyroScale)
        w.f32(self.highgScale)
        guard self.samples.count <= 8 else { throw ProtoError("ERR_COUNT") }
        w.u8(UInt8(self.samples.count))
        for x in self.samples {
            try _encSample9(&w, x, ["accel_scale": self.accelScale, "gyro_scale": self.gyroScale, "highg_scale": self.highgScale])
        }
        return w.bytes
    }

    public static func decode(_ buf: [UInt8]) throws -> Self {
        var r = _R(buf)
        guard try r.u8() == id else { throw ProtoError("ERR_ID") }
        let v48_seq = try r.u32()
        let v49_firstSample = try r.u32()
        let v50_gapsTotal = try r.u32()
        let v51_accelScale = try r.f32()
        let v52_gyroScale = try r.f32()
        let v53_highgScale = try r.f32()
        let v55_n = Int(try r.u8())
        guard v55_n <= 8 else { throw ProtoError("ERR_COUNT") }
        var v54_samples: [Sample9] = []
        v54_samples.reserveCapacity(v55_n)
        for _ in 0..<v55_n { v54_samples.append(try _decSample9(&r, ["accel_scale": v51_accelScale, "gyro_scale": v52_gyroScale, "highg_scale": v53_highgScale])) }
        try r.end()
        return Self(seq: v48_seq, firstSample: v49_firstSample, gapsTotal: v50_gapsTotal, accelScale: v51_accelScale, gyroScale: v52_gyroScale, highgScale: v53_highgScale, samples: v54_samples)
    }
}

public struct TapEvent: Equatable, Sendable {
    /// TapEvent (characteristic "shots").
    public static let id: UInt8 = 0x04
    public static let maxSize = 11
    public var tapId: UInt32
    public var gesture: TapGesture
    public var side: TapSide
    public var uptimeMs: UInt32  // ms
    public init(tapId: UInt32 = 0, gesture: TapGesture = .single, side: TapSide = .unknown, uptimeMs: UInt32 = 0) {
        self.tapId = tapId
        self.gesture = gesture
        self.side = side
        self.uptimeMs = uptimeMs
    }
}

extension TapEvent {
    public func encode() throws -> [UInt8] {
        var w = _W()
        w.u8(Self.id)
        w.u32(self.tapId)
        w.u8(self.gesture.rawValue)
        w.u8(self.side.rawValue)
        w.u32(self.uptimeMs)
        return w.bytes
    }

    public static func decode(_ buf: [UInt8]) throws -> Self {
        var r = _R(buf)
        guard try r.u8() == id else { throw ProtoError("ERR_ID") }
        let v56_tapId = try r.u32()
        let v57_gesture = try { let raw = try r.u8(); guard let v = TapGesture(rawValue: raw) else { throw ProtoError("ERR_ENUM") }; return v }()
        let v58_side = try { let raw = try r.u8(); guard let v = TapSide(rawValue: raw) else { throw ProtoError("ERR_ENUM") }; return v }()
        let v59_uptimeMs = try r.u32()
        try r.end()
        return Self(tapId: v56_tapId, gesture: v57_gesture, side: v58_side, uptimeMs: v59_uptimeMs)
    }
}

public struct Pose: Equatable, Sendable {
    /// Racket orientation (racket frame relative to a gravity-aligned world frame). (characteristic "pose").
    public static let id: UInt8 = 0x10
    public static let maxSize = 15
    public var seq: UInt16
    public var uptimeMs: UInt32  // ms
    public var q: [Float]  // ratio
    public init(seq: UInt16 = 0, uptimeMs: UInt32 = 0, q: [Float] = []) {
        self.seq = seq
        self.uptimeMs = uptimeMs
        self.q = q
    }
}

extension Pose {
    public func encode() throws -> [UInt8] {
        var w = _W()
        w.u8(Self.id)
        w.u16(self.seq)
        w.u32(self.uptimeMs)
        guard self.q.count == 4 else { throw ProtoError("ERR_COUNT") }
        for x in self.q {
            w.u16(UInt16(bitPattern: Int16(try _q(x, Float(3.051850947599719e-05), -32768, 32767))))
        }
        return w.bytes
    }

    public static func decode(_ buf: [UInt8]) throws -> Self {
        var r = _R(buf)
        guard try r.u8() == id else { throw ProtoError("ERR_ID") }
        let v60_seq = try r.u16()
        let v61_uptimeMs = try r.u32()
        let v63_n = 4
        var v62_q: [Float] = []
        v62_q.reserveCapacity(v63_n)
        for _ in 0..<v63_n { v62_q.append(_si(Int16(bitPattern: try r.u16()), Float(3.051850947599719e-05))) }
        try r.end()
        return Self(seq: v60_seq, uptimeMs: v61_uptimeMs, q: v62_q)
    }
}

public struct StatusBatteryFitted: Equatable, Sendable {
    public var voltage: Float  // V
    public init(voltage: Float = 0) {
        self.voltage = voltage
    }
}

public enum StatusBattery: Equatable, Sendable {
    case notFitted
    case fitted(_ value: StatusBatteryFitted)
}

public struct Status: Equatable, Sendable {
    /// Status (characteristic "status").
    public static let id: UInt8 = 0x20
    public static let maxSize = 66
    public var fwMajor: UInt8
    public var fwMinor: UInt8
    public var fwPatch: UInt8
    public var protocolMajor: UInt8
    public var protocolMinor: UInt8
    public var coreVersion: UInt32
    public var mode: Mode
    public var resetReason: ResetReason
    public var uptimeMs: UInt32  // ms
    public var timeSet: Bool
    public var battery: StatusBattery
    public var imuOk: Bool
    public var imuReinitCount: UInt16
    public var micOk: Bool
    public var accelFullScale: Float  // m/s2
    public var gyroFullScale: Float  // rad/s
    public var highgFullScale: Float  // m/s2
    public var sampleGapCount: UInt32
    public var fifoOverrunCount: UInt32
    public var worstFifoLatencyUs: UInt16  // us
    public var backlogRam: UInt8
    public var backlogFlash: UInt16
    public var backlogDropped: UInt32
    public var backlogCrcErrors: UInt16
    public var lastComputeUs: UInt32  // us
    public var bleQueueDepth: UInt8
    public var bleQueueMax: UInt8
    public var configCrc: UInt32
    public var crashLogAvailable: Bool
    public init(fwMajor: UInt8 = 0, fwMinor: UInt8 = 0, fwPatch: UInt8 = 0, protocolMajor: UInt8 = 0, protocolMinor: UInt8 = 0, coreVersion: UInt32 = 0, mode: Mode = .production, resetReason: ResetReason = .unknown, uptimeMs: UInt32 = 0, timeSet: Bool = false, battery: StatusBattery = .notFitted, imuOk: Bool = false, imuReinitCount: UInt16 = 0, micOk: Bool = false, accelFullScale: Float = 0, gyroFullScale: Float = 0, highgFullScale: Float = 0, sampleGapCount: UInt32 = 0, fifoOverrunCount: UInt32 = 0, worstFifoLatencyUs: UInt16 = 0, backlogRam: UInt8 = 0, backlogFlash: UInt16 = 0, backlogDropped: UInt32 = 0, backlogCrcErrors: UInt16 = 0, lastComputeUs: UInt32 = 0, bleQueueDepth: UInt8 = 0, bleQueueMax: UInt8 = 0, configCrc: UInt32 = 0, crashLogAvailable: Bool = false) {
        self.fwMajor = fwMajor
        self.fwMinor = fwMinor
        self.fwPatch = fwPatch
        self.protocolMajor = protocolMajor
        self.protocolMinor = protocolMinor
        self.coreVersion = coreVersion
        self.mode = mode
        self.resetReason = resetReason
        self.uptimeMs = uptimeMs
        self.timeSet = timeSet
        self.battery = battery
        self.imuOk = imuOk
        self.imuReinitCount = imuReinitCount
        self.micOk = micOk
        self.accelFullScale = accelFullScale
        self.gyroFullScale = gyroFullScale
        self.highgFullScale = highgFullScale
        self.sampleGapCount = sampleGapCount
        self.fifoOverrunCount = fifoOverrunCount
        self.worstFifoLatencyUs = worstFifoLatencyUs
        self.backlogRam = backlogRam
        self.backlogFlash = backlogFlash
        self.backlogDropped = backlogDropped
        self.backlogCrcErrors = backlogCrcErrors
        self.lastComputeUs = lastComputeUs
        self.bleQueueDepth = bleQueueDepth
        self.bleQueueMax = bleQueueMax
        self.configCrc = configCrc
        self.crashLogAvailable = crashLogAvailable
    }
}

extension Status {
    public func encode() throws -> [UInt8] {
        var w = _W()
        w.u8(Self.id)
        w.u8(self.fwMajor)
        w.u8(self.fwMinor)
        w.u8(self.fwPatch)
        w.u8(self.protocolMajor)
        w.u8(self.protocolMinor)
        w.u32(self.coreVersion)
        w.u8(self.mode.rawValue)
        w.u8(self.resetReason.rawValue)
        w.u32(self.uptimeMs)
        w.bool(self.timeSet)
        switch self.battery {
        case .notFitted:
            w.u8(0)
        case .fitted(let c):
            w.u8(1)
            w.u16(UInt16(try _q(c.voltage, Float(0.001), 0, 65535)))
        }
        w.bool(self.imuOk)
        w.u16(self.imuReinitCount)
        w.bool(self.micOk)
        w.f32(self.accelFullScale)
        w.f32(self.gyroFullScale)
        w.f32(self.highgFullScale)
        w.u32(self.sampleGapCount)
        w.u32(self.fifoOverrunCount)
        w.u16(self.worstFifoLatencyUs)
        w.u8(self.backlogRam)
        w.u16(self.backlogFlash)
        w.u32(self.backlogDropped)
        w.u16(self.backlogCrcErrors)
        w.u32(self.lastComputeUs)
        w.u8(self.bleQueueDepth)
        w.u8(self.bleQueueMax)
        w.u32(self.configCrc)
        w.bool(self.crashLogAvailable)
        return w.bytes
    }

    public static func decode(_ buf: [UInt8]) throws -> Self {
        var r = _R(buf)
        guard try r.u8() == id else { throw ProtoError("ERR_ID") }
        let v64_fwMajor = try r.u8()
        let v65_fwMinor = try r.u8()
        let v66_fwPatch = try r.u8()
        let v67_protocolMajor = try r.u8()
        let v68_protocolMinor = try r.u8()
        let v69_coreVersion = try r.u32()
        let v70_mode = try { let raw = try r.u8(); guard let v = Mode(rawValue: raw) else { throw ProtoError("ERR_ENUM") }; return v }()
        let v71_resetReason = try { let raw = try r.u8(); guard let v = ResetReason(rawValue: raw) else { throw ProtoError("ERR_ENUM") }; return v }()
        let v72_uptimeMs = try r.u32()
        let v73_timeSet = try r.bool()
        let v74_battery: StatusBattery
        switch try r.u8() {
        case 0:
            v74_battery = .notFitted
        case 1:
            let v75_voltage = _si(try r.u16(), Float(0.001))
            v74_battery = .fitted(StatusBatteryFitted(voltage: v75_voltage))
        default: throw ProtoError("ERR_TAG")
        }
        let v76_imuOk = try r.bool()
        let v77_imuReinitCount = try r.u16()
        let v78_micOk = try r.bool()
        let v79_accelFullScale = try r.f32()
        let v80_gyroFullScale = try r.f32()
        let v81_highgFullScale = try r.f32()
        let v82_sampleGapCount = try r.u32()
        let v83_fifoOverrunCount = try r.u32()
        let v84_worstFifoLatencyUs = try r.u16()
        let v85_backlogRam = try r.u8()
        let v86_backlogFlash = try r.u16()
        let v87_backlogDropped = try r.u32()
        let v88_backlogCrcErrors = try r.u16()
        let v89_lastComputeUs = try r.u32()
        let v90_bleQueueDepth = try r.u8()
        let v91_bleQueueMax = try r.u8()
        let v92_configCrc = try r.u32()
        let v93_crashLogAvailable = try r.bool()
        try r.end()
        return Self(fwMajor: v64_fwMajor, fwMinor: v65_fwMinor, fwPatch: v66_fwPatch, protocolMajor: v67_protocolMajor, protocolMinor: v68_protocolMinor, coreVersion: v69_coreVersion, mode: v70_mode, resetReason: v71_resetReason, uptimeMs: v72_uptimeMs, timeSet: v73_timeSet, battery: v74_battery, imuOk: v76_imuOk, imuReinitCount: v77_imuReinitCount, micOk: v78_micOk, accelFullScale: v79_accelFullScale, gyroFullScale: v80_gyroFullScale, highgFullScale: v81_highgFullScale, sampleGapCount: v82_sampleGapCount, fifoOverrunCount: v83_fifoOverrunCount, worstFifoLatencyUs: v84_worstFifoLatencyUs, backlogRam: v85_backlogRam, backlogFlash: v86_backlogFlash, backlogDropped: v87_backlogDropped, backlogCrcErrors: v88_backlogCrcErrors, lastComputeUs: v89_lastComputeUs, bleQueueDepth: v90_bleQueueDepth, bleQueueMax: v91_bleQueueMax, configCrc: v92_configCrc, crashLogAvailable: v93_crashLogAvailable)
    }
}

public struct CommandResponse: Equatable, Sendable {
    /// CommandResponse (characteristic "status").
    public static let id: UInt8 = 0x21
    public static let maxSize = 4
    public var seq: UInt8
    public var commandId: UInt8
    public var result: CommandResult
    public init(seq: UInt8 = 0, commandId: UInt8 = 0, result: CommandResult = .ok) {
        self.seq = seq
        self.commandId = commandId
        self.result = result
    }
}

extension CommandResponse {
    public func encode() throws -> [UInt8] {
        var w = _W()
        w.u8(Self.id)
        w.u8(self.seq)
        w.u8(self.commandId)
        w.u8(self.result.rawValue)
        return w.bytes
    }

    public static func decode(_ buf: [UInt8]) throws -> Self {
        var r = _R(buf)
        guard try r.u8() == id else { throw ProtoError("ERR_ID") }
        let v94_seq = try r.u8()
        let v95_commandId = try r.u8()
        let v96_result = try { let raw = try r.u8(); guard let v = CommandResult(rawValue: raw) else { throw ProtoError("ERR_ENUM") }; return v }()
        try r.end()
        return Self(seq: v94_seq, commandId: v95_commandId, result: v96_result)
    }
}

public struct CrashLogEntryRecord: Equatable, Sendable {
    public var reason: ResetReason
    public var taskName: [UInt8]
    public var pc: UInt32
    public var uptimeMs: UInt32  // ms
    public var bootCount: UInt32
    public init(reason: ResetReason = .unknown, taskName: [UInt8] = [], pc: UInt32 = 0, uptimeMs: UInt32 = 0, bootCount: UInt32 = 0) {
        self.reason = reason
        self.taskName = taskName
        self.pc = pc
        self.uptimeMs = uptimeMs
        self.bootCount = bootCount
    }
}

public enum CrashLogEntry: Equatable, Sendable {
    case empty
    case record(_ value: CrashLogEntryRecord)
}

public struct CrashLog: Equatable, Sendable {
    /// CrashLog (characteristic "status").
    public static let id: UInt8 = 0x22
    public static let maxSize = 31
    public var entry: CrashLogEntry
    public init(entry: CrashLogEntry = .empty) {
        self.entry = entry
    }
}

extension CrashLog {
    public func encode() throws -> [UInt8] {
        var w = _W()
        w.u8(Self.id)
        switch self.entry {
        case .empty:
            w.u8(0)
        case .record(let c):
            w.u8(1)
            w.u8(c.reason.rawValue)
            guard c.taskName.count == 16 else { throw ProtoError("ERR_COUNT") }
            for x in c.taskName {
                w.u8(x)
            }
            w.u32(c.pc)
            w.u32(c.uptimeMs)
            w.u32(c.bootCount)
        }
        return w.bytes
    }

    public static func decode(_ buf: [UInt8]) throws -> Self {
        var r = _R(buf)
        guard try r.u8() == id else { throw ProtoError("ERR_ID") }
        let v97_entry: CrashLogEntry
        switch try r.u8() {
        case 0:
            v97_entry = .empty
        case 1:
            let v98_reason = try { let raw = try r.u8(); guard let v = ResetReason(rawValue: raw) else { throw ProtoError("ERR_ENUM") }; return v }()
            let v100_n = 16
            var v99_taskName: [UInt8] = []
            v99_taskName.reserveCapacity(v100_n)
            for _ in 0..<v100_n { v99_taskName.append(try r.u8()) }
            let v101_pc = try r.u32()
            let v102_uptimeMs = try r.u32()
            let v103_bootCount = try r.u32()
            v97_entry = .record(CrashLogEntryRecord(reason: v98_reason, taskName: v99_taskName, pc: v101_pc, uptimeMs: v102_uptimeMs, bootCount: v103_bootCount))
        default: throw ProtoError("ERR_TAG")
        }
        try r.end()
        return Self(entry: v97_entry)
    }
}

public struct SetTime: Equatable, Sendable {
    /// SetTime (characteristic "control").
    public static let id: UInt8 = 0x40
    public static let maxSize = 10
    public var seq: UInt8
    public var unixMs: UInt64  // ms
    public init(seq: UInt8 = 0, unixMs: UInt64 = 0) {
        self.seq = seq
        self.unixMs = unixMs
    }
}

extension SetTime {
    public func encode() throws -> [UInt8] {
        var w = _W()
        w.u8(Self.id)
        w.u8(self.seq)
        w.u64(self.unixMs)
        return w.bytes
    }

    public static func decode(_ buf: [UInt8]) throws -> Self {
        var r = _R(buf)
        guard try r.u8() == id else { throw ProtoError("ERR_ID") }
        let v104_seq = try r.u8()
        let v105_unixMs = try r.u64()
        try r.end()
        return Self(seq: v104_seq, unixMs: v105_unixMs)
    }
}

public struct SetShotConfig: Equatable, Sendable {
    /// Calibration + racket profile + handedness. Persisted in NVS by the racket. (characteristic "control").
    public static let id: UInt8 = 0x41
    public static let maxSize = 42
    public var seq: UInt8
    public var configVersion: UInt16
    public var sensorToRacket: [Float]  // ratio
    public var handedness: Handedness
    public var racketLength: Float  // m
    public var sweetSpotDistance: Float  // m
    public var swingRadius: Float  // m
    public var swingRadiusProvenance: Provenance
    public var gyroBias: [Float]  // rad/s
    public var accelBias: [Float]  // m/s2
    public init(seq: UInt8 = 0, configVersion: UInt16 = 0, sensorToRacket: [Float] = [], handedness: Handedness = .right, racketLength: Float = 0, sweetSpotDistance: Float = 0, swingRadius: Float = 0, swingRadiusProvenance: Provenance = .measured, gyroBias: [Float] = [], accelBias: [Float] = []) {
        self.seq = seq
        self.configVersion = configVersion
        self.sensorToRacket = sensorToRacket
        self.handedness = handedness
        self.racketLength = racketLength
        self.sweetSpotDistance = sweetSpotDistance
        self.swingRadius = swingRadius
        self.swingRadiusProvenance = swingRadiusProvenance
        self.gyroBias = gyroBias
        self.accelBias = accelBias
    }
}

extension SetShotConfig {
    public func encode() throws -> [UInt8] {
        var w = _W()
        w.u8(Self.id)
        w.u8(self.seq)
        w.u16(self.configVersion)
        guard self.sensorToRacket.count == 9 else { throw ProtoError("ERR_COUNT") }
        for x in self.sensorToRacket {
            w.u16(UInt16(bitPattern: Int16(try _q(x, Float(3.051850947599719e-05), -32768, 32767))))
        }
        w.u8(self.handedness.rawValue)
        w.u16(UInt16(try _q(self.racketLength, Float(0.0001), 0, 65535)))
        w.u16(UInt16(try _q(self.sweetSpotDistance, Float(0.0001), 0, 65535)))
        w.u16(UInt16(try _q(self.swingRadius, Float(0.0001), 0, 65535)))
        w.u8(self.swingRadiusProvenance.rawValue)
        guard self.gyroBias.count == 3 else { throw ProtoError("ERR_COUNT") }
        for x in self.gyroBias {
            w.u16(UInt16(bitPattern: Int16(try _q(x, Float(0.0001), -32768, 32767))))
        }
        guard self.accelBias.count == 3 else { throw ProtoError("ERR_COUNT") }
        for x in self.accelBias {
            w.u16(UInt16(bitPattern: Int16(try _q(x, Float(0.001), -32768, 32767))))
        }
        return w.bytes
    }

    public static func decode(_ buf: [UInt8]) throws -> Self {
        var r = _R(buf)
        guard try r.u8() == id else { throw ProtoError("ERR_ID") }
        let v106_seq = try r.u8()
        let v107_configVersion = try r.u16()
        let v109_n = 9
        var v108_sensorToRacket: [Float] = []
        v108_sensorToRacket.reserveCapacity(v109_n)
        for _ in 0..<v109_n { v108_sensorToRacket.append(_si(Int16(bitPattern: try r.u16()), Float(3.051850947599719e-05))) }
        let v110_handedness = try { let raw = try r.u8(); guard let v = Handedness(rawValue: raw) else { throw ProtoError("ERR_ENUM") }; return v }()
        let v111_racketLength = _si(try r.u16(), Float(0.0001))
        let v112_sweetSpotDistance = _si(try r.u16(), Float(0.0001))
        let v113_swingRadius = _si(try r.u16(), Float(0.0001))
        let v114_swingRadiusProvenance = try { let raw = try r.u8(); guard let v = Provenance(rawValue: raw) else { throw ProtoError("ERR_ENUM") }; return v }()
        let v116_n = 3
        var v115_gyroBias: [Float] = []
        v115_gyroBias.reserveCapacity(v116_n)
        for _ in 0..<v116_n { v115_gyroBias.append(_si(Int16(bitPattern: try r.u16()), Float(0.0001))) }
        let v118_n = 3
        var v117_accelBias: [Float] = []
        v117_accelBias.reserveCapacity(v118_n)
        for _ in 0..<v118_n { v117_accelBias.append(_si(Int16(bitPattern: try r.u16()), Float(0.001))) }
        try r.end()
        return Self(seq: v106_seq, configVersion: v107_configVersion, sensorToRacket: v108_sensorToRacket, handedness: v110_handedness, racketLength: v111_racketLength, sweetSpotDistance: v112_sweetSpotDistance, swingRadius: v113_swingRadius, swingRadiusProvenance: v114_swingRadiusProvenance, gyroBias: v115_gyroBias, accelBias: v117_accelBias)
    }
}

public struct SetMode: Equatable, Sendable {
    /// SetMode (characteristic "control").
    public static let id: UInt8 = 0x42
    public static let maxSize = 3
    public var seq: UInt8
    public var mode: Mode
    public init(seq: UInt8 = 0, mode: Mode = .production) {
        self.seq = seq
        self.mode = mode
    }
}

extension SetMode {
    public func encode() throws -> [UInt8] {
        var w = _W()
        w.u8(Self.id)
        w.u8(self.seq)
        w.u8(self.mode.rawValue)
        return w.bytes
    }

    public static func decode(_ buf: [UInt8]) throws -> Self {
        var r = _R(buf)
        guard try r.u8() == id else { throw ProtoError("ERR_ID") }
        let v119_seq = try r.u8()
        let v120_mode = try { let raw = try r.u8(); guard let v = Mode(rawValue: raw) else { throw ProtoError("ERR_ENUM") }; return v }()
        try r.end()
        return Self(seq: v119_seq, mode: v120_mode)
    }
}

public struct AckShot: Equatable, Sendable {
    /// AckShot (characteristic "control").
    public static let id: UInt8 = 0x43
    public static let maxSize = 6
    public var seq: UInt8
    public var shotId: UInt32
    public init(seq: UInt8 = 0, shotId: UInt32 = 0) {
        self.seq = seq
        self.shotId = shotId
    }
}

extension AckShot {
    public func encode() throws -> [UInt8] {
        var w = _W()
        w.u8(Self.id)
        w.u8(self.seq)
        w.u32(self.shotId)
        return w.bytes
    }

    public static func decode(_ buf: [UInt8]) throws -> Self {
        var r = _R(buf)
        guard try r.u8() == id else { throw ProtoError("ERR_ID") }
        let v121_seq = try r.u8()
        let v122_shotId = try r.u32()
        try r.end()
        return Self(seq: v121_seq, shotId: v122_shotId)
    }
}

public struct RequestChunks: Equatable, Sendable {
    /// RequestChunks (characteristic "control").
    public static let id: UInt8 = 0x44
    public static let maxSize = 63
    public var seq: UInt8
    public var shotId: UInt32
    public var chunks: [UInt8]
    public init(seq: UInt8 = 0, shotId: UInt32 = 0, chunks: [UInt8] = []) {
        self.seq = seq
        self.shotId = shotId
        self.chunks = chunks
    }
}

extension RequestChunks {
    public func encode() throws -> [UInt8] {
        var w = _W()
        w.u8(Self.id)
        w.u8(self.seq)
        w.u32(self.shotId)
        guard self.chunks.count <= 56 else { throw ProtoError("ERR_COUNT") }
        w.u8(UInt8(self.chunks.count))
        for x in self.chunks {
            w.u8(x)
        }
        return w.bytes
    }

    public static func decode(_ buf: [UInt8]) throws -> Self {
        var r = _R(buf)
        guard try r.u8() == id else { throw ProtoError("ERR_ID") }
        let v123_seq = try r.u8()
        let v124_shotId = try r.u32()
        let v126_n = Int(try r.u8())
        guard v126_n <= 56 else { throw ProtoError("ERR_COUNT") }
        var v125_chunks: [UInt8] = []
        v125_chunks.reserveCapacity(v126_n)
        for _ in 0..<v126_n { v125_chunks.append(try r.u8()) }
        try r.end()
        return Self(seq: v123_seq, shotId: v124_shotId, chunks: v125_chunks)
    }
}

public struct ReadCrashLog: Equatable, Sendable {
    /// ReadCrashLog (characteristic "control").
    public static let id: UInt8 = 0x45
    public static let maxSize = 2
    public var seq: UInt8
    public init(seq: UInt8 = 0) {
        self.seq = seq
    }
}

extension ReadCrashLog {
    public func encode() throws -> [UInt8] {
        var w = _W()
        w.u8(Self.id)
        w.u8(self.seq)
        return w.bytes
    }

    public static func decode(_ buf: [UInt8]) throws -> Self {
        var r = _R(buf)
        guard try r.u8() == id else { throw ProtoError("ERR_ID") }
        let v127_seq = try r.u8()
        try r.end()
        return Self(seq: v127_seq)
    }
}

public struct Reboot: Equatable, Sendable {
    /// Reboot (characteristic "control").
    public static let id: UInt8 = 0x46
    public static let maxSize = 2
    public var seq: UInt8
    public init(seq: UInt8 = 0) {
        self.seq = seq
    }
}

extension Reboot {
    public func encode() throws -> [UInt8] {
        var w = _W()
        w.u8(Self.id)
        w.u8(self.seq)
        return w.bytes
    }

    public static func decode(_ buf: [UInt8]) throws -> Self {
        var r = _R(buf)
        guard try r.u8() == id else { throw ProtoError("ERR_ID") }
        let v128_seq = try r.u8()
        try r.end()
        return Self(seq: v128_seq)
    }
}

extension TBProto {
    /// P-8: throws ProtoError("ERR_VERSION") unless the peer reports our protocol major.
    public static func checkCompatible(_ peer: Status) throws {
        guard Int(peer.protocolMajor) == major else { throw ProtoError("ERR_VERSION") }
    }
}

/// GATT layout (racket = peripheral).
public enum TBGatt {
    public static let serviceUUID = "a7503876-9822-4da8-b39f-9abfe1fa3502"
    public static let shotsUUID = "a50ea15c-351b-43ad-a3ae-45ff01ac1699"
    public static let controlUUID = "7d811be2-8a37-45a0-8ca0-d0434a32da72"
    public static let statusUUID = "885db0be-c723-48e2-a5ca-26f631423129"
    public static let poseUUID = "a58cc18d-bd56-4f8d-b2e4-1ad3bfd0fda0"
    /// The characteristic name a message id travels on.
    public static let messageCharacteristic: [UInt8: String] = [0x01: "shots", 0x02: "shots", 0x03: "shots", 0x04: "shots", 0x10: "pose", 0x20: "status", 0x21: "status", 0x22: "status", 0x40: "control", 0x41: "control", 0x42: "control", 0x43: "control", 0x44: "control", 0x45: "control", 0x46: "control"]
}
