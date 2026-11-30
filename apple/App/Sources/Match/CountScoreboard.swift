import SwiftUI

/// The scoreboard for plain point counting: one row per player with a big number.
struct CountScoreboard: View {
    let count: RacketKitCount
    let me: String
    let them: String

    var body: some View {
        FeatureCard(padding: 18) {
            HStack {
                StatusPill(title: count.call.uppercased())
                Spacer()
                Text("POINTS").font(Theme.Fonts.eyebrow).tracking(1.3).foregroundStyle(Theme.Palette.inkOnDarkMuted)
            }
            .padding(.bottom, 14)
            row(name: me, points: count.me, ahead: count.leader == .me)
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1).padding(.vertical, 8)
            row(name: them, points: count.them, ahead: count.leader == .them)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("match.countboard")
    }

    private func row(name: String, points: Int, ahead: Bool) -> some View {
        HStack(spacing: 12) {
            Text(name)
                .font(Theme.Fonts.sectionTitle)
                .foregroundStyle(Theme.Palette.inkOnDark)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(points)")
                .font(.system(size: 30, weight: .heavy)).monospacedDigit()
                .foregroundStyle(Theme.Palette.ink)
                .frame(minWidth: 64).frame(height: 50).padding(.horizontal, 6)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(ahead ? Theme.Palette.lime : Theme.Palette.inkOnDark))
        }
        .accessibilityElement(children: .combine)
    }
}
