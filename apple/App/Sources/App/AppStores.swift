import Foundation
import Observation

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
    let tools: ToolsStore
    let router = Router()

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
        tools = ToolsStore(racket: racket, settings: settings, players: players)

        racket.saveShot = { [session] shot, simulated in try session.save(shot, simulated: simulated) }
        racket.onTap = { [match] count in match.tap(count) }
    }

    /// Called when the session revision changes so derived screens refresh.
    func refreshDerived() {
        history.reload()
        insights.reload()
    }
}

enum AppTab: Hashable {
    case home, live, match, insights, racket
}

enum HomeRoute: Hashable {
    case history
    case session(UUID)
    case shot(session: UUID, shot: String)
}

@MainActor @Observable
final class Router {
    var tab: AppTab = .home
    var homePath: [HomeRoute] = []
    var showPlayers = false
}
