import Charts
import SwiftUI

/// Trends (APP-15). Every number is computed by InsightsStore from saved shots.
struct InsightsView: View {
    let stores: AppStores

    private var insights: InsightsStore { stores.insights }
    private var unit: SpeedUnit { stores.settings.speedUnit }

    var body: some View {
        List {
            Section("Last 7 days") {
                LabeledContent("Swings", value: "\(insights.week.totalSwings)")
                LabeledContent("Average swing speed",
                               value: insights.week.averageSpeedMetersPerSecond.map { "\(unit.format($0)) \(unit.label)" } ?? "--")
                LabeledContent("Sweet spot rate",
                               value: insights.week.sweetSpotRate.map { "\(Int(($0 * 100).rounded()))%" } ?? "No audio yet")
                LabeledContent("Court time", value: Duration.seconds(insights.week.courtTimeSeconds)
                    .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
                Chart(insights.days) { d in
                    BarMark(x: .value("Day", d.day, unit: .day), y: .value("Swings", d.shots))
                        .foregroundStyle(Theme.Palette.lime)
                }
                .frame(height: 140)
                .accessibilityLabel("Swings per day")
            }
            if insights.days.contains(where: { $0.averageSwingSpeed != nil }) {
                Section("Average swing speed per day") {
                    Chart(insights.days.filter { $0.averageSwingSpeed != nil }) { d in
                        LineMark(x: .value("Day", d.day, unit: .day),
                                 y: .value(unit.label, Double(unit.format(d.averageSwingSpeed ?? 0)) ?? 0))
                        PointMark(x: .value("Day", d.day, unit: .day),
                                  y: .value(unit.label, Double(unit.format(d.averageSwingSpeed ?? 0)) ?? 0))
                    }
                    .foregroundStyle(Theme.Palette.limeDeep)
                    .frame(height: 140)
                }
            }
            Section("All time") {
                LabeledContent("Analysed shots", value: "\(insights.totalShots)")
                LabeledContent("Fastest swing", value: insights.bestSwingSpeed.map { "\(unit.format($0)) \(unit.label)" } ?? "--")
            }
            if !insights.strokes.isEmpty {
                Section("By stroke") { shares(insights.strokes) }
                Section("By spin") { shares(insights.spins) }
            }
            Section {
                Button("See all sessions", systemImage: "list.bullet") {
                    stores.router.tab = .home
                    stores.router.homePath = [.history]
                }
                .accessibilityIdentifier("insights.sessions")
            }
        }
        .navigationTitle("Insights")
        .onAppear { insights.reload() }
    }

    private func shares(_ items: [InsightsStore.StrokeShare]) -> some View {
        let total = max(1, items.map(\.count).reduce(0, +))
        return ForEach(items) { s in
            HStack {
                Text(s.stroke)
                Spacer()
                Text("\(s.count) · \(Int((Double(s.count) * 100 / Double(total)).rounded()))%")
                    .foregroundStyle(Theme.Palette.inkMuted)
                Text("\(unit.format(s.averageSwingSpeed)) \(unit.label)").font(Theme.Fonts.rowTitle)
            }
        }
    }
}
