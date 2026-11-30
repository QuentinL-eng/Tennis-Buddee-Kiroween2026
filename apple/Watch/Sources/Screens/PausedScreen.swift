import SwiftUI

/// Paused: the frozen clock, the totals, and the two ways out.
struct PausedScreen: View {
    let model: WatchModel

    var body: some View {
        let s = model.snapshot
        VStack(spacing: 5) {
            Label("PAUSED", systemImage: "pause.fill")
                .font(WatchTheme.label(13)).tracking(1).foregroundStyle(WatchTheme.orange)
            Text(WatchMath.clock(s.elapsedBase))
                .font(WatchTheme.display(46)).monospacedDigit().foregroundStyle(.white)
                .minimumScaleFactor(0.6)
            Text("\(s.swings) SWINGS · \(WatchMath.percent(s.sweetRate)) SWEET")
                .font(WatchTheme.label(12)).foregroundStyle(WatchTheme.muted)
                .lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 2)
            pill("RESUME", icon: "play.fill", fill: WatchTheme.lime, ink: .black) { model.send(.resume) }
            pill("END & SAVE", icon: nil, fill: WatchTheme.brown, ink: WatchTheme.orange) { model.send(.end) }
        }
        .padding(.horizontal, 4)
    }

    private func pill(_ title: String, icon: String?, fill: Color, ink: Color,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon).font(.system(size: 11)) }
                Text(title).font(WatchTheme.display(20))
            }
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity, minHeight: 38)
            .background(fill, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
