import SwiftUI

/// Racket tab (APP-6, APP-7, APP-8, APP-17): connection, simulated racket, calibration, taps, recorder,
/// status and diagnostics.
struct RacketView: View {
    let stores: AppStores
    @State private var confirmForget = false
    @State private var confirmReboot = false

    private var racket: RacketStore { stores.racket }

    var body: some View {
        List {
            Section("Connection") {
                Toggle("Use simulated racket", isOn: Binding(get: { racket.isSimulated }, set: { racket.useSimulated($0) }))
                    .accessibilityIdentifier("racket.simulated")
                HStack {
                    Circle().fill(racket.isConnected ? Theme.Palette.limeBright : Theme.Palette.amber).frame(width: 10)
                    Text(racket.stateText)
                }
                if let err = racket.simulatorError { Text(err).foregroundStyle(Theme.Palette.amber) }
                if racket.isConnected {
                    Button("Disconnect", systemImage: "xmark.circle") { racket.disconnect() }
                        .accessibilityIdentifier("racket.disconnect")
                } else {
                    Button("Connect", systemImage: "dot.radiowaves.left.and.right") { racket.connect() }
                        .accessibilityIdentifier("racket.connect")
                }
                if !racket.isSimulated {
                    Button("Forget this racket", systemImage: "trash", role: .destructive) { confirmForget = true }
                        .accessibilityIdentifier("racket.forget")
                }
            }
            if racket.isSimulated && racket.isConnected {
                Section("Simulated racket") {
                    Button("Simulate a swing", systemImage: "figure.tennis") { racket.simulateSwing() }
                        .accessibilityIdentifier("racket.simSwing")
                    Text("Plays recorded forehands through the same shot code the racket runs.")
                        .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
                }
            }
            Section("Setup") {
                NavigationLink("Calibrate racket") { CalibrationView(stores: stores) }
                    .accessibilityIdentifier("racket.calibrate")
                NavigationLink("Test taps") { TapTestView(stores: stores) }
                    .accessibilityIdentifier("racket.taps")
                NavigationLink("Record raw data") { RecorderView(stores: stores) }
                    .accessibilityIdentifier("racket.record")
            }
            if !racket.statusRows.isEmpty {
                StatusSection(rows: racket.statusRows)
            }
            Section("Diagnostics") {
                Button("Read crash log", systemImage: "doc.text.magnifyingglass") { racket.readCrashLog() }
                    .disabled(!racket.isConnected)
                    .accessibilityIdentifier("racket.crashLog")
                if let t = racket.crashLogText { Text(t).font(Theme.Fonts.caption) }
                Button("Reboot racket", systemImage: "restart") { confirmReboot = true }
                    .disabled(!racket.isConnected)
                    .accessibilityIdentifier("racket.reboot")
                if let r = racket.lastCommandResult { Text(r).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted) }
            }
        }
        .navigationTitle("Racket")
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
