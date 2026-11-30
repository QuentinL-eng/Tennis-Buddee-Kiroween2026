import SwiftUI

/// One shot: the swing film (racket orientation through the 448 ms window, from core), where it hit, its numbers.
struct ShotDetailView: View {
    let stores: AppStores
    let sessionId: UUID
    let shotId: String
    @State private var film: (frames: [Orientation], impact: Int)?
    @State private var frame = 0
    @State private var playing = false

    var body: some View {
        let shot = stores.history.shots(in: sessionId).first { $0.id == shotId }
        DetailScreen(shot.map { "Shot #\($0.index)" } ?? "Shot",
                     eyebrow: shot.map { $0.analysed ? "\($0.stroke) · \($0.spin)" : "Hit" }) {
            FeatureCard(padding: 18) {
                HStack {
                    StatusPill(title: "SWING FILM")
                    Spacer()
                    if let film {
                        Text(timeLabel(film)).font(Theme.Fonts.caption).monospacedDigit()
                            .foregroundStyle(Theme.Palette.inkOnDarkMuted)
                    }
                }
                if let film, !film.frames.isEmpty {
                    RacketPoseView(orientation: film.frames[min(frame, film.frames.count - 1)],
                                   highlightTip: abs(frame - film.impact) < 8)
                        .frame(height: 230)
                    Slider(value: Binding(get: { Double(frame) }, set: { frame = Int($0); playing = false }),
                           in: 0...Double(film.frames.count - 1))
                        .tint(Theme.Palette.lime)
                        .accessibilityIdentifier("shot.scrub")
                    Button {
                        if !playing && frame >= film.frames.count - 1 { frame = 0 }
                        playing.toggle()
                    } label: {
                        Label(playing ? "Pause" : "Replay", systemImage: playing ? "pause.fill" : "play.fill")
                    }
                    .buttonStyle(LimeButtonStyle())
                    .padding(.top, 8)
                    .accessibilityIdentifier("shot.replay")
                } else {
                    Text("No window stored for this shot.").font(Theme.Fonts.caption)
                        .foregroundStyle(Theme.Palette.inkOnDarkMuted).padding(.top, 12)
                }
            }
            if let shot {
                SectionTitle("Where it hit")
                LastShotCard(shot: shot, speedUnit: stores.settings.speedUnit) {
                    let what = shot.analysed ? "my \(shot.stroke.lowercased())" : "my game"
                    stores.router.askCoach("How is \(what)? What should I change?")
                }
                SectionTitle("Numbers")
                Card(padding: 16) { ShotNumbers(shot: shot, speedUnit: stores.settings.speedUnit) }
            }
        }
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
