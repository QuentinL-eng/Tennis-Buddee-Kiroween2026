import SwiftUI

/// Live session (APP-10): 3D racket at the pose rate, start/stop, the last shot and the session's shots.
struct LiveView: View {
    let stores: AppStores
    @State private var reference = Orientation()

    private var session: SessionStore { stores.session }
    private var racket: RacketStore { stores.racket }
    private var unit: SpeedUnit { stores.settings.speedUnit }

    var body: some View {
        List {
            Section {
                connection
                RacketPoseView(orientation: racket.orientation.relative(to: reference))
                    .frame(height: 220)
                    .listRowBackground(Theme.Palette.forest.opacity(0.06))
                Button("Recenter 3D view", systemImage: "scope") { reference = racket.orientation.headingOnly }
                    .accessibilityIdentifier("live.recenter")
                if racket.isSimulated && racket.isConnected {
                    Button("Simulate swing", systemImage: "figure.tennis") { racket.simulateSwing() }
                        .accessibilityIdentifier("live.simulateSwing")
                }
            }
            Section("Session") {
                stats
                if session.isRecording {
                    Button("Finish & save", systemImage: "stop.fill", role: .destructive) { session.stop() }
                        .accessibilityIdentifier("live.stop")
                } else {
                    Button("Start session", systemImage: "play.fill") { session.start(simulated: racket.isSimulated) }
                        .accessibilityIdentifier("live.start")
                }
            }
            if let last = session.lastShot {
                Section("Last shot") { ShotNumbers(shot: last, speedUnit: unit) }
            }
            if !session.liveShots.isEmpty {
                Section("Shots this session") {
                    ForEach(session.liveShots.reversed()) { ShotRow(shot: $0, speedUnit: unit) }
                }
            }
        }
        .navigationTitle("Live")
    }

    @ViewBuilder private var connection: some View {
        HStack {
            Circle().fill(racket.isConnected ? Theme.Palette.limeBright : Theme.Palette.amber).frame(width: 10)
            Text(racket.stateText).font(Theme.Fonts.caption)
            Spacer()
            if !racket.isConnected {
                Button("Connect") { racket.connect() }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("live.connect")
            }
        }
    }

    private var stats: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            HStack {
                stat("Time", elapsed(ctx.date))
                stat("Swings", "\(session.liveShots.count)")
                stat("Last", session.lastShot.flatMap { $0.analysed ? unit.format($0.swingSpeed) : nil }
                    .map { "\($0) \(unit.label)" } ?? "--")
                stat("Sweet", session.sweetSpotRate.map { "\(Int(($0 * 100).rounded()))%" } ?? "--")
            }
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(Theme.Fonts.sectionTitle).foregroundStyle(Theme.Palette.ink).monospacedDigit()
            Text(label).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
        }
        .frame(maxWidth: .infinity)
    }

    private func elapsed(_ now: Date) -> String {
        guard let start = session.activeStartedAt else { return "--" }
        let s = Int(now.timeIntervalSince(start))
        return String(format: "%02d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
    }
}
