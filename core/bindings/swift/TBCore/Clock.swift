// Racket-to-phone clock fit (capture spec CAP-17, CAP-21). Every computation runs in the C library (rk/clock.h);
// this file only converts arguments and results.

import CCore

public struct ClockFit: Sendable {
    public enum Status: Sendable { case ok, weak, failed }

    fileprivate let c: rk_clock_fit_t

    public var refUptimeMs: UInt32 { c.ref_uptime_ms }
    public var refHostNs: Int64 { c.ref_host_ns }
    /// Phone seconds per racket second, close to 1.
    public var rate: Double { c.rate }
    public var driftPpm: Double { c.drift_ppm }
    public var pointsUsed: Int { Int(c.points_used) }
    public var residualRmsS: Double { c.residual_rms_s }
    public var status: Status {
        switch c.status {
        case RK_CLOCK_OK: return .ok
        case RK_CLOCK_WEAK: return .weak
        default: return .failed
        }
    }

    /// The phone time (ns) the fit gives racket uptime `uptimeMs`: the C function, not a copy of it.
    public func hostNs(uptimeMs: UInt32) -> Int64 {
        withUnsafePointer(to: c) { rk_clock_host_ns($0, uptimeMs) }
    }
}

extension Core {
    /// Fit (racket uptime in ms, phone monotonic time in ns) pairs in arrival order. Throws CoreError ERR_NOT_READY
    /// (too short), ERR_NO_DATA (too scattered) or ERR_ARG; no offset is returned in those cases.
    public static func clockFit(points: [(uptimeMs: UInt32, hostNs: Int64)], scratchCapacity: Int = 1024) throws
        -> ClockFit
    {
        let cPoints = points.map { rk_clock_point_t(uptime_ms: $0.uptimeMs, host_ns: $0.hostNs) }
        var scratch = [rk_clock_point_t](repeating: rk_clock_point_t(), count: scratchCapacity)
        var out = rk_clock_fit_t()
        _ = try CoreError.check(rk_clock_fit(cPoints, UInt32(cPoints.count), &scratch, UInt32(scratchCapacity), &out))
        return ClockFit(c: out)
    }
}
