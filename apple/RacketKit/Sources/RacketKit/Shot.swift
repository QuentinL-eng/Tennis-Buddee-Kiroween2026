import Foundation
import TBProtocol

/// One delivered hit: the racket's summary plus its sample window, both decoded by generated code.
/// Values are SI (principle 3); no maths happens here.
public struct Shot: Equatable, Sendable, Identifiable {
    public var id: UInt32 { summary.shotId }
    public let summary: ShotSummary
    /// Window samples in sample order (`summary.windowSamples` long when complete).
    public let window: [Sample9]
    public let accelScale: Float
    public let gyroScale: Float
    public let highgScale: Float

    public init(summary: ShotSummary, window: [Sample9], accelScale: Float, gyroScale: Float, highgScale: Float) {
        self.summary = summary
        self.window = window
        self.accelScale = accelScale
        self.gyroScale = gyroScale
        self.highgScale = highgScale
    }

    /// The analysis block, or nil when the racket could not analyse this hit.
    public var analysis: ShotSummaryAnalysisAvailable? {
        if case .available(let a) = summary.analysis { return a }
        return nil
    }

    /// The audio sweet-spot verdict, or nil when audio was not available.
    public var sweet: ShotSummarySweetAvailable? {
        if case .available(let s) = summary.sweet { return s }
        return nil
    }

    public var anySaturated: Bool {
        summary.accelSaturated || summary.gyroSaturated || summary.highgSaturated || summary.micClipped
    }
}
