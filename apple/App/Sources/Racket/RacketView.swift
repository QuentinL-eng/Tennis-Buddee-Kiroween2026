import SwiftUI

/// Settings > Racket (APP-6, APP-8): connection, simulated racket, status and diagnostics.
struct RacketView: View {
    let stores: AppStores
    @State private var confirmForget = false
    @State private var confirmReboot = false

    private var racket: RacketStore { stores.racket }

    var body: some View {
        DetailScreen("Racket", eyebrow: "Settings") {
            RacketCard(racket: racket.racketStatus)
            Text(racket.stateText)
                .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted).padding(.top, 10)
            if let err = racket.simulatorError {
                Text(err).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.amber)
            }
            VStack(spacing: 10) {
                if racket.isConnected {
                    Button { racket.disconnect() } label: { Label("Disconnect", systemImage: "xmark.circle") }
                        .buttonStyle(SoftButtonStyle())
                        .accessibilityIdentifier("racket.disconnect")
                } else {
                    Button { racket.connect() } label: { Label("Connect", systemImage: "dot.radiowaves.left.and.right") }
                        .buttonStyle(LimeButtonStyle())
                        .accessibilityIdentifier("racket.connect")
                }
                if racket.isSimulated && racket.isConnected {
                    Button { racket.simulateSwing() } label: { Label("Simulate a swing", systemImage: "figure.tennis") }
                        .buttonStyle(SoftButtonStyle())
                        .accessibilityIdentifier("racket.simSwing")
                }
            }
            .padding(.top, 14)
            Card(padding: 14) {
                Toggle(isOn: Binding(get: { racket.isSimulated }, set: { racket.useSimulated($0) })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Use simulated racket").font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink)
                        Text("Plays recorded forehands, no hardware needed")
                            .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
                    }
                }
                .tint(Theme.Palette.limeDeep)
                .accessibilityIdentifier("racket.simulated")
            }
            .padding(.top, 12)
            if racket.isSimulated && racket.isConnected { DemoShotPanel(racket: racket) }
            if !racket.statusRows.isEmpty {
                SectionTitle("Status")
                Card(padding: 16) { ForEach(racket.statusRows, id: \.label) { InfoRow($0.label, $0.value) } }
            }
            SectionTitle("Diagnostics")
            VStack(spacing: 10) {
                Button { racket.readCrashLog() } label: {
                    NavRow(symbol: "doc.text.magnifyingglass", accent: .blue, title: "Read crash log")
                }
                .buttonStyle(.plain)
                .disabled(!racket.isConnected)
                .accessibilityIdentifier("racket.crashLog")
                Button { confirmReboot = true } label: {
                    NavRow(symbol: "restart", accent: .orange, title: "Reboot racket", subtitle: racket.lastCommandResult)
                }
                .buttonStyle(.plain)
                .disabled(!racket.isConnected)
                .accessibilityIdentifier("racket.reboot")
                if !racket.isSimulated {
                    Button { confirmForget = true } label: {
                        NavRow(symbol: "trash", accent: .orange, title: "Forget this racket")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("racket.forget")
                }
            }
            if let text = racket.crashLogText {
                Text(text).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted).padding(.top, 8)
            }
            if !racket.isSimulated && !racket.bluetoothLog.isEmpty {
                SectionTitle("Bluetooth log")
                Card(padding: 14) {
                    ForEach(Array(racket.bluetoothLog.suffix(15).reversed().enumerated()), id: \.offset) { _, line in
                        Text(line).font(.caption2.monospaced()).foregroundStyle(Theme.Palette.inkMuted)
                    }
                }
            }
        }
        .confirmationDialog("Forget this racket?", isPresented: $confirmForget) {
            Button("Forget this racket", role: .destructive) { racket.forget() }
        } message: {
            Text("The app scans for a racket again next time you connect.")
        }
        .confirmationDialog("Reboot the racket?", isPresented: $confirmReboot) {
            Button("Reboot") { racket.reboot() }
        } message: {
            Text("Shots not yet sent stay in the racket's memory and arrive after it reconnects.")
        }
    }
}
