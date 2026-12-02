import Foundation
import Observation
import RacketKit

/// Builds the services and stores once and wires them together (dependency injection, no god object:
/// this type only constructs and connects; behaviour lives in the stores).
@MainActor
final class AppStores {
    let settings: SettingsStore
    let persistence: Persistence
    let racket: RacketStore
    let session: SessionStore
    let history: HistoryStore
    let match: MatchStore
    let players: PlayerStore
    let insights: InsightsStore
    let bests: BestsStore
    let challenge: ChallengeStore
    let tools: ToolsStore
    let coach: CoachStore
    let router = Router()
    #if os(iOS)
    private(set) var watch: WatchBridge?
    private(set) var liveActivity: LiveActivityService?
    #endif

    init(inMemory: Bool = false, defaults: UserDefaults = .standard) throws {
        settings = SettingsStore(defaults: defaults)
        persistence = try Persistence(inMemory: inMemory)
        let fixtures = ["indoor_fh_8", "court_20261104_210141"].compactMap {
            Bundle.main.url(forResource: $0, withExtension: "bin").flatMap { try? Data(contentsOf: $0) }
        }
        racket = RacketStore(settings: settings, persistence: persistence, fixtures: fixtures)
        session = SessionStore(persistence: persistence, settings: settings)
        history = HistoryStore(persistence: persistence)
        let speech = Speech()
        match = MatchStore(persistence: persistence, settings: settings, speech: speech)
        players = PlayerStore(persistence: persistence, settings: settings)
        insights = InsightsStore(persistence: persistence)
        bests = BestsStore(persistence: persistence)
        challenge = ChallengeStore(persistence: persistence)
        tools = ToolsStore(racket: racket, settings: settings, players: players)
        coach = CoachStore(tools: CoachTools(insights: insights, history: history, settings: settings, tipLog: persistence),
                           settings: settings)
        // A finished challenge attempt is recorded against the day the run started (DC-3a, task 5 wiring).
        // The racket mode comes from the run itself (DC-3e), never from the current setting.
        session.challengeEnded = { [challenge] startedAt, simulated, _, result in
            guard result.outcome != .noData else { return }
            challenge.recordAttempt(passed: result.outcome == .passed, counted: result.counted, target: result.target,
                                     startedAt: startedAt, simulated: simulated)
        }

        racket.saveShot = { [session, match] shot, simulated in
            try session.save(shot, simulated: simulated)
            switch shot.summary.time {
            case .bootRelative(let t): match.noteHit(.uptimeMs(t.uptimeMs))
            case .wallClock(let t): match.noteHit(.wallClock(Date(timeIntervalSince1970: Double(t.unixMs) / 1000)))
            }
        }
        racket.onTap = { [match] tap in match.tap(tap) }
    }

    /// Starts the link to the watch app (iPhone only).
    func startWatchLink() {
        #if os(iOS)
        guard watch == nil else { return }
        let bridge = WatchBridge(stores: self)
        watch = bridge
        bridge.start()
        #endif
    }

    /// Starts the Lock Screen / Dynamic Island session display (iPhone only).
    func startLiveActivity() {
        #if os(iOS)
        guard liveActivity == nil else { return }
        let service = LiveActivityService(session: session, settings: settings)
        liveActivity = service
        service.start()
        #endif
    }

    /// Called when the session revision changes so derived screens refresh.
    func refreshDerived() {
        history.reload()
        insights.reload()
        bests.reload(simulated: settings.useSimulatedRacket)
        challenge.reload(simulated: settings.useSimulatedRacket)
    }
}

enum AppTab: Hashable {
    case home, live, match, insights, settings
}

enum HomeRoute: Hashable {
    case history
    case session(UUID)
    case shot(session: UUID, shot: String)
}

enum SettingsRoute: Hashable {
    case racket, calibrate, taps, recordings, coach
}

/// Opens the coach with a question ready to send (CO-6).
struct CoachRequest: Identifiable, Equatable {
    let id = UUID()
    let question: String?
}

@MainActor @Observable
final class Router {
    var tab: AppTab = .home
    var homePath: [HomeRoute] = []
    var settingsPath: [SettingsRoute] = []
    var showPlayers = false
    var coach: CoachRequest?

    func askCoach(_ question: String? = nil) { coach = CoachRequest(question: question) }
}
