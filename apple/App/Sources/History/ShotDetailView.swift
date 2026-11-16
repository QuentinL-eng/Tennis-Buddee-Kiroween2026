import SwiftUI

/// One shot: the swing film (racket orientation through the 448 ms window, from core) and its numbers.
struct ShotDetailView: View {
    let stores: AppStores
    let sessionId: UUID
    let shotId: String
    @State private var film: (frames: [Orientation], impact: Int)?
    @State private var frame = 0
    @State private var playing = false

    var body: some View {
        let shot = stores.history.shots(in: sessionId).first { $0.id == shotId }
        List {
            Section("Swing film") {
                if let film, !film.frames.isEmpty {
                    RacketPoseView(orientation: film.frames[min(frame, film.frames.count - 1)],
                                   highlightTip: abs(frame - film.impact) < 8)
                        .frame(height: 220)
                    Slider(value: Binding(get: { Double(frame) }, set: { frame = Int($0); playing = false }),
                           in: 0...Double(film.frames.count - 1))
                        .accessibilityIdentifier("shot.scrub")
                    HStack {
                        Text(timeLabel(film)).font(Theme.Fonts.caption).monospacedDigit()
                        Spacer()
                        Button(playing ? "Pause" : "Replay", systemImage: playing ? "pause.fill" : "play.fill") {
                            if !playing && frame >= film.frames.count - 1 { frame = 0 }
                            playing.toggle()
                        }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("shot.replay")
                    }
                } else {
                    Text("No window stored for this shot.").foregroundStyle(Theme.Palette.inkMuted)
                }
            }
            if let shot {
                Section("Numbers") { ShotNumbers(shot: shot, speedUnit: stores.settings.speedUnit) }
            }
        }
        .navigationTitle(shot.map { "Shot #\($0.index)" } ?? "Shot")
        .task {
            film = stores.history.swingFilm(session: sessionId, shotId: shotId)
            frame = 0
            playing = true
        }
        .task(id: playing) {
            // play at quarter speed: 448 ms of swing over ~1.8 s
            while playing, let n = film?.frames.count, frame < n - 1 {
                try? await Task.sleep(for: .milliseconds(16))
                frame = min(n - 1, frame + 4)
            }
            playing = false
        }
    }

    private func timeLabel(_ film: (frames: [Orientation], impact: Int)) -> String {
        let ms = frame - film.impact
        return ms == 0 ? "contact" : ms < 0 ? "\(-ms) ms before contact" : "\(ms) ms after contact"
    }
}
