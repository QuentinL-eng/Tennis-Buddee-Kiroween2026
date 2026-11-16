import SwiftUI

/// One past session: date badge, title, duration and swings, mean swing speed.
struct SessionRow: View {
    let session: SessionSummary
    var speedUnit: SpeedUnit = .mph

    var body: some View {
        HStack(spacing: 12) {
            dateBadge
            VStack(alignment: .leading, spacing: 4) {
                Text(session.title)
                    .font(Theme.Fonts.rowTitle)
                    .foregroundStyle(Theme.Palette.ink)
                    .lineLimit(1)
                Text("\(durationText) · \(session.swingCount) swings")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Palette.inkMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: 0) {
                Text(session.averageSwingSpeed.map(speedUnit.format) ?? "--")
                    .font(Theme.Fonts.sectionTitle)
                    .foregroundStyle(Theme.Palette.limeDeep)
                Text("avg \(speedUnit.label)")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Palette.inkMuted)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Palette.ink)
        }
        .padding(12)
        .cardSurface(cornerRadius: Theme.Radius.row)
        .accessibilityElement(children: .combine)
    }

    private var dateBadge: some View {
        VStack(spacing: 1) {
            Text(session.date.formatted(.dateTime.month(.abbreviated)).uppercased())
                .font(Theme.Fonts.eyebrow)
                .tracking(0.9)
                .foregroundStyle(Theme.Palette.inkMuted)
            Text(session.date.formatted(.dateTime.day()))
                .font(Theme.Fonts.badgeDay)
                .foregroundStyle(Theme.Palette.ink)
        }
        .frame(width: 46, height: 48)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.badge, style: .continuous)
                .fill(MetricAccent.lime.background)
        )
    }

    /// "1h 12m", or "45m" under an hour.
    private var durationText: String {
        let minutes = Int((session.durationSeconds / 60).rounded())
        let hours = minutes / 60
        return hours > 0 ? "\(hours)h \(minutes % 60)m" : "\(minutes)m"
    }
}

#Preview {
    if let session = PlaceholderData.home.recentSession {
        SessionRow(session: session)
            .padding()
            .background(Theme.Palette.canvas)
    }
}
