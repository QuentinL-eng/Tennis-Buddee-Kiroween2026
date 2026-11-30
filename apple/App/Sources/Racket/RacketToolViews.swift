import SwiftUI

/// Settings > Calibrate (APP-7): racket flat and still for 3 s, gyro bias sent to the racket.
struct CalibrationView: View {
    let stores: AppStores

    var body: some View {
        let tools = stores.tools
        DetailScreen("Calibrate", eyebrow: "Settings") {
            FeatureCard {
                StatusPill(title: "3 SECONDS")
                Text("Lay the racket flat and don't touch it.")
                    .font(Theme.Fonts.title).tracking(-0.9).foregroundStyle(Theme.Palette.inkOnDark).padding(.top, 14)
                Text("This measures the motion sensor's resting offset and stores it on the racket.")
                    .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkOnDarkMuted).padding(.top, 6)
            }
            VStack(alignment: .leading, spacing: 12) {
                switch tools.calibration {
                case .idle:
                    start(tools)
                case .collecting(let p):
                    ProgressView(value: p) { Text("Hold still...").font(Theme.Fonts.rowTitle) }
                        .tint(Theme.Palette.limeDeep)
                    Button("Cancel") { tools.cancelCalibration() }
                        .buttonStyle(SoftButtonStyle())
                        .accessibilityIdentifier("cal.cancel")
                case .moved:
                    Label("The racket moved. Try again on a steady surface.", systemImage: "exclamationmark.triangle")
                        .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.amber)
                    redo(tools)
                case .sent(let v):
                    Label("Calibration \(v) saved on the racket.", systemImage: "checkmark.circle.fill")
                        .font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.limeDeep)
                    redo(tools)
                case .failed(let why):
                    Text(why).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.amber)
                    start(tools)
                }
            }
            .padding(.top, 16)
        }
        .onDisappear { if case .collecting = tools.calibration { tools.cancelCalibration() } }
    }

    private func start(_ tools: ToolsStore) -> some View {
        Button { tools.startCalibration() } label: { Label("Start", systemImage: "play.fill") }
            .buttonStyle(LimeButtonStyle(tall: true))
            .accessibilityIdentifier("cal.start")
    }

    private func redo(_ tools: ToolsStore) -> some View {
        Button { tools.startCalibration() } label: { Label("Redo", systemImage: "arrow.clockwise") }
            .buttonStyle(SoftButtonStyle())
            .accessibilityIdentifier("cal.redo")
    }
}

/// Settings > Test taps: shows each tap gesture the racket reports (Match scores with them).
struct TapTestView: View {
    let stores: AppStores

    var body: some View {
        DetailScreen("Test taps", eyebrow: "Settings") {
            FeatureCard {
                StatusPill(title: "TAP THE RACKET")
                if let t = stores.racket.lastTap {
                    Text("\(t.tap.count) tap\(t.tap.count > 1 ? "s" : "")")
                        .font(.system(size: 44, weight: .heavy)).tracking(-1.5)
                        .foregroundStyle(Theme.Palette.limeOnDark).padding(.top, 14)
                    Text(sideName(t.tap.side) + " · " + t.at.formatted(date: .omitted, time: .standard))
                        .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkOnDarkMuted)
                } else {
                    Text("No tap yet").font(Theme.Fonts.title).foregroundStyle(Theme.Palette.inkOnDark).padding(.top, 14)
                    Text("Tap twice on the face (strings) or twice on the edge (frame side).")
                        .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkOnDarkMuted)
                }
            }
            if stores.racket.isSimulated && stores.racket.isConnected {
                SectionTitle("Simulated taps")
                HStack(spacing: 8) {
                    Button("2 on face") { stores.racket.simulateTap(2, side: .face) }
                        .buttonStyle(PillButtonStyle())
                        .accessibilityIdentifier("taps.simFace")
                    Button("2 on edge") { stores.racket.simulateTap(2, side: .edge) }
                        .buttonStyle(PillButtonStyle())
                        .accessibilityIdentifier("taps.simEdge")
                    Button("1 tap") { stores.racket.simulateTap(1) }
                        .buttonStyle(PillButtonStyle())
                        .accessibilityIdentifier("taps.sim1")
                }
            }
        }
    }

    private func sideName(_ s: RacketTap.Side) -> String {
        switch s {
        case .face: "Face (wide side)"
        case .edge: "Edge (short side)"
        case .unknown: "Side not clear"
        }
    }
}

/// Settings > Recordings (APP-17): saves the raw stream with a full manifest; files can be shared or deleted.
struct RecorderView: View {
    let stores: AppStores

    var body: some View {
        let tools = stores.tools
        DetailScreen("Recordings", eyebrow: "Settings") {
            if tools.isRecording {
                StatTile(label: "Recording", value: (tools.recordingSeconds ?? 0)
                    .formatted(.number.precision(.fractionLength(1))), unit: "s")
                Button { tools.stopRecording() } label: { Label("Stop and save", systemImage: "stop.fill") }
                    .buttonStyle(SoftButtonStyle(destructive: true))
                    .padding(.top, 10)
                    .accessibilityIdentifier("rec.stop")
            } else {
                Button { tools.startRecording() } label: { Label("Record my racket stats", systemImage: "record.circle") }
                    .buttonStyle(LimeButtonStyle(tall: true))
                    .disabled(!stores.racket.isConnected)
                    .opacity(stores.racket.isConnected ? 1 : 0.5)
                    .accessibilityIdentifier("rec.start")
            }
            Text("Records every sensor sample at 1 kHz with a manifest (firmware, scales, gaps, device).")
                .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted).padding(.top, 8)
            SectionTitle("Saved", trailing: "\(tools.recordings.count)")
            if tools.recordings.isEmpty {
                Text("None yet").font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
            }
            VStack(spacing: 10) {
                ForEach(tools.recordings, id: \.self) { url in
                    HStack(spacing: 12) {
                        Image(systemName: "waveform.path")
                            .foregroundStyle(MetricAccent.violet.foreground)
                            .frame(width: 36, height: 36)
                            .background(RoundedRectangle(cornerRadius: Theme.Radius.tile).fill(MetricAccent.violet.background))
                        Text(url.deletingPathExtension().lastPathComponent)
                            .font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        ShareLink(item: url) { Image(systemName: "square.and.arrow.up").foregroundStyle(Theme.Palette.limeDeep) }
                            .accessibilityLabel("Share recording")
                        Button { tools.deleteRecording(url) } label: {
                            Image(systemName: "trash").foregroundStyle(Theme.Palette.amber)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Delete recording")
                    }
                    .padding(12)
                    .cardSurface(cornerRadius: Theme.Radius.row)
                }
            }
        }
    }
}
