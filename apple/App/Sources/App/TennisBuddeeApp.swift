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
        } catch {
            startupError = "\(error)"
        }
    }
}
