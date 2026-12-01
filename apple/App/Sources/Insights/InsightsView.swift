import Charts
import SwiftUI

/// Insights as a stroke lab (APP-15): pick a stroke, see where it lands on the strings, its key numbers, how swing
/// speed holds up through a session, and what to work on. Every number comes from StrokeLab.
struct InsightsView: View {
    let stores: AppStores
    @State private var filter: StrokeLab.Filter = .all

    private var unit: SpeedUnit { stores.settings.speedUnit }

    var body: some View {
        let lab = stores.insights.lab(filter, unit: unit)
        Screen("Insights", eyebrow: "Last \(lab.days) days") {
            ChipRow(items: stores.insights.strokeFilters.map { ($0, $0.label) }, selection: $filter)
                .padding(.bottom, 14)
            if lab.shotCount == 0 {
                empty
            } else {
                landing(lab)
                tiles(lab).padding(.top, 12)
                if lab.curve.count >= 2 { curve(lab).padding(.top, 12) }
                if let advice = stores.coach.advice(for: filter) {
                    SectionTitle("Work on this next")
                    AdviceCard(advice: advice) { stores.router.askCoach($0) }
                }
            }
            if !stores.bests.bests.isEmpty { personalBests.padding(.top, 12) }
            SectionHeading(title: "Sessions", linkTitle: "See all") {
                stores.router.tab = .home
                stores.router.homePath = [.history]
            }
            .accessibilityIdentifier("insights.sessions")
        }
        .safeAreaInset(edge: .bottom) { askBar }
        .onAppear {
            stores.insights.reload()
            stores.bests.reload(simulated: stores.settings.useSimulatedRacket)
        }
    }

