import Foundation
import Testing
import TBCore
import TBProtocol
@testable import RacketKit

/// A clock that moves 1 microsecond every time it is read, so the number of reads is the number of stamps taken.
private final class StepClock: HostClock, @unchecked Sendable {
    private let lock = NSLock()
    private var reads: UInt64 = 0
    func nowNs() -> UInt64 {
        lock.lock(); defer { lock.unlock() }
        reads += 1
        return 1_000_000 + reads * 1_000
    }
    var readCount: UInt64 { lock.lock(); defer { lock.unlock() }; return reads }
}

@MainActor @Suite struct StampTests {
    /// Capture spec CAP-16: every delivered packet carries the phone time of its delivery, taken once.
    @Test func everyPacketIsStampedOnceAtDeliveryAndOrderIsKept() async throws {
        let clock = StepClock()
        let link = try SimulatedRacketLink(fixtures: [try fixture("indoor_fh_8.bin")], hostClock: clock)
        var plain: [RacketPacket] = []
        var stamped: [StampedPacket] = []
        link.onPacket = { plain.append($0) }
        link.onStampedPacket = { stamped.append($0) }
        link.connect()
        for _ in 0..<100 where !link.state.isConnected { try await Task.sleep(for: .milliseconds(10)) }
        link.tap(.single)
        link.tap(.double)
        #expect(stamped.count >= 3)                                  // status, command traffic, two taps
        #expect(stamped.map(\.packet) == plain)                      // same packets, same order
        #expect(UInt64(stamped.count) == clock.readCount)            // one clock read per packet, no more
        #expect(stamped.map(\.hostNs) == stamped.indices.map { 1_000_000 + UInt64($0 + 1) * 1_000 })
        for s in stamped { #expect(try RacketPacket.decode(s.bytes) == s.packet) }  // bytes are what was decoded
    }

    @Test func junkBytesAreNotAPacket() {
        #expect(StampedPacket(bytes: [0xEE, 1, 2, 3], hostNs: 5) == nil)
        #expect(StampedPacket(bytes: [], hostNs: 5) == nil)
    }

    /// Stamps feed the clock fit (CAP-17): a racket whose crystal runs 50 ppm off, over a link with a random
    /// delivery delay that is never negative, gives stamps from which core recovers the drift.
    @Test func stampsOfADriftingRacketGiveItsDriftToCore() throws {
        let bootHostNs: UInt64 = 5_000_000_000_000
        let driftPpm = 50.0
        var rng: UInt32 = 99
        var points: [(uptimeMs: UInt32, hostNs: Int64)] = []
        var uptimeMs: UInt32 = 1000
        while uptimeMs < 301_000 {                     // 300 s of 30 Hz pose packets
            rng = rng &* 1_664_525 &+ 1_013_904_223
            let r = Double(rng >> 16) / 65536
            let delayNs = UInt64(4_000_000 + 25_000_000 * r * r * r * r)   // 4 ms at least, a few slow ones
            let host = bootHostNs + UInt64(Double(uptimeMs) * 1e6 * (1 + driftPpm * 1e-6)) + delayNs
            let bytes = try Pose(seq: UInt16(points.count & 0xFFFF), uptimeMs: uptimeMs, q: [1, 0, 0, 0]).encode()
            let s = try #require(StampedPacket(bytes: bytes, hostNs: host))
            guard case .pose(let p) = s.packet else { Issue.record("not a pose"); return }
            points.append((p.uptimeMs, Int64(s.hostNs)))
            uptimeMs += 33
        }
        let fit = try Core.clockFit(points: points)
        #expect(fit.status == .ok)
        #expect(abs(fit.driftPpm - driftPpm) < 1.0)
        // anywhere on the line the fit is the true line plus the shortest delay (4 ms), to well under a frame
        let truth = Double(bootHostNs) + 150_000.0 * 1e6 * (1 + driftPpm * 1e-6) + 4_000_000
        #expect(abs(Double(fit.hostNs(uptimeMs: 150_000)) - truth) < 200_000)
    }
}
