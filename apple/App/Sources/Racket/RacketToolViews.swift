import SwiftUI

/// Racket status as reported (no invented values: battery shows "not fitted" when it is).
struct StatusSection: View {
    let rows: [(label: String, value: String)]

    var body: some View {
        Section("Status") {
            ForEach(rows, id: \.label) { LabeledContent($0.label, value: $0.value) }
        }
    }
}

/// Still calibration (APP-7): racket flat and still for 3 s, gyro bias sent to the racket.
struct CalibrationView: View {
    let stores: AppStores

    var body: some View {
        let tools = stores.tools
        List {
            Section {
                Text("Lay the racket flat on a table and do not touch it. This measures the motion sensor's resting "
                     + "offset and stores it on the racket.")
            }
            Section {
                switch tools.calibration {
                case .idle:
                    Button("Start", systemImage: "play.fill") { tools.startCalibration() }
                        .accessibilityIdentifier("cal.start")
                case .collecting(let p):
                    ProgressView(value: p) { Text("Hold still...") }
                    Button("Cancel", role: .cancel) { tools.cancelCalibration() }
                        .accessibilityIdentifier("cal.cancel")
                case .moved:
                    Label("The racket moved. Try again on a steady surface.", systemImage: "exclamationmark.triangle")
                    Button("Redo", systemImage: "arrow.clockwise") { tools.startCalibration() }
                        .accessibilityIdentifier("cal.redo")
                case .sent(let v):
                    Label("Calibration \(v) sent to the racket.", systemImage: "checkmark.circle")
                        .foregroundStyle(Theme.Palette.limeDeep)
                    Button("Redo", systemImage: "arrow.clockwise") { tools.startCalibration() }
                        .accessibilityIdentifier("cal.redo")
                case .failed(let why):
                    Text(why).foregroundStyle(Theme.Palette.amber)
                    Button("Start", systemImage: "play.fill") { tools.startCalibration() }
                        .accessibilityIdentifier("cal.start")
                }
            }
        }
        .navigationTitle("Calibrate racket")
        .onDisappear { if case .collecting = tools.calibration { tools.cancelCalibration() } }
    }
}

/// Shows each tap gesture the racket reports (APP-13 uses them in Match).
struct TapTestView: View {
    let stores: AppStores

    var body: some View {
        List {
            Section {
                Text("Tap the racket strings with your hand. Single, double and triple taps show here.")
                if let t = stores.racket.lastTap {
                    Label("\(t.gesture) tap\(t.gesture > 1 ? "s" : "") at \(t.at.formatted(date: .omitted, time: .standard))",
                          systemImage: "hand.tap")
                        .font(Theme.Fonts.sectionTitle)
                } else {
                    Text("No tap yet").foregroundStyle(Theme.Palette.inkMuted)
                }
            }
            if stores.racket.isSimulated && stores.racket.isConnected {
                Section("Simulated taps") {
                    ForEach(1...3, id: \.self) { n in
                        Button("Send \(n) tap\(n > 1 ? "s" : "")") { stores.racket.simulateTap(n) }
                            .accessibilityIdentifier("taps.sim\(n)")
                    }
                }
            }
        }
        .navigationTitle("Test taps")
    }
}

/// Raw recorder (APP-17): saves the raw stream with a full manifest; files can be shared or deleted.
struct RecorderView: View {
    let stores: AppStores

    var body: some View {
        let tools = stores.tools
        List {
            Section {
                if tools.isRecording {
                    LabeledContent("Recorded", value: (tools.recordingSeconds ?? 0)
                        .formatted(.number.precision(.fractionLength(1))) + " s")
                    Button("Stop and save", systemImage: "stop.fill", role: .destructive) { tools.stopRecording() }
                        .accessibilityIdentifier("rec.stop")
                } else {
                    Button("Record my racket stats", systemImage: "record.circle") { tools.startRecording() }
                        .disabled(!stores.racket.isConnected)
                        .accessibilityIdentifier("rec.start")
                }
            } footer: {
                Text("Records every sensor sample at 1 kHz with a manifest (firmware, scales, gaps, device).")
            }
            Section("Recordings") {
                if tools.recordings.isEmpty { Text("None yet").foregroundStyle(Theme.Palette.inkMuted) }
                ForEach(tools.recordings, id: \.self) { url in
                    HStack {
                        Text(url.deletingPathExtension().lastPathComponent).font(Theme.Fonts.caption)
                        Spacer()
                        ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
                            .accessibilityLabel("Share recording")
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) { tools.deleteRecording(url) }
                    }
                }
            }
        }
        .navigationTitle("Recorder")
    }
}
