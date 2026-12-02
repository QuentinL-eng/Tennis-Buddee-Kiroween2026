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
            Tab("Settings", systemImage: "gearshape", value: AppTab.settings) {
                NavigationStack(path: $router.settingsPath) {
                    SettingsView(stores: stores)
                        .navigationDestination(for: SettingsRoute.self) { route in
                            switch route {
                            case .racket: RacketView(stores: stores)
                            case .calibrate: CalibrationView(stores: stores)
                            case .taps: TapTestView(stores: stores)
                            case .recordings: RecorderView(stores: stores)
                            case .coach: CoachSettingsView(stores: stores)
                            }
                        }
                }
            }
        }
        .tint(Theme.Palette.limeDeep)
        .preferredColorScheme(.light)
        .sheet(isPresented: $router.showPlayers) {
            NavigationStack { PlayersView(stores: stores) }
                .preferredColorScheme(.light)
        }
        .sheet(item: $router.coach) { req in
            CoachView(stores: stores, request: req)
                .preferredColorScheme(.light)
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
            liveSession: stores.session.isRecording
                ? (Date().addingTimeInterval(-stores.session.elapsed()), stores.session.liveShots.count) : nil,
            daily: dailyDrill,
            onStartDaily: {
                stores.session.startDailyChallenge(simulated: stores.racket.isSimulated)
                if !stores.racket.isConnected { stores.racket.connect() }
                stores.router.tab = .live
            },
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
            onAskCoach: { stores.router.askCoach() },
            onOpenRacket: {
                stores.router.settingsPath = [.racket]
                stores.router.tab = .settings
            }
        )
        .hiddenNavigationBar()
        .onAppear { stores.challenge.reload(simulated: stores.racket.isSimulated) }
    }

    /// The Drill of the Day card's data (DC-2), from the stores only.
    private var dailyDrill: DailyDrillContent {
        let drill = DailyChallenge.drill(for: Date(), simulated: stores.racket.isSimulated)
        return DailyDrillContent(
            drillTitle: drill.title,
            drillTarget: drill.target,
            simulated: stores.racket.isSimulated,
            streak: stores.challenge.streak,
            done: stores.challenge.todayRecord != nil,
            running: stores.session.drillRun?.challengeDate != nil,
            noData: stores.session.finishedDrill.map { $0.isChallenge && $0.result.outcome == .noData } ?? false,
            sessionRunning: stores.session.isRecording
        )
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
