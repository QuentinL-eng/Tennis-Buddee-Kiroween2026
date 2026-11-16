import TBProtocol

/// Exactly-once delivery on the app side (APP-11): assemble, save, then ack. A shot is acked only after
/// `save` returns without throwing; a resend of a saved shot is acked again and not saved twice.
/// Missing chunks are re-requested after `requestAfter`.
@MainActor
public final class ShotDelivery {
    private var assembler: ShotAssembler
    private let save: (Shot) throws -> Void
    private let send: (RacketCommand) throws -> Void
    public var requestAfter: Duration = .milliseconds(500)
    private var requestTasks: [UInt32: Task<Void, Never>] = [:]

    /// - Parameters:
    ///   - savedShotIds: ids already in storage, so resends after an app restart are not duplicated.
    public init(savedShotIds: Set<UInt32>, save: @escaping (Shot) throws -> Void,
                send: @escaping (RacketCommand) throws -> Void) {
        assembler = ShotAssembler(savedShotIds: savedShotIds)
        self.save = save
        self.send = send
    }

    /// Feed every packet from the link. Returns the shot when one was newly saved.
    @discardableResult
    public func handle(_ packet: RacketPacket) -> Shot? {
        let outcome: ShotAssembler.Outcome
        switch packet {
        case .shotSummary(let s): outcome = assembler.receive(s)
        case .windowChunk(let c): outcome = assembler.receive(c)
        default: return nil
        }
        switch outcome {
        case .pending:
            if case .shotSummary(let s) = packet { scheduleRequest(s.shotId) }
            return nil
        case .ignored:
            return nil
        case .alreadySaved(let id):
            try? send(.ackShot(shotId: id))
            return nil
        case .complete(let shot):
            do {
                try save(shot)
            } catch {
                return nil  // not acked: the racket keeps it and resends
            }
            assembler.markSaved(shotId: shot.id)
            requestTasks.removeValue(forKey: shot.id)?.cancel()
            try? send(.ackShot(shotId: shot.id))
            return shot
        }
    }

    private func scheduleRequest(_ id: UInt32) {
        requestTasks[id]?.cancel()
        requestTasks[id] = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: self.requestAfter)
            guard !Task.isCancelled else { return }
            let missing = self.assembler.missingChunks(shotId: id)
            if !missing.isEmpty { try? self.send(.requestChunks(shotId: id, chunks: missing)) }
        }
    }
}
