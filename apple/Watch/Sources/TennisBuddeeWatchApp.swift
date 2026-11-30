import SwiftUI

@main
struct TennisBuddeeWatchApp: App {
    @State private var model = WatchModel()

    var body: some Scene {
        WindowGroup {
            WatchRootView(model: model)
                .task { model.start() }
        }
    }
}

/// Which screen shows: the shot flash over everything, then the session summary, then a vertical pager with
/// Home / Live / Paused above and Match below.
struct WatchRootView: View {
    let model: WatchModel
    @State private var page = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let shot = model.flash {
                ShotFlashScreen(shot: shot, mph: model.snapshot.mph)
                    .transition(.opacity)
            } else if let summary = model.summary {
                SummaryScreen(model: model, summary: summary)
            } else {
                TabView(selection: $page) {
                    primary.tag(0)
                    MatchScreen(model: model).tag(1)
                }
                .tabViewStyle(.verticalPage)
            }
        }
        .animation(.easeOut(duration: 0.15), value: model.flash)
    }

    @ViewBuilder private var primary: some View {
        let s = model.snapshot
        if s.recording && s.paused {
            PausedScreen(model: model)
        } else if s.recording {
            LiveScreen(model: model)
        } else {
            HomeScreen(model: model)
        }
    }
}
