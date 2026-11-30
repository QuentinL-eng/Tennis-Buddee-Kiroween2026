import SwiftUI

/// "Work on this next": the biggest issue, the exact change, what the racket measured and how to do it (CV-8, CV-7).
/// Measured facts and coached steps are kept apart and labelled, so a coached step never reads as a measurement.
struct AdviceCard: View {
    let advice: Advice
    let askCoach: (String) -> Void

    var body: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(advice.title).font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink)
                    Text(advice.issue).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
                    if let target = advice.target {
                        Label(target, systemImage: "scope")
                            .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.limeDeep)
                            .accessibilityIdentifier("advice.target")
                    }
                }
                if let measured = advice.measured {
                    section("What your racket measured", icon: "waveform.path.ecg") {
                        Text(measured).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
                    }
                    .accessibilityIdentifier("advice.measured")
                }
                section("How to do it", icon: "figure.tennis") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(advice.steps.enumerated()), id: \.offset) { i, step in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: Self.stepIcons[i]).font(.caption)
                                    .foregroundStyle(Theme.Palette.limeDeep).frame(width: 16)
                                Text(step).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .accessibilityIdentifier("advice.steps")
                Text("These steps are coaching advice. The racket cannot see your feet or body.")
                    .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
                if let progress = advice.progress {
                    Label(progress, systemImage: "chart.line.uptrend.xyaxis")
                        .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.ink)
                        .accessibilityIdentifier("advice.progress")
                }
                HStack(spacing: 10) {
                    Button("Make drill") { askCoach(advice.drillQuestion) }
                        .buttonStyle(PillButtonStyle())
                        .accessibilityIdentifier("insights.makeDrill")
                    Button("Ask coach") { askCoach("Why is this the main thing to work on? \(advice.title)") }
                        .buttonStyle(PillButtonStyle())
                        .accessibilityIdentifier("insights.askAboutTip")
                }
            }
        }
    }

    /// change, feel, check
    private static let stepIcons = ["figure.walk", "hand.raised", "checkmark.circle"]

    private func section<Content: View>(_ title: String, icon: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon).font(Theme.Fonts.caption.weight(.semibold)).foregroundStyle(Theme.Palette.ink)
            content()
        }
    }
}
