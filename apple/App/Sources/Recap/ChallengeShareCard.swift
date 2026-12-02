import SwiftUI

/// The shareable Drill of the Day result card (DC-5). Fixed 360×450 pt, dark green gradient, rendered at
/// scale 3 (1080×1350 px). Every number comes from stored results; nothing is invented.
struct ChallengeShareCard: View {
    static let size = CGSize(width: 360, height: 450)

    let drillTitle: String
    let result: DrillResult
    /// (date, symbol): "⭐" passed, "✓" attempted, "·" no attempt, oldest first.
    let weekRow: [(Date, String)]
    let streak: Int
    let date: Date
    let simulated: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header: logo + app name (copied from RecapCardView, no extraction).
            HStack {
                BrandLogo(size: 30)
                Text("Tennis Buddee").font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.inkOnDark)
                Spacer()
            }
            // Eyebrow
            Text("DRILL OF THE DAY")
                .font(Theme.Fonts.eyebrow).tracking(1.4)
                .foregroundStyle(Theme.Palette.limeOnDark)
                .padding(.top, 14)
            // Drill name
            Text(drillTitle)
                .font(Theme.Fonts.sectionTitle).foregroundStyle(Theme.Palette.inkOnDark)
                .padding(.top, 4)
            // Result line
            Text(resultLine)
                .font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.inkOnDark)
                .padding(.top, 8)
            Spacer(minLength: 0)
            // 7-day row
            if weekRow.count == 7 {
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        Text(weekRow[i].1)
                            .font(Theme.Fonts.sectionTitle)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, 12)
            }
            // Streak line
            Text(streak > 0 ? "🔥 \(streak)-day streak" : "Streak reset")
                .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.limeOnDark)
                .padding(.top, 8)
            // Date
            Text(date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                .font(Theme.Fonts.eyebrow).tracking(1.4)
                .foregroundStyle(Theme.Palette.inkOnDarkMuted)
                .padding(.top, 4)
            // Simulated label — only when applicable, never when not
            if simulated {
                Text("Simulated racket")
                    .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkOnDarkMuted)
                    .padding(.top, 2)
            }
        }
        .padding(22)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(LinearGradient(colors: [Theme.Palette.forest, Theme.Palette.forestDeep],
                                   startPoint: .top, endPoint: .bottom))
    }

    private var resultLine: String {
        switch result.outcome {
        case .passed:    "Passed \(result.counted)/\(result.target)"
        case .notPassed: "Not passed \(result.counted)/\(result.target)"
        case .noData:    "No data"
        }
    }
}

/// Renders the card to a CGImage for the share sheet (DC-5). MainActor because ImageRenderer requires it.
@MainActor
enum ChallengeShareImage {
    static func render(drillTitle: String, result: DrillResult, weekRow: [(Date, String)],
                       streak: Int, date: Date, simulated: Bool) -> CGImage? {
        let renderer = ImageRenderer(content: ChallengeShareCard(
            drillTitle: drillTitle, result: result, weekRow: weekRow,
            streak: streak, date: date, simulated: simulated))
        renderer.scale = 3
        return renderer.cgImage
    }
}
