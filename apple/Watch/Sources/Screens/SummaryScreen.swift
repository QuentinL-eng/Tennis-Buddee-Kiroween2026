import SwiftUI

/// After a session: the saved totals and the coach's tip.
struct SummaryScreen: View {
    let model: WatchModel
    let summary: WatchSummary

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 5) {
                Text("Session saved").font(WatchTheme.display(18)).foregroundStyle(WatchTheme.lime)
                Text("\(summary.minutes) min · synced to iPhone").font(WatchTheme.label(11))
                    .foregroundStyle(WatchTheme.muted)
                row("mappin.and.ellipse", WatchTheme.lime, "Swings", "\(summary.swings)")
                row("chart.line.uptrend.xyaxis", WatchTheme.blue, "Top speed", topSpeed)
                row("scope", WatchTheme.orange, "Sweet spot", WatchMath.percent(summary.sweetRate))
                tipRow
                Button { model.dismissSummary() } label: {
                    Text("DONE").font(WatchTheme.display(16)).foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 32).background(WatchTheme.lime, in: Capsule())
                }
                .buttonStyle(.plain).padding(.top, 4)
            }
        }
        .sheet(isPresented: Binding(get: { model.showTip }, set: { model.showTip = $0 })) {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Coach tip").font(WatchTheme.display(18)).foregroundStyle(WatchTheme.violet)
                    Text(summary.tip ?? "").font(.system(size: 15)).foregroundStyle(.white)
                }
            }
        }
    }

    private var topSpeed: String {
        guard let v = summary.topSpeed else { return "--" }
        return "\(WatchMath.speedText(v, mph: model.snapshot.mph)) \(WatchMath.unitText(mph: model.snapshot.mph))"
    }

    @ViewBuilder private var tipRow: some View {
        if summary.tip != nil {
            Button { model.showTip = true } label: {
                rowBody("sparkles", WatchTheme.violet, "Coach tip", "Open")
            }
            .buttonStyle(.plain)
        } else {
            row("sparkles", WatchTheme.violet, "Coach tip", "None yet")
        }
    }

    private func row(_ icon: String, _ color: Color, _ title: String, _ value: String) -> some View {
        rowBody(icon, color, title, value)
    }

    private func rowBody(_ icon: String, _ color: Color, _ title: String, _ value: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 12)).foregroundStyle(color)
                .frame(width: 26, height: 26).background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 7))
            Text(title).font(WatchTheme.label(14)).foregroundStyle(WatchTheme.muted)
            Spacer(minLength: 0)
            Text(value).font(WatchTheme.display(16)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 7).padding(.vertical, 5)
        .background(WatchTheme.panel, in: RoundedRectangle(cornerRadius: 12))
    }
}
