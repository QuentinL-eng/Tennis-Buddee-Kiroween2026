import SwiftUI

/// What the Drill of the Day card shows (DC-2). Every number comes from stored results or the drill
/// library; nothing here is invented. Built by HomeScreen from the stores; the card owns no state.
struct DailyDrillContent: Equatable, Sendable {
    let drillTitle: String
    /// The drill library's own target description, e.g. "30 forehands on the sweet spot".
    let drillTarget: String
    let simulated: Bool
    /// Days in the current streak (current racket mode, DC-3c).
    let streak: Int
    /// Today has a recorded attempt (any outcome with data).
    let done: Bool
    /// A challenge run is in progress right now.
    let running: Bool
    /// The last challenge run ended "no data" (the card shows the neutral message, DC-3b).
    let noData: Bool
    /// Another session is recording, so Start is disabled (DC-2).
    let sessionRunning: Bool
}

/// "Drill of the Day" card on Home, above "This week" (DC-2).
struct DailyDrillCard: View {
    let daily: DailyDrillContent
    var onStart: () -> Void

    var body: some View {
        Card(padding: 16) {
            HStack(spacing: 8) {
                Text("DRILL OF THE DAY").font(Theme.Fonts.eyebrow).tracking(1.4).foregroundStyle(Theme.Palette.inkMuted)
                if daily.simulated {
                    Text("Simulated racket").font(Theme.Fonts.label).foregroundStyle(Theme.Palette.inkMuted)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(Theme.Palette.hairline.opacity(0.6)))
                }
                Spacer()
                if daily.streak >= 1 { streakPill }
            }
            Text(daily.drillTitle).font(Theme.Fonts.sectionTitle).foregroundStyle(Theme.Palette.ink).padding(.top, 4)
            Text(daily.drillTarget).font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
            main.padding(.top, 10)
            if streakAtRisk { atRiskLine.padding(.top, 8) }
        }
        .accessibilityIdentifier("home.dailyCard")
    }

    private var streakPill: some View {
        Text("🔥 \(daily.streak)-day streak")
            .font(Theme.Fonts.label).foregroundStyle(Theme.Palette.limeDeep)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(MetricAccent.lime.background))
            .accessibilityIdentifier("home.dailyStreak")
    }

    /// True when a streak is live but today has no attempt yet (DC-2, DC-3c's day-0 exception).
    private var streakAtRisk: Bool { daily.streak > 0 && !daily.done && !daily.running }

    private var atRiskLine: some View {
        Text("Streak at risk — play today")
            .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.amber)
            .accessibilityIdentifier("home.dailyAtRisk")
    }

    @ViewBuilder private var main: some View {
        if daily.running {
            Text("Challenge running — see the Live tab")
                .font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.limeDeep)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if daily.noData {
            VStack(alignment: .leading, spacing: 4) {
                Text("No data — racket had no audio")
                    .font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.amber)
                Text("This one doesn't count. Try today's drill again.")
                    .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if daily.done {
            Text("Done ✓")
                .font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.limeDeep)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("home.dailyDone")
        } else if daily.sessionRunning {
            VStack(alignment: .leading, spacing: 4) {
                startButton.disabled(true)
                Text("Finish your current session first")
                    .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
                    .accessibilityIdentifier("home.dailyBlocked")
            }
        } else {
            startButton
        }
    }

    private var startButton: some View {
        Button(action: onStart) {
            Label("Start", systemImage: "play.fill")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(LimeButtonStyle())
        .accessibilityIdentifier("home.dailyStart")
    }
}
