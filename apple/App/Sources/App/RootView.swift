import SwiftUI

/// Tabs (APP-1) and the routes Home's buttons open (APP-4).
struct RootView: View {
    let stores: AppStores
    @Bindable private var router: Router

    init(stores: AppStores) {
        self.stores = stores
        router = stores.router
    }

    var body: some View {
        TabView(selection: $router.tab) {
            Tab("Home", systemImage: "house", value: AppTab.home) {
                NavigationStack(path: $router.homePath) {
                    HomeScreen(stores: stores)
                        .navigationDestination(for: HomeRoute.self) { route in
                            switch route {
                            case .history: HistoryView(stores: stores)
                            case .session(let id): SessionDetailView(stores: stores, sessionId: id)
                            case .shot(let s, let shot): ShotDetailView(stores: stores, sessionId: s, shotId: shot)
                            }
                        }
                }
            }
            Tab("Live", systemImage: "figure.tennis", value: AppTab.live) {
                NavigationStack { LiveView(stores: stores) }
            }
            Tab("Match", systemImage: "trophy", value: AppTab.match) {
                NavigationStack { MatchView(stores: stores) }
            }
            Tab("Insights", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.insights) {
                NavigationStack { InsightsView(stores: stores) }
            }
            Tab("Racket", systemImage: "tennis.racket", value: AppTab.racket) {
                NavigationStack { RacketView(stores: stores) }
            }
        }
        .tint(Theme.Palette.limeDeep)
        .sheet(isPresented: $router.showPlayers) {
            NavigationStack { PlayersView(stores: stores) }
        }
        .onChange(of: stores.session.revision) { stores.refreshDerived() }
    }
}

/// Home with real data and every button routed.
struct HomeScreen: View {
    let stores: AppStores

    var body: some View {
        HomeView(
            content: HomeContent(today: Date(), player: stores.players.active, racket: stores.racket.racketStatus,
                                 week: stores.insights.week, recentSession: stores.history.sessions.first),
            speedUnit: stores.settings.speedUnit,
            onStartSession: {
                stores.session.start(simulated: stores.racket.isSimulated)
                if !stores.racket.isConnected { stores.racket.connect() }
                stores.router.tab = .live
            },
            onOpenProfile: { stores.router.showPlayers = true },
            onViewInsights: { stores.router.tab = .insights },
            onSeeAllSessions: { stores.router.homePath.append(.history) },
            onOpenSession: {
                if let s = stores.history.sessions.first { stores.router.homePath.append(.session(s.id)) }
            },
            onOpenRacket: { stores.router.tab = .racket }
        )
        .hiddenNavigationBar()
    }
}

extension View {
    @ViewBuilder func hiddenNavigationBar() -> some View {
        #if os(iOS)
        toolbar(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }

    /// Inline title on iPhone; macOS has no title display modes.
    @ViewBuilder func inlineTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}
