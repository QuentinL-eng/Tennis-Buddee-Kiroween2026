import TBProtocol

/// Any packet the racket sends, decoded by the generated TBProtocol code. The first byte is the message id.
public enum RacketPacket: Equatable, Sendable {
    case shotSummary(ShotSummary)
    case windowChunk(WindowChunk)
    case rawBlock(RawBlock)
    case tap(TapEvent)
    case pose(Pose)
    case status(Status)
    case commandResponse(CommandResponse)
    case crashLog(CrashLog)

    public static func decode(_ bytes: [UInt8]) throws -> RacketPacket {
        guard let id = bytes.first else { throw ProtoError("ERR_SHORT") }
        switch id {
        case ShotSummary.id: return .shotSummary(try .decode(bytes))
        case WindowChunk.id: return .windowChunk(try .decode(bytes))
        case RawBlock.id: return .rawBlock(try .decode(bytes))
        case TapEvent.id: return .tap(try .decode(bytes))
        case Pose.id: return .pose(try .decode(bytes))
        case Status.id: return .status(try .decode(bytes))
        case CommandResponse.id: return .commandResponse(try .decode(bytes))
        case CrashLog.id: return .crashLog(try .decode(bytes))
        default: throw ProtoError("ERR_ID")
        }
    }
}

/// Commands the app sends on the control characteristic.
public enum RacketCommand: Equatable, Sendable {
    case setTime(unixMs: UInt64)
    case setShotConfig(SetShotConfig)
    case setMode(Mode)
    case ackShot(shotId: UInt32)
    case requestChunks(shotId: UInt32, chunks: [UInt8])
    case readCrashLog
    case reboot

    /// The generated message id, matching CommandResponse.commandId.
    public var messageId: UInt8 {
        switch self {
        case .setTime: SetTime.id
        case .setShotConfig: SetShotConfig.id
        case .setMode: SetMode.id
        case .ackShot: AckShot.id
        case .requestChunks: RequestChunks.id
        case .readCrashLog: ReadCrashLog.id
        case .reboot: Reboot.id
        }
    }

    public func encode(seq: UInt8) throws -> [UInt8] {
        switch self {
        case .setTime(let t): return try SetTime(seq: seq, unixMs: t).encode()
        case .setShotConfig(let c):
            var m = c
            m.seq = seq
            return try m.encode()
        case .setMode(let m): return try SetMode(seq: seq, mode: m).encode()
        case .ackShot(let id): return try AckShot(seq: seq, shotId: id).encode()
        case .requestChunks(let id, let ch): return try RequestChunks(seq: seq, shotId: id, chunks: ch).encode()
        case .readCrashLog: return try ReadCrashLog(seq: seq).encode()
        case .reboot: return try Reboot(seq: seq).encode()
        }
    }

    /// Decodes a control-characteristic write (used by the simulated racket).
    public static func decode(_ bytes: [UInt8]) throws -> (seq: UInt8, command: RacketCommand) {
        guard let id = bytes.first else { throw ProtoError("ERR_SHORT") }
        switch id {
        case SetTime.id: let m = try SetTime.decode(bytes); return (m.seq, .setTime(unixMs: m.unixMs))
        case SetShotConfig.id: let m = try SetShotConfig.decode(bytes); return (m.seq, .setShotConfig(m))
        case SetMode.id: let m = try SetMode.decode(bytes); return (m.seq, .setMode(m.mode))
        case AckShot.id: let m = try AckShot.decode(bytes); return (m.seq, .ackShot(shotId: m.shotId))
        case RequestChunks.id:
            let m = try RequestChunks.decode(bytes); return (m.seq, .requestChunks(shotId: m.shotId, chunks: m.chunks))
        case ReadCrashLog.id: let m = try ReadCrashLog.decode(bytes); return (m.seq, .readCrashLog)
        case Reboot.id: let m = try Reboot.decode(bytes); return (m.seq, .reboot)
        default: throw ProtoError("ERR_ID")
        }
    }
}
