import SwiftUI

/// Settings tab: the racket and its tools, players, units, recordings.
struct SettingsView: View {
    let stores: AppStores

    var body: some View {
        Screen("Settings", eyebrow: "Tennis Buddee") {
            VStack(spacing: 10) {
                link(.racket, "settings.racket") {
                    NavRow(symbol: "tennis.racket", accent: .lime, title: "Racket", subtitle: stores.racket.stateText)
                }
                link(.calibrate, "settings.calibrate") {
                    NavRow(symbol: "level", accent: .blue, title: "Calibrate", subtitle: "Racket flat, 3 seconds")
                }
                link(.taps, "settings.taps") {
                    NavRow(symbol: "hand.tap", accent: .orange, title: "Test taps", subtitle: "Taps score points in Match")
                }
                link(.coach, "settings.coach") {
                    NavRow(symbol: "sparkle", accent: .lime, title: "Coach",
                           subtitle: stores.coach.isReady ? "Ready" : "Download \(CoachStore.modelSize)")
                }
                link(.recordings, "settings.recordings") {
                    NavRow(symbol: "waveform.path", accent: .violet, title: "Recordings",
                           subtitle: "\(stores.tools.recordings.count) saved")
                }
            }
            SectionTitle("You")
            VStack(spacing: 10) {
                Button { stores.router.showPlayers = true } label: {
                    NavRow(symbol: "person.fill", accent: .blue, title: "Players",
                           subtitle: stores.players.active?.name ?? "Add a player")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("settings.players")
                Card(padding: 14) {
                    HStack {
                        Text("Speed").font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink)
                        Spacer()
                        Picker("Speed", selection: Binding(get: { stores.settings.speedUnit },
                                                           set: { stores.settings.setSpeedUnit($0) })) {
                            ForEach(SpeedUnit.allCases, id: \.self) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 150)
                        .accessibilityIdentifier("settings.units")
                    }
                }
                Card(padding: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Drill target").font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink)
                            Text(stores.settings.drillTarget.map { "\($0) counted hits" } ?? "Each drill's own target")
                                .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
                                .accessibilityIdentifier("settings.drillTargetValue")
                        }
                        Spacer()
                        Stepper("Drill target", value: Binding(get: { stores.settings.drillTarget ?? 30 },
                                                               set: { stores.settings.setDrillTarget($0) }), in: 1...200)
                            .labelsHidden()
                            .accessibilityIdentifier("settings.drillTarget")
                    }
                    if stores.settings.drillTarget != nil {
                        Button("Use each drill's own target") { stores.settings.setDrillTarget(nil) }
                            .buttonStyle(.plain).font(Theme.Fonts.link).foregroundStyle(Theme.Palette.limeDeep)
                            .padding(.top, 6)
                            .accessibilityIdentifier("settings.drillTargetDefault")
                    }
                }
            }
            HStack(spacing: 10) {
                BrandLogo(size: 28)
                Text("Tennis Buddee \(ToolsStore.appVersion)")
                    .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 28)
        }
    }

    private func link<L: View>(_ route: SettingsRoute, _ id: String, @ViewBuilder label: () -> L) -> some View {
        NavigationLink(value: route) { label() }
            .buttonStyle(.plain)
            .accessibilityIdentifier(id)
    }
}
