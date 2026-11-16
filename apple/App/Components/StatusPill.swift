import SwiftUI

/// Capsule label with a status dot, for dark backgrounds ("RACKET CONNECTED", "LIVE SESSION").
struct StatusPill: View {
    let title: String
    var dotColor: Color = Theme.Palette.limeBright

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: 6, height: 6)
                .background(Circle().fill(dotColor.opacity(0.12)).frame(width: 14, height: 14))
            Text(title)
                .font(Theme.Fonts.eyebrow)
                .tracking(1.3)
                .foregroundStyle(Theme.Palette.limeOnDark)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Theme.Palette.limeOnDark.opacity(0.09)))
        .overlay(Capsule().strokeBorder(Theme.Palette.limeOnDark.opacity(0.2), lineWidth: 1))
    }
}

#Preview {
    VStack(spacing: 12) {
        StatusPill(title: "RACKET CONNECTED")
        StatusPill(title: "PAUSED", dotColor: Theme.Palette.amber)
    }
    .padding()
    .background(Theme.Palette.forest)
}
