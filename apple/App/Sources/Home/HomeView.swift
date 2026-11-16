import SwiftUI

/// Home screen: greeting, racket status, start button, this week's metrics, latest session.
/// Taps are passed out through the closures; RootView decides what they open.
struct HomeView: View {
    let content: HomeContent
    var speedUnit: SpeedUnit = .mph
    var onStartSession: () -> Void = {}
    var onOpenProfile: () -> Void = {}
    var onViewInsights: () -> Void = {}
    var onSeeAllSessions: () -> Void = {}
    var onOpenSession: () -> Void = {}
    var onOpenRacket: () -> Void = {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                // contentShape: the card's art is drawn past its frame; without this its tap area covered the
                // profile button above it.
                Button(action: onOpenRacket) {
                    RacketCard(racket: content.racket)
                        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
                }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens racket settings")
                startButton
                    .padding(.top, 14)
                SectionHeading(title: "This week", linkTitle: "View insights", action: onViewInsights)
                metricGrid
                SectionHeading(title: "Recent session", linkTitle: "See all", action: onSeeAllSessions)
                recentSession
            }
            .padding(.horizontal, Theme.Spacing.screenEdge)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(Theme.Palette.canvas.ignoresSafeArea())
    }

    // MARK: Header

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    BrandLogo(size: 26)
                    Text("Tennis Buddee")
                        .font(Theme.Fonts.button)
                        .foregroundStyle(Theme.Palette.ink)
                }
                .padding(.bottom, 6)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Tennis Buddee")
                Text(content.today.formatted(.dateTime.weekday(.wide).month(.wide).day()).uppercased())
                    .font(Theme.Fonts.eyebrow)
                    .tracking(1.4)
                    .foregroundStyle(Theme.Palette.inkMuted)
                Text(content.player.map { "\(greeting), \($0.firstName)" } ?? greeting)
                    .font(Theme.Fonts.title)
                    .tracking(-0.9)
                    .foregroundStyle(Theme.Palette.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 12)
            Button(action: onOpenProfile) { avatar }
                .buttonStyle(.plain)
                .accessibilityLabel("Open profile")
        }
        .padding(.top, 15)
        .padding(.bottom, 19)
    }

    private var avatar: some View {
        Text(content.player?.initials ?? "+")
            .font(Theme.Fonts.captionHeavy)
            .foregroundStyle(Theme.Palette.ink)
            .frame(width: 43, height: 43)
            .background(Circle().fill(Theme.Palette.hairline))
            .overlay(alignment: .bottomTrailing) {
                if content.player != nil {
                    Circle()
                        .fill(Theme.Palette.limeBright)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().stroke(Theme.Palette.canvas, lineWidth: 2))
                        .offset(y: -1)
                }
            }
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: content.today) {
        case ..<12: "Good morning"
        case ..<18: "Good afternoon"
        default: "Good evening"
        }
    }

    // MARK: Start button

    private var startButton: some View {
        Button(action: onStartSession) {
            HStack(spacing: 13) {
                Image(systemName: "play.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.Palette.limeDeep)
                    .frame(width: 49, height: 49)
                    .background(Circle().fill(Theme.Palette.inkOnDark))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Start a session")
                        .font(Theme.Fonts.button)
                        .foregroundStyle(Theme.Palette.ink)
                    Text(content.racket.isConnected
                         ? (content.racket.isSimulated ? "Simulated racket is ready" : "Your racket is ready")
                         : "Racket not connected, tap to connect")
                        .font(Theme.Fonts.caption)
                        .foregroundStyle(Theme.Palette.limeDeep)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.Palette.ink)
            }
            .padding(.leading, 11)
            .padding(.trailing, 18)
            .padding(.vertical, 10)
            .frame(minHeight: 73)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous)
                    .fill(Theme.Palette.lime)
            )
            .shadow(color: Theme.Palette.limeDeep.opacity(0.17), radius: 9, y: 7)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: This week

    private var metricGrid: some View {
        let week = content.week
        let columns = [
            GridItem(.flexible(), spacing: Theme.Spacing.gridGap),
            GridItem(.flexible(), spacing: Theme.Spacing.gridGap),
        ]
        return LazyVGrid(columns: columns, spacing: Theme.Spacing.gridGap) {
            MetricCard(
                symbol: "tennis.racket", accent: .lime, label: "Total swings",
                value: week.totalSwings.formatted(), unit: "swings"
            )
            MetricCard(
                symbol: "chart.line.uptrend.xyaxis", accent: .blue, label: "Avg. speed",
                value: week.averageSpeedMetersPerSecond.map(speedUnit.format) ?? "--", unit: speedUnit.label
            )
            MetricCard(
                symbol: "target", accent: .orange, label: "Sweet spot",
                value: week.sweetSpotRate.map { "\(Int(($0 * 100).rounded()))" } ?? "--",
                unit: week.sweetSpotRate == nil ? "no audio yet" : "%"
            )
            MetricCard(
                symbol: "clock", accent: .violet, label: "Court time",
                value: (week.courtTimeSeconds / 3600).formatted(.number.precision(.fractionLength(1))),
                unit: "hours"
            )
        }
    }

    // MARK: Recent session

    @ViewBuilder
    private var recentSession: some View {
        if let session = content.recentSession {
            Button(action: onOpenSession) { SessionRow(session: session, speedUnit: speedUnit) }
                .buttonStyle(.plain)
        } else {
            Text("No sessions yet")
                .font(Theme.Fonts.caption)
                .foregroundStyle(Theme.Palette.inkMuted)
        }
    }
}

#Preview {
    HomeView(content: PlaceholderData.home)
}
