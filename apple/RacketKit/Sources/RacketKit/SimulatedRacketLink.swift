import Foundation
import TBCore
import TBProtocol

/// A racket with no hardware (APP-3, APP-8). It replays recorded shot windows, analyses them with core like the
/// firmware does, and talks only in generated protocol bytes: every packet it sends is encoded, then decoded
/// again on the app side, and every command the app sends is decoded from bytes. It resends unacked shots and
/// answers RequestChunks, so the app's delivery code is exercised the same way as with the real racket.
@MainActor
public final class SimulatedRacketLink: RacketLink {
    public private(set) var state: LinkState = .idle {
        didSet { if state != oldValue { onStateChange?(state) } }
    }
    public let isSimulated = true
    public var onPacket: ((RacketPacket) -> Void)?
    public var onStampedPacket: ((StampedPacket) -> Void)?
    public var onStateChange: ((LinkState) -> Void)?

    public static let name = "Simulated racket"
    /// Seconds before an unacked shot is resent (the firmware's ack timeout is of the same order).
    public var resendAfter: Duration = .seconds(3)
    /// Seconds between sends of pose packets (~30 Hz like the firmware).
    public var posePeriod: Duration = .milliseconds(33)
    /// Set by tests to drop chosen chunk indices from the first send of each shot.
    public var dropChunksOnFirstSend: Set<UInt8> = []

    private let windows: [FixtureWindow]
    private var nextWindow = 0
    private var nextShotId: UInt32 = 1
    private var nextTapId: UInt32 = 1
    private var poseSeq: UInt16 = 0
    private var unacked: [UInt32: (summary: ShotSummary, chunks: [WindowChunk])] = [:]
    private var timeSetUnixMs: UInt64?
    private let bootDate = Date()
    private let hostClock: any HostClock
    private var config: SetShotConfig?
    private var mode: Mode = .production
    private var tasks: [Task<Void, Never>] = []

    /// The last stored shot config (the real racket keeps it in NVS).
    public var shotConfig: SetShotConfig? { config }

    /// - Parameter firstShotId: continue after shots already stored, like a racket whose ids survive reboots.
    public init(fixtures: [Data], firstShotId: UInt32 = 1, hostClock: any HostClock = SystemHostClock()) throws {
        self.hostClock = hostClock
        nextShotId = max(1, firstShotId)
        windows = try fixtures.flatMap { try FixtureWindows.load($0) }.filter { $0.analysis != nil }
    }

    public var shotCount: Int { windows.count }
    public var unackedShotIds: [UInt32] { unacked.keys.sorted() }

