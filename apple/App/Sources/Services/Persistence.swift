import Foundation
import RacketKit
import SwiftData

/// The one home for sessions, shots, players and matches (APP-16). Stores call this; views never do.
/// The default configuration syncs through private CloudKit when the app has the iCloud entitlement and is
/// local-only otherwise.
@MainActor
final class Persistence {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init(inMemory: Bool = false) throws {
        let schema = Schema([SessionRecord.self, ShotRecord.self, PlayerRecord.self, MatchRecord.self, TipCheckRecord.self,
                             ChallengeRecord.self])
        let config = inMemory
            ? ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            : ModelConfiguration(schema: schema)
        container = try ModelContainer(for: schema, configurations: [config])
    }

    func save() throws { try context.save() }

    // MARK: Tip checks

    /// The stat at the latest check of this tip on a day before `day`, if there was one.
    func lastTipCheck(tipId: String, stroke: String, before day: Date) -> Double? {
        var d = FetchDescriptor<TipCheckRecord>(predicate: #Predicate { $0.tipId == tipId && $0.stroke == stroke && $0.day < day },
                                                sortBy: [SortDescriptor(\.day, order: .reverse)])
        d.fetchLimit = 1
        return (try? context.fetch(d))?.first?.value
    }

    /// One record per tip, stroke and day: asking again the same day updates it.
    func recordTipCheck(tipId: String, stroke: String, day: Date, value: Double) {
        let existing = FetchDescriptor<TipCheckRecord>(predicate: #Predicate { $0.tipId == tipId && $0.stroke == stroke && $0.day == day })
        if let r = (try? context.fetch(existing))?.first { r.value = value } else {
            context.insert(TipCheckRecord(tipId: tipId, stroke: stroke, day: day, value: value))
        }
        try? save()
    }

    // MARK: Sessions

    func sessions() -> [SessionRecord] {
        (try? context.fetch(FetchDescriptor<SessionRecord>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)])))
            ?? []
    }

    func session(_ id: UUID) -> SessionRecord? {
        var d = FetchDescriptor<SessionRecord>(predicate: #Predicate { $0.id == id })
        d.fetchLimit = 1
        return try? context.fetch(d).first
    }

    func newSession(title: String, simulated: Bool, playerId: UUID?) throws -> SessionRecord {
        let s = SessionRecord(title: title, simulated: simulated, playerId: playerId)
        context.insert(s)
        try save()
        return s
    }

    func delete(_ s: SessionRecord) throws {
        context.delete(s)
        try save()
    }

    // MARK: Shots

    /// Racket shot ids already stored for one source, for exactly-once delivery across app restarts.
    func savedShotIds(simulated: Bool) -> Set<UInt32> {
        let d = FetchDescriptor<ShotRecord>(predicate: #Predicate { $0.simulated == simulated })
        return Set(((try? context.fetch(d)) ?? []).map { UInt32(truncatingIfNeeded: $0.racketShotId) })
    }

    func add(_ shot: Shot, simulated: Bool, to session: SessionRecord) throws {
        let r = ShotRecord(racketShotId: Int(shot.id), simulated: simulated)
        if let a = shot.analysis {
            r.analysisAvailable = true
            r.strokeRaw = Int(a.stroke.rawValue)
            r.spinRaw = Int(a.spinType.rawValue)
            r.swingSpeed = Double(a.swingSpeed)
            r.ballSpeed = Double(a.ballSpeed)
            r.ballSpin = Double(a.ballSpin)
            r.faceAngle = Double(a.faceAngle)
            r.swingPath = Double(a.swingPath)
            r.impactAlong = Double(a.impactAlong)
            r.impactAcross = Double(a.impactAcross)
        }
        if let s = shot.sweet {
            r.sweetAvailable = true
            r.isSweet = s.isSweet
        }
        r.saturated = shot.anySaturated
        r.sampleRate = Int(shot.summary.sampleRate)
        r.window = Self.pack(shot.window)
        r.session = session
        context.insert(r)
        try save()
    }

    static func pack(_ samples: [Sample9]) -> Data {
        var d = Data(capacity: samples.count * 36)
        for s in samples {
            for v in [s.ax, s.ay, s.az, s.gx, s.gy, s.gz, s.hx, s.hy, s.hz] {
                withUnsafeBytes(of: v.bitPattern.littleEndian) { d.append(contentsOf: $0) }
            }
        }
        return d
    }

    static func unpack(_ d: Data) -> [Sample9] {
        let bytes = [UInt8](d)
        let n = bytes.count / 36
        var out: [Sample9] = []
        out.reserveCapacity(n)
        func f(_ i: Int) -> Float {
            Float(bitPattern: UInt32(bytes[i]) | UInt32(bytes[i + 1]) << 8 | UInt32(bytes[i + 2]) << 16
                | UInt32(bytes[i + 3]) << 24)
        }
        for k in 0..<n {
            let b = k * 36
            out.append(Sample9(ax: f(b), ay: f(b + 4), az: f(b + 8), gx: f(b + 12), gy: f(b + 16), gz: f(b + 20),
                               hx: f(b + 24), hy: f(b + 28), hz: f(b + 32)))
        }
        return out
    }

    // MARK: Challenge records (DC-3)

    /// Every recorded challenge day for one racket mode, oldest first (DC-3e: modes never mix).
    func challengeRecords(simulated: Bool) -> [ChallengeRecord] {
        (try? context.fetch(FetchDescriptor<ChallengeRecord>(
            predicate: #Predicate { $0.simulated == simulated },
            sortBy: [SortDescriptor(\.day)]))) ?? []
    }

    /// One record per calendar day and racket mode, keeping the day's best attempt (DC-3a): a passing
    /// attempt replaces a not-passed record (counted and target move with it); a not-passed attempt never
    /// replaces a pass. "No data" is never written — callers must not call this for a no-data result.
    func recordChallenge(day: String, simulated: Bool, passed: Bool, counted: Int, target: Int) throws {
        let existing = FetchDescriptor<ChallengeRecord>(
            predicate: #Predicate { $0.day == day && $0.simulated == simulated })
        if let r = (try? context.fetch(existing))?.first {
            guard passed, !r.passed else { return }
            r.passed = true
            r.counted = counted
            r.target = target
        } else {
            context.insert(ChallengeRecord(day: day, simulated: simulated, passed: passed, counted: counted, target: target))
        }
        try save()
    }

    // MARK: Players and matches

    func players() -> [PlayerRecord] {
        (try? context.fetch(FetchDescriptor<PlayerRecord>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
    }

    func matches() -> [MatchRecord] {
        (try? context.fetch(FetchDescriptor<MatchRecord>(sortBy: [SortDescriptor(\.playedAt, order: .reverse)])))
            ?? []
    }

    func insert(_ m: any PersistentModel) throws {
        context.insert(m)
        try save()
    }

    func delete(_ m: any PersistentModel) throws {
        context.delete(m)
        try save()
    }
}
