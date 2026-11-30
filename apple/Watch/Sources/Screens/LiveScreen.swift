import SwiftUI

/// Live session: three rings (swings, sweet spot, ball speed), the swing count, time, and a pause button.
struct LiveScreen: View {
    let model: WatchModel

    var body: some View {
        let s = model.snapshot
        VStack(spacing: 4) {
            GeometryReader { geo in
                let d = min(geo.size.width, geo.size.height)
                let line = max(5, d * 0.055)
                let gap = line * 1.45
                // the inside of the blue ring, less a margin, is where the number may go
                let inner = d - 2 * (4 + 2 * gap + line) - line
                ZStack {
                    ring(WatchMath.fraction(Double(s.swings), of: Double(WatchMath.swingGoal)), WatchTheme.lime,
                         inset: 0, line: line)
                    ring(s.sweetRate ?? 0, WatchTheme.orange, inset: gap, line: line)
                    ring(WatchMath.fraction(s.averageSpeed, of: WatchMath.speedRingFull), WatchTheme.blue,
                         inset: 2 * gap, line: line)
                    VStack(spacing: -2) {
                        Text("\(s.swings)").font(WatchTheme.display(inner * 0.42)).foregroundStyle(.white)
                            .minimumScaleFactor(0.5).lineLimit(1)
                        Text("SWINGS").font(WatchTheme.label(inner * 0.12)).tracking(0.6)
                            .foregroundStyle(WatchTheme.muted).lineLimit(1).minimumScaleFactor(0.5)
                    }
                    .frame(width: inner * 0.72, height: inner * 0.62)
                }
                .frame(width: d, height: d)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }
            .aspectRatio(1, contentMode: .fit)
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: -2) {
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        Text(WatchMath.clock(s.elapsed(at: ctx.date, receivedAt: model.receivedAt)))
                            .monospacedDigit()
                    }
                    .font(WatchTheme.display(15)).foregroundStyle(WatchTheme.orange)
                    Text("\(WatchMath.percent(s.sweetRate)) sweet")
                        .font(WatchTheme.label(12)).foregroundStyle(WatchTheme.orange)
                }
                Spacer(minLength: 0)
                Button { model.send(.pause) } label: {
                    Image(systemName: "pause.fill").font(.system(size: 16)).foregroundStyle(WatchTheme.orange)
                        .frame(width: 38, height: 38).background(WatchTheme.brown, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Pause")
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: -2) {
                    Text(speedText(s)).font(WatchTheme.display(15)).foregroundStyle(WatchTheme.blue)
                    Text("avg").font(WatchTheme.label(12)).foregroundStyle(WatchTheme.muted)
                }
            }
        }
        .padding(.horizontal, 4)
    }

    private func speedText(_ s: WatchSnapshot) -> String {
        guard let v = s.averageSpeed else { return "-- \(WatchMath.unitText(mph: s.mph))" }
        return "\(WatchMath.speedText(v, mph: s.mph)) \(WatchMath.unitText(mph: s.mph))"
    }

    private func ring(_ fraction: Double, _ color: Color, inset: CGFloat, line: CGFloat) -> some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: line)
            Circle().trim(from: 0, to: max(0.001, fraction))
                .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(line / 2 + inset)
        .animation(.easeOut(duration: 0.3), value: fraction)
    }
}
