import Foundation
import TBProtocol

/// The phone's monotonic clock in nanoseconds: the clock that video and audio timestamps use
/// (`CMClockGetHostTimeClock()`, mach absolute time), so racket packets, frames and sound share one time line
/// (capture spec CAP-16). Injected, so tests can drive it.
public protocol HostClock: Sendable {
    func nowNs() -> UInt64
}

public struct SystemHostClock: HostClock {
    public init() {}
    /// `CLOCK_UPTIME_RAW` is mach absolute time in nanoseconds (it does not tick while the phone sleeps, like the
    /// host time clock).
    public func nowNs() -> UInt64 { clock_gettime_nsec_np(CLOCK_UPTIME_RAW) }
}

/// A racket packet with the phone time it arrived at (CAP-5, CAP-16). `bytes` are exactly what the racket sent,
/// for the packet file; `packet` is the generated decoder's reading of them. `hostNs` is taken once, in the
/// CoreBluetooth delivery callback, before anything else touches the packet.
public struct StampedPacket: Equatable, Sendable {
    public let packet: RacketPacket
    public let bytes: [UInt8]
    public let hostNs: UInt64

    public init(packet: RacketPacket, bytes: [UInt8], hostNs: UInt64) {
        self.packet = packet
        self.bytes = bytes
        self.hostNs = hostNs
    }

    /// Decode `bytes` with the generated code; nil if they are not a protocol packet.
    public init?(bytes: [UInt8], hostNs: UInt64) {
        guard let p = try? RacketPacket.decode(bytes) else { return nil }
        self.init(packet: p, bytes: bytes, hostNs: hostNs)
    }
}
