import TBProtocol

/// Typed numbers for one simulated hit, in SI units. Demo builds only: the simulated racket sends them as the
/// shot summary instead of the recorded analysis. The shot is stored as simulated, never mixed with real data.
public struct CustomShot: Equatable, Sendable {
    public var analysis: ShotSummaryAnalysisAvailable
    public var sweet: ShotSummarySweetAvailable?

    public init(analysis: ShotSummaryAnalysisAvailable, sweet: ShotSummarySweetAvailable? = nil) {
        self.analysis = analysis
        self.sweet = sweet
    }
}
