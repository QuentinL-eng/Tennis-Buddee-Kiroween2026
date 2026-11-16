import TBProtocol

/// Rebuilds shots from ShotSummary + WindowChunk packets (APP-11, protocol design "acked shot").
/// Pure value type: the caller saves a completed shot, then calls `markSaved` and sends the ack.
public struct ShotAssembler: Sendable {
    public enum Outcome: Equatable, Sendable {
        /// Still waiting for chunks.
        case pending
        /// Every chunk arrived. Save it, then `markSaved` and ack.
        case complete(Shot)
        /// The racket resent a shot we already saved (our ack was lost). Ack it again; do not save.
        case alreadySaved(shotId: UInt32)
        /// Packet ignored (chunk with no summary, chunk for a saved shot, index out of range).
        case ignored
    }

    struct Partial: Sendable {
        var summary: ShotSummary
        var chunks: [UInt8: WindowChunk] = [:]
    }

    private var partials: [UInt32: Partial] = [:]
    private var saved: Set<UInt32> = []

    public init(savedShotIds: Set<UInt32> = []) {
        saved = savedShotIds
    }

    public mutating func receive(_ summary: ShotSummary) -> Outcome {
        if saved.contains(summary.shotId) { return .alreadySaved(shotId: summary.shotId) }
        // A resend restarts the shot: chunks already held are kept, they are byte-identical.
        var p = partials[summary.shotId] ?? Partial(summary: summary)
        p.summary = summary
        partials[summary.shotId] = p
        return finishIfComplete(summary.shotId)
    }

    public mutating func receive(_ chunk: WindowChunk) -> Outcome {
        guard !saved.contains(chunk.shotId), var p = partials[chunk.shotId] else { return .ignored }
        guard chunk.index < p.summary.windowChunks else { return .ignored }
        p.chunks[chunk.index] = chunk
        partials[chunk.shotId] = p
        return finishIfComplete(chunk.shotId)
    }

    /// Chunk indices still missing for a shot, for a RequestChunks command.
    public func missingChunks(shotId: UInt32) -> [UInt8] {
        guard let p = partials[shotId] else { return [] }
        return (0..<p.summary.windowChunks).filter { p.chunks[$0] == nil }
    }

    /// Shots that have a summary but are not complete.
    public var incompleteShotIds: [UInt32] { partials.keys.sorted() }

    /// Call after the shot is stored. Later resends are reported as `alreadySaved`.
    public mutating func markSaved(shotId: UInt32) {
        partials[shotId] = nil
        saved.insert(shotId)
    }

    public func isSaved(_ shotId: UInt32) -> Bool { saved.contains(shotId) }

    private func finishIfComplete(_ id: UInt32) -> Outcome {
        guard let p = partials[id] else { return .ignored }
        let n = p.summary.windowChunks
        guard p.chunks.count == Int(n) else { return .pending }
        var samples: [Sample9] = []
        samples.reserveCapacity(Int(p.summary.windowSamples))
        for i in 0..<n {
            samples.append(contentsOf: p.chunks[i]!.samples)
        }
        let first = p.chunks[0]
        return .complete(Shot(summary: p.summary, window: samples,
                              accelScale: first?.accelScale ?? 0,
                              gyroScale: first?.gyroScale ?? 0,
                              highgScale: first?.highgScale ?? 0))
    }
}
