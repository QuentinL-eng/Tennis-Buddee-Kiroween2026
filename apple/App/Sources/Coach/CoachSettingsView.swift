import AgentKit
import SwiftUI

/// Get the coach model, or point the coach at a local server (CO-1, CO-7). Shown in the coach and in Settings.
struct CoachModelCard: View {
    let stores: AppStores
    private var coach: CoachStore { stores.coach }

    var body: some View {
        FeatureCard {
            StatusPill(title: pill, dotColor: pillHot ? Theme.Palette.amber : Theme.Palette.limeBright)
            Text(headline).font(Theme.Fonts.title).tracking(-0.9).foregroundStyle(Theme.Palette.inkOnDark).padding(.top, 14)
            Text("The coach runs on this \(device) with no internet. It needs a one-time download of \(CoachStore.modelSize).")
                .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkOnDarkMuted).padding(.top, 6)
            Group {
                switch coach.state {
                case .missing:
                    if CoachStore.canRunOnDevice {
                        Button { coach.download() } label: { Label("Download coach", systemImage: "arrow.down.circle.fill") }
                            .buttonStyle(LimeButtonStyle())
                            .accessibilityIdentifier("coach.download")
                    } else {
                        Text("This test build can't run the model. Use a local server in Settings > Coach.")
                            .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.amber)
                        Button { stores.router.coach = nil; stores.router.settingsPath = [.coach]; stores.router.tab = .settings } label: {
                            Label("Open coach settings", systemImage: "gearshape")
                        }
                        .buttonStyle(LimeButtonStyle())
                        .accessibilityIdentifier("coach.openSettings")
                    }
                case .downloading(let p):
                    ProgressView(value: p) {
                        Text("Downloading \(Int((p * 100).rounded()))%").font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.inkOnDark)
                    }
                    .tint(Theme.Palette.lime)
                    Button("Cancel") { coach.cancelDownload() }
                        .buttonStyle(SoftButtonStyle())
                        .accessibilityIdentifier("coach.cancelDownload")
                case .checking:
                    ProgressView { Text("Checking the file...").foregroundStyle(Theme.Palette.inkOnDark) }.tint(Theme.Palette.lime)
                case .loading:
                    ProgressView { Text("Loading...").foregroundStyle(Theme.Palette.inkOnDark) }.tint(Theme.Palette.lime)
                case .ready(let where_):
                    Label(where_, systemImage: "checkmark.circle.fill")
                        .font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.limeOnDark)
                case .failed(let why):
                    Text(why).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.amber)
                    Button { coach.download() } label: { Label("Try again", systemImage: "arrow.clockwise") }
                        .buttonStyle(LimeButtonStyle())
                        .accessibilityIdentifier("coach.retry")
                }
            }
            .padding(.top, 16)
        }
    }

    private var device: String {
        #if os(iOS)
        "iPhone"
        #else
        "Mac"
        #endif
    }

    private var pill: String {
        switch coach.state {
        case .ready: "COACH READY"
        case .failed: "DOWNLOAD FAILED"
        case .downloading, .checking, .loading: "GETTING READY"
        case .missing: "ONE-TIME SETUP"
        }
    }

    private var pillHot: Bool { if case .failed = coach.state { true } else { false } }

    private var headline: String {
        if case .ready = coach.state { return "Your coach is ready" }
        return "Get your coach"
    }
}

/// Settings > Coach.
struct CoachSettingsView: View {
    let stores: AppStores
    @State private var server = ""
    @State private var confirmDelete = false

    var body: some View {
        DetailScreen("Coach", eyebrow: "Settings") {
            CoachModelCard(stores: stores)
            SectionTitle("Your level")
            Card(padding: 16) {
                Text("The coach says the same things at every level. Only the words change.")
                    .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
                Picker("Level", selection: Binding(get: { stores.settings.playerLevel },
                                                   set: { stores.settings.setPlayerLevel($0) })) {
                    ForEach(PlayerLevel.allCases, id: \.self) { Text($0.shortLabel).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.top, 10)
                .accessibilityIdentifier("coach.level")
                Text(stores.settings.playerLevel.label)
                    .font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink).padding(.top, 10)
            }
            SectionTitle("Model")
            Card(padding: 16) {
                InfoRow("Model", CoachModelPin.name)
                InfoRow("Size", CoachStore.modelSize)
                InfoRow("Licence", CoachModelPin.license)
                InfoRow("On this device", ModelFile.isPresent ? "Yes" : "No")
            }
            if ModelFile.isPresent {
                Button { confirmDelete = true } label: { Label("Delete model", systemImage: "trash") }
                    .buttonStyle(SoftButtonStyle(destructive: true))
                    .padding(.top, 10)
                    .accessibilityIdentifier("coach.delete")
            }
            SectionTitle("Local server")
            Card(padding: 16) {
                Text("Optional. Run the coach on a computer on your network (Lemonade or llama-server).")
                    .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
                TextField("http://192.168.1.20:8080", text: $server)
                    .font(Theme.Fonts.rowTitle)
                    .textContentType(.URL)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Theme.Palette.canvas))
                    .padding(.top, 10)
                    .accessibilityIdentifier("coach.server")
                HStack(spacing: 10) {
                    Button("Use server") { stores.coach.useServer(server) }
                        .buttonStyle(LimeButtonStyle())
                        .disabled(server.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("coach.useServer")
                    if stores.settings.coachServer != nil {
                        Button("Stop using it") { server = ""; stores.coach.useServer("") }
                            .buttonStyle(SoftButtonStyle())
                            .accessibilityIdentifier("coach.clearServer")
                    }
                }
                .padding(.top, 12)
            }
        }
        .onAppear { server = stores.settings.coachServer?.absoluteString ?? "" }
        .confirmationDialog("Delete the coach model?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { stores.coach.deleteModel() }
        } message: {
            Text("You can download it again any time.")
        }
    }
}

private extension PlayerLevel {
    /// Segment text; `label` (generated) is the longer line shown under it.
    var shortLabel: String {
        switch self {
        case .new: "New"
        case .club: "Club"
        case .pro: "Pro"
        }
    }
}