    /// Longest session, best sweet-spot rate and streaks (DR-6). Only shown when there is something to show.
    private var personalBests: some View {
        let b = stores.bests.bests
        return VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Personal bests", trailing: stores.bests.simulated ? "Simulated racket" : nil)
            Card(padding: 16) {
                if let l = b.longestSession {
                    InfoRow("Longest session", Duration.seconds(l.seconds).formatted(.units(allowed: [.hours, .minutes, .seconds],
                                                                                      width: .abbreviated)))
                        .accessibilityIdentifier("bests.longest")
                }
                if let s = b.bestSweetRate {
                    InfoRow("Best sweet-spot rate", "\(Int((s.rate * 100).rounded()))%")
                        .accessibilityIdentifier("bests.sweet")
                }
                if b.longestStreak > 0 {
                    InfoRow("Current streak", b.currentStreak == 1 ? "1 day" : "\(b.currentStreak) days")
                        .accessibilityIdentifier("bests.currentStreak")
                    InfoRow("Longest streak", b.longestStreak == 1 ? "1 day" : "\(b.longestStreak) days")
                        .accessibilityIdentifier("bests.longestStreak")
                }
            }
        }
    }

    /// "Ask coach about your backhand" (CO-6), above the tab bar.
    private var askBar: some View {
        Button {
            let what = filter == .all ? "my game" : "my \(filter.label.lowercased())"
            stores.router.askCoach("How is \(what)? What should I work on?")
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "sparkle").foregroundStyle(Theme.Palette.limeDeep)
                Text("Ask coach about \(filter.subject)")
                    .font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.up").font(.system(size: 15, weight: .heavy)).foregroundStyle(Theme.Palette.ink)
                    .frame(width: 38, height: 38).background(Circle().fill(Theme.Palette.lime))
            }
            .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 6)
            .background(Capsule().fill(Theme.Palette.surface))
            .overlay(Capsule().strokeBorder(Theme.Palette.hairline))
            .shadow(color: Theme.Palette.ink.opacity(0.06), radius: 10, y: 4)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Theme.Spacing.screenEdge)
        .padding(.bottom, 8)
        .accessibilityIdentifier("insights.askCoach")
    }

    private var empty: some View {
        Card(padding: 20) {
            Text("No shots yet").font(Theme.Fonts.sectionTitle).foregroundStyle(Theme.Palette.ink)
            Text("Start a session and hit a few balls. Your stroke lab fills in here.")
                .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted).padding(.top, 4)
        }
    }

    private func landing(_ lab: StrokeLab) -> some View {
        Card(padding: 18) {
            CardHeader(title: "Where \(lab.filter.subject) land", note: "\(lab.shotCount) shots")
            HStack(alignment: .center, spacing: 14) {
                HitSpotView(hits: lab.hits, showAverage: true)
                    .frame(width: 150, height: 240)
                VStack(alignment: .leading, spacing: 14) {
                    figure(lab.sweetRate.map { "\(Int(($0 * 100).rounded()))%" } ?? "--",
                           lab.sweetRate == nil ? "no audio yet" : "in the sweet spot", big: true)
                    if let a = lab.averageAlong {
                        figure(cm(abs(a)), a >= 0 ? "toward the tip" : "toward the throat")
                    }
                    if let x = lab.averageAcross {
                        figure(cm(abs(x)), x >= 0 ? "left of center" : "right of center")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 12)
            HitSpotLegend().padding(.top, 10)
        }
    }

    private func figure(_ value: String, _ label: String, big: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(big ? .system(size: 40, weight: .heavy) : Theme.Fonts.title)
                .tracking(big ? -1.5 : -0.9)
                .foregroundStyle(big ? Theme.Palette.limeDeep : Theme.Palette.ink)
            Text(label).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
        }
    }

    private func tiles(_ lab: StrokeLab) -> some View {
        let columns = [GridItem(.flexible(), spacing: Theme.Spacing.gridGap),
                       GridItem(.flexible(), spacing: Theme.Spacing.gridGap),
                       GridItem(.flexible(), spacing: Theme.Spacing.gridGap)]
        return LazyVGrid(columns: columns, spacing: Theme.Spacing.gridGap) {
            StatTile(label: "Avg ball", value: lab.averageBall.map(unit.format) ?? "--", unit: unit.label,
                     change: lab.ballChange, changeText: lab.ballChange.map { unit.format(abs($0)) })
            StatTile(label: "Avg spin", value: lab.averageSpinRpm.map(rpm) ?? "--", unit: "rpm",
                     change: lab.spinChangeRpm, changeText: lab.spinChangeRpm.map { "\(Int(abs($0).rounded()))" })
            StatTile(label: "Mostly", value: lab.mostSpin?.name ?? "--",
                     footnote: lab.mostSpin.map { "\(Int(($0.share * 100).rounded()))% of shots" })
        }
    }

    private func curve(_ lab: StrokeLab) -> some View {
        let pts = lab.curve.map { (shot: $0.shot, v: speed($0.swingSpeed)) }
        let lo = (pts.map(\.v).min() ?? 0), hi = (pts.map(\.v).max() ?? 1)
        return Card(padding: 18) {
            CardHeader(title: "Swing speed through a session")
            Text(lab.drop.map { "Speed drops \(Int(($0.fraction * 100).rounded()))% after shot \($0.afterShot)." }
                ?? "Your swing speed holds up well.")
                .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted).padding(.top, 4)
            Chart {
                if let d = lab.drop {
                    RectangleMark(xStart: .value("Shot", d.afterShot), xEnd: .value("Shot", pts.last?.shot ?? d.afterShot))
                        .foregroundStyle(MetricAccent.orange.background)
                    RuleMark(x: .value("Shot", d.afterShot))
                        .foregroundStyle(MetricAccent.orange.foreground)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                        .annotation(position: .top, alignment: .leading) {
                            Text("Shot \(d.afterShot)").font(Theme.Fonts.captionHeavy)
                                .foregroundStyle(MetricAccent.orange.foreground)
                        }
                }
                ForEach(pts, id: \.shot) { p in
                    LineMark(x: .value("Shot", p.shot), y: .value(unit.label, p.v))
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                        .foregroundStyle(Theme.Palette.limeDeep)
                }
            }
            .chartYScale(domain: max(0, lo - 2)...(hi + 2))
            .chartXAxisLabel("Shot in session")
            .chartYAxisLabel(unit.label)
            .frame(height: 170)
            .padding(.top, 12)
        }
    }

    private func speed(_ mps: Double) -> Double { Double(unit.format(mps)) ?? 0 }
    private func cm(_ m: Double) -> String { "\(Int((m * 100).rounded())) cm" }
    private func rpm(_ v: Double) -> String {
        v >= 1000 ? (v / 1000).formatted(.number.precision(.fractionLength(1))) + "k" : "\(Int(v.rounded()))"
    }
}
