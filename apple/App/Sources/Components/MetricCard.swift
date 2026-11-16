import SwiftUI

/// One tile in the "This week" grid: icon, label, value and unit.
struct MetricCard: View {
    let symbol: String
    let accent: MetricAccent
    let label: String
    let value: String
    let unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(accent.foreground)
                .frame(width: 31, height: 31)
                .background(
                    RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous)
                        .fill(accent.background)
                )
            Text(label)
                .font(Theme.Fonts.label)
                .foregroundStyle(Theme.Palette.inkMuted)
                .padding(.top, 11)
                .padding(.bottom, 3)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value)
                    .font(Theme.Fonts.title)
                    .tracking(-0.9)
                    .foregroundStyle(Theme.Palette.ink)
                Text(unit)
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Palette.inkMuted)
            }
        }
        .padding(.vertical, 13)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 124, alignment: .topLeading)
        .cardSurface(cornerRadius: Theme.Radius.metric)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    MetricCard(symbol: "target", accent: .orange, label: "Sweet spot", value: "78", unit: "%")
        .frame(width: 180)
        .padding()
        .background(Theme.Palette.canvas)
}