    public func connect() {
        guard !state.isConnected else { return }
        state = .connecting(name: Self.name)
        tasks.append(Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard let self, case .connecting = self.state else { return }
            self.state = .connected(name: Self.name)
            self.emit(try? self.status().encode())
            self.resendAll()
        })
    }

    public func disconnect() {
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
        state = .idle
    }

    public func forget() { disconnect() }

    public func send(_ command: RacketCommand) throws {
        guard state.isConnected else { throw ProtoError("ERR_NOT_CONNECTED") }
        let (seq, cmd) = try RacketCommand.decode(try command.encode(seq: 0))
        var result: CommandResult = .ok
        switch cmd {
        case .setTime(let t): timeSetUnixMs = t
        case .setShotConfig(let c): config = c
        case .setMode(let m):
            mode = m
            if m == .rawDebug { startRawStream() }
        case .ackShot(let id):
            if unacked.removeValue(forKey: id) == nil { result = .unknownShot }
        case .requestChunks(let id, let wanted):
            if let u = unacked[id] {
                for i in wanted where Int(i) < u.chunks.count { emit(try? u.chunks[Int(i)].encode()) }
            } else {
                result = .unknownShot
            }
        case .readCrashLog: emit(try? CrashLog(entry: .empty).encode())
        case .reboot:
            emit(try? CommandResponse(seq: seq, commandId: cmd.messageId, result: .ok).encode())
            disconnect()
            connect()
            return
        }
        emit(try? CommandResponse(seq: seq, commandId: cmd.messageId, result: result).encode())
        if case .setTime = cmd { emit(try? status().encode()) }
    }

    /// Plays the next recorded swing: pose stream through the swing, then the shot summary and its window.
    /// - Parameter custom: typed demo numbers that replace the recorded analysis (SI units). The sample window
    ///   stays the real recording. Used for demo builds only.
    public func swing(custom: CustomShot? = nil) {
        guard state.isConnected, !windows.isEmpty else { return }
        let w = windows[nextWindow % windows.count]
        nextWindow += 1
        let shotId = nextShotId
        nextShotId += 1
        let chunks = w.chunks.map {
            WindowChunk(shotId: shotId, index: $0.index, firstSample: $0.firstSample, accelScale: $0.accelScale,
                        gyroScale: $0.gyroScale, highgScale: $0.highgScale, samples: $0.samples)
        }
        let summary = makeSummary(shotId: shotId, window: w, chunks: UInt8(chunks.count), custom: custom)
        unacked[shotId] = (summary, chunks)
        tasks.append(Task { [weak self] in
            guard let self else { return }
            // pose every 33rd sample, sent in real time
            for k in stride(from: 0, to: w.orientation.count, by: 33) {
                guard !Task.isCancelled else { return }
                self.sendPose(w.orientation[k])
                try? await Task.sleep(for: self.posePeriod)
            }
            self.emit(try? summary.encode())
            for c in chunks where !self.dropChunksOnFirstSend.contains(c.index) { self.emit(try? c.encode()) }
            self.scheduleResend(shotId)
        })
    }

    /// Raw debug stream of a racket lying still: gravity on sensor +z plus a small constant gyro bias, in
    /// blocks of 8 samples sent in real time. Values are made up for the simulation and labelled so in recordings.
    public static let simulatedGyroBias: SIMD3<Float> = [0.012, -0.008, 0.005]

    private func startRawStream() {
        tasks.append(Task { [weak self] in
            guard let self, let sc = try? Core.pinnedScales() else { return }
            var first: UInt32 = 0
            var seq: UInt32 = 0
            let b = Self.simulatedGyroBias
            let still = Sample9(ax: 0, ay: 0, az: CoreConfig.standardGravity, gx: b.x, gy: b.y, gz: b.z,
                                hx: 0, hy: 0, hz: CoreConfig.standardGravity)
            while !Task.isCancelled, self.state.isConnected, self.mode == .rawDebug {
                let block = RawBlock(seq: seq, firstSample: first, gapsTotal: 0, accelScale: sc.accel_mps2_per_count,
                                     gyroScale: sc.gyro_rads_per_count, highgScale: sc.highg_mps2_per_count,
                                     samples: Array(repeating: still, count: 8))
                self.emit(try? block.encode())
                seq += 1
                first += 8
                try? await Task.sleep(for: .milliseconds(8))
            }
        })
    }

    /// A tap gesture, as the racket reports it.
    public func tap(_ gesture: TapGesture, side: TapSide = .face) {
        guard state.isConnected else { return }
        emit(try? TapEvent(tapId: nextTapId, gesture: gesture, side: side, uptimeMs: uptimeMs).encode())
        nextTapId += 1
    }

    private func scheduleResend(_ shotId: UInt32) {
        tasks.append(Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: self.resendAfter)
            guard !Task.isCancelled, self.state.isConnected, self.unacked[shotId] != nil else { return }
            self.resend(shotId)
            self.scheduleResend(shotId)
        })
    }

    private func resendAll() { for id in unacked.keys.sorted() { resend(id) } }

    private func resend(_ id: UInt32) {
        guard let u = unacked[id] else { return }
        emit(try? u.summary.encode())
        for c in u.chunks { emit(try? c.encode()) }
    }

    private func sendPose(_ q: Quaternion) {
        poseSeq &+= 1
        emit(try? Pose(seq: poseSeq, uptimeMs: uptimeMs, q: [q.w, q.x, q.y, q.z]).encode())
    }

    private var uptimeMs: UInt32 { UInt32(truncatingIfNeeded: Int(Date().timeIntervalSince(bootDate) * 1000)) }

    private func makeSummary(shotId: UInt32, window w: FixtureWindow, chunks: UInt8, custom: CustomShot?) -> ShotSummary {
        let time: ShotSummaryTime = timeSetUnixMs.map { start in
            .wallClock(ShotSummaryTimeWallClock(unixMs: start + UInt64(uptimeMs)))
        } ?? .bootRelative(ShotSummaryTimeBootRelative(uptimeMs: uptimeMs))
        let analysis: ShotSummaryAnalysis = w.analysis.map { a in
            .available(ShotSummaryAnalysisAvailable(
                stroke: StrokeType(rawValue: a.strokeRaw) ?? .unknown, spinType: SpinType(rawValue: a.spinRaw) ?? .unknown,
                swingSpeed: a.swingSpeedMps, ballSpeed: a.ballSpeedMps, ballSpin: a.ballSpinRads,
                faceAngle: a.faceAngleRad, swingPath: a.swingPathRad, impactAlong: a.impactAlongM,
                impactAcross: a.impactAcrossM))
        } ?? .notAvailable
        // No microphone in a fixture window, so the sweet-spot verdict is honestly not available
        // unless the demo numbers set one.
        return ShotSummary(shotId: shotId, time: time, detector: .highgJump,
                           analysis: custom.map { .available($0.analysis) } ?? analysis,
                           sweet: custom?.sweet.map { .available($0) } ?? .notAvailable, sampleRate: UInt16(CoreConfig.sampleRateHz),
                           windowSamples: UInt16(w.samples.count), impactIndex: UInt16(CoreConfig.windowPreSamples),
                           windowChunks: chunks, configCrc: 0, computeUs: 0)
    }

    private func status() -> Status {
        Status(fwMajor: 0, fwMinor: 0, fwPatch: 0, protocolMajor: UInt8(TBProto.major),
               protocolMinor: UInt8(TBProto.minor), coreVersion: UInt32(Core.version), mode: mode,
               resetReason: .powerOn, uptimeMs: uptimeMs, timeSet: timeSetUnixMs != nil, battery: .notFitted,
               imuOk: true, micOk: false,
               accelFullScale: Float(CoreConfig.accelRangeG) * CoreConfig.standardGravity,
               gyroFullScale: Float(CoreConfig.gyroRangeDps) * CoreConfig.degToRad,
               highgFullScale: Float(CoreConfig.highgRangeG) * CoreConfig.standardGravity,
               sampleGapCount: 0, crashLogAvailable: false)
    }

    /// Bytes -> generated decoder -> app, exactly the path a BLE notification takes.
    private func emit(_ bytes: [UInt8]?) {
        guard state.isConnected, let bytes, let p = try? RacketPacket.decode(bytes) else { return }
        let hostNs = hostClock.nowNs()  // once per packet, at delivery, like the BLE link
        onPacket?(p)
        onStampedPacket?(StampedPacket(packet: p, bytes: bytes, hostNs: hostNs))
    }
}
