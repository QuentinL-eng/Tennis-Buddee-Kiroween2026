import AgentKit
import SwiftUI

@main
struct TennisBuddeeApp: App {
    @State private var stores: AppStores?
    @State private var startupError: String?

    var body: some Scene {
        WindowGroup {
            Group {
                if let stores {
                    RootView(stores: stores)
                } else if let startupError {
                    ContentUnavailableView("Storage could not open", systemImage: "exclamationmark.triangle",
                                           description: Text(startupError))
                } else {
                    VStack(spacing: 16) {
                        BrandLogo(size: 96)
                        ProgressView()
                    }
                }
            }
            .task { start() }
        }
    }

    private func start() {
        guard stores == nil else { return }
        // UI tests launch with -uitest so they get empty in-memory storage and a fresh simulated racket.
        let uiTest = ProcessInfo.processInfo.arguments.contains("-uitest")
        do {
            let defaults = uiTest ? (UserDefaults(suiteName: "uitest-\(UUID())") ?? .standard) : .standard
            let s = try AppStores(inMemory: uiTest, defaults: defaults)
            stores = s
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-demoScript"), i + 1 < args.count {
                s.racket.demoScript = try DemoShotSpec.load(args[i + 1]).map(\.customShot)
            }
            s.racket.connect()
            s.startWatchLink()
            if !uiTest { s.startLiveActivity() }
            if uiTest { Self.startTestDrill(s) }
        } catch {
            startupError = "\(error)"
        }
    }

    /// UI tests only: start a drill at launch so the Live drill card can be reached without the coach model.
    /// `-uitest-drill`: steady forehands, target 3. `-uitest-drill-sweet`: sweet-spot forehands, the drill's own target.
    private static func startTestDrill(_ s: AppStores) {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-uitest-drill") {
            s.settings.setDrillTarget(3)
            s.session.startDrill(DrillLibrary.drill(focus: .consistency, stroke: .forehand), simulated: true, countdown: 25)
        } else if args.contains("-uitest-drill-sweet") {
            s.session.startDrill(DrillLibrary.drill(focus: .sweetSpot, stroke: .forehand), simulated: true, countdown: 1)
        } else { return }
        s.router.tab = .live
    }
}
