import ActivityKit
import SwiftUI
import WidgetKit

@main
struct TennisBuddeeWidgets: WidgetBundle {
    var body: some Widget { SessionLiveActivity() }
}

private enum Palette {
    static let lime = Color(red: 0.663, green: 0.851, blue: 0.310)
    static let blue = Color(red: 0.494, green: 0.710, blue: 0.800)
    static let orange = Color(red: 0.878, green: 0.647, blue: 0.420)
    static let forest = Color(red: 0.094, green: 0.200, blue: 0.145)
}

/// The running session: swings, clock, sweet-spot share and the last hit's speed.
struct SessionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { ctx in
            LockScreenView(title: ctx.attributes.title, state: ctx.state)
                .activityBackgroundTint(Palette.forest)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(ctx.state.swings)").font(.title.weight(.heavy)).foregroundStyle(Palette.lime)
                        Text("swings").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(ctx.state.lastSpeed ?? "--").font(.title3.weight(.heavy)).foregroundStyle(Palette.blue)
                        Text("last hit").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        SessionClock(state: ctx.state).foregroundStyle(Palette.orange)
                        Spacer()
                        Text("\(ctx.state.sweetPercent.map { "\($0)%" } ?? "--") sweet")
                            .foregroundStyle(Palette.orange)
                    }
                    .font(.headline.weight(.bold))
                }
            } compactLeading: {
                Image(systemName: "figure.tennis").foregroundStyle(Palette.lime)
            } compactTrailing: {
                Text("\(ctx.state.swings)").font(.headline.weight(.heavy)).foregroundStyle(Palette.lime)
            } minimal: {
                Text("\(ctx.state.swings)").font(.caption.weight(.heavy)).foregroundStyle(Palette.lime)
            }
        }
    }
}

private struct SessionClock: View {
    let state: SessionActivityAttributes.ContentState

    var body: some View {
        Text(timerInterval: state.clockStart...Date.distantFuture, pauseTime: state.pausedAt, countsDown: false)
            .monospacedDigit()
    }
}

private struct LockScreenView: View {
    let title: String
    let state: SessionActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Circle().fill(state.pausedAt == nil ? Palette.lime : Palette.orange).frame(width: 7, height: 7)
                    Text(state.pausedAt == nil ? title.uppercased() : "PAUSED")
                        .font(.caption.weight(.bold)).tracking(0.8).foregroundStyle(.white.opacity(0.8))
                }
                Text("\(state.swings)").font(.system(size: 40, weight: .heavy)).foregroundStyle(Palette.lime)
                Text("swings").font(.caption).foregroundStyle(.white.opacity(0.7))
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                SessionClock(state: state).font(.title3.weight(.bold)).foregroundStyle(Palette.orange)
                    .multilineTextAlignment(.trailing)
                Text("\(state.sweetPercent.map { "\($0)%" } ?? "--") sweet")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.orange)
                Text("last \(state.lastSpeed ?? "--")")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.blue)
            }
        }
        .padding(16)
    }
}
