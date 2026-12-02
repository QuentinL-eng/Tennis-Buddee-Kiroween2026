import AgentKit
import SwiftUI

/// Live session (APP-10): the racket in 3D, session timer and counts, start/stop, the last shot, the session's shots.
struct LiveView: View {
    let stores: AppStores
    @State private var reference = Orientation()
    @State private var recapImage: CGImage?
    @State private var challengeImage: CGImage?

    private var session: SessionStore { stores.session }
    private var racket: RacketStore { stores.racket }
    private var unit: SpeedUnit { stores.settings.speedUnit }

    var body: some View {
        Screen("Live", eyebrow: session.isRecording ? "Session running" : "Ready when you are") {
            racketCard
            if let run = session.drillRun { drillCard(run).padding(.top, 14) }
            if let finished = session.finishedDrill {
                if finished.isChallenge {
                    challengeResultCard(finished).padding(.top, 14)
                } else {
                    drillResultCard(finished).padding(.top, 14)
                }
            }
            sessionButton.padding(.top, 14)
            if let recap = session.lastRecap, !session.isRecording { recapCard(recap).padding(.top, 14) }
            stats.padding(.top, 10)
            if let last = session.lastShot {
                SectionTitle("Last shot")
                LastShotCard(shot: last, speedUnit: unit) {
                    stores.router.askCoach("What happened on my last shot and what should I change?")
                }
            }
            if !session.liveShots.isEmpty {
                SectionTitle("This session", trailing: "\(session.liveShots.count) shots")
                VStack(spacing: 10) {
                    ForEach(session.liveShots.reversed()) { ShotRow(shot: $0, speedUnit: unit) }
                }
            }
        }
    }

    private var racketCard: some View {
        FeatureCard(padding: 18) {
            HStack {
                StatusPill(title: racket.isConnected ? (racket.isSimulated ? "SIMULATED RACKET" : "RACKET CONNECTED")
                                                     : "RACKET NOT CONNECTED",
                           dotColor: racket.isConnected ? Theme.Palette.limeBright : Theme.Palette.amber)
                Spacer()
                Button {
                    reference = racket.orientation.headingOnly
                } label: {
                    Image(systemName: "scope").font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.Palette.limeOnDark)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Theme.Palette.limeOnDark.opacity(0.12)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Recenter 3D view")
                .accessibilityIdentifier("live.recenter")
            }
            RacketPoseView(orientation: racket.orientation.relative(to: reference))
                .frame(height: 230)
            if !racket.isConnected {
                Button("Connect racket") { racket.connect() }
                    .buttonStyle(LimeButtonStyle())
                    .accessibilityIdentifier("live.connect")
            } else if racket.isSimulated {
                Button {
                    racket.simulateSwing()
                } label: {
                    Label("Simulate swing", systemImage: "figure.tennis")
                }
                .buttonStyle(LimeButtonStyle())
                .accessibilityIdentifier("live.simulateSwing")
            }
        }
    }

    /// The coach drill being played: countdown, progress, rest between sets, then the result (CO-8, DR-1 to DR-4).
    private func drillCard(_ run: DrillRun) -> some View {
        Card(padding: 16) {
            HStack {
                Text("DRILL").font(Theme.Fonts.eyebrow).tracking(1.4).foregroundStyle(Theme.Palette.inkMuted)
                Spacer()
                Button(session.drillDone ? "Finish drill" : "End drill") { session.endDrill() }
                    .buttonStyle(.plain).font(Theme.Fonts.link).foregroundStyle(Theme.Palette.limeDeep)
                    .accessibilityIdentifier("live.endDrill")
            }
            Text(run.drill.title).font(Theme.Fonts.sectionTitle).foregroundStyle(Theme.Palette.ink).padding(.top, 4)
            Text(run.customTarget == nil ? "Target: " + run.drill.target : "Your target: \(run.target) counted hits")
                .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
            ProgressView(value: Double(min(run.counted, run.target)), total: Double(run.target))
                .tint(Theme.Palette.limeDeep).padding(.top, 10)
            TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                drillStatus(run, at: ctx.date)
            }
            .padding(.top, 6)
        }
    }
    @ViewBuilder private func drillStatus(_ run: DrillRun, at now: Date) -> some View {
        switch run.phase(at: now) {
        case .countdown(let remaining):
            Text("Get ready: \(Int(remaining.rounded(.up)))")
                .font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink)
                .accessibilityIdentifier("live.drillCountdown")
        case .active:
            Text("\(run.counted) of \(run.target)")
                .font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink)
                .accessibilityIdentifier("live.drillProgress")
        case .rest(let remaining):
            HStack {
                Text("Rest: \(Int(remaining.rounded(.up))) s")
                    .font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink)
                    .accessibilityIdentifier("live.drillRest")
                Spacer()
                Button("Skip") { session.skipDrillRest() }
                    .buttonStyle(.plain).font(Theme.Fonts.link).foregroundStyle(Theme.Palette.limeDeep)
                    .accessibilityIdentifier("live.drillSkipRest")
            }
        case .done:
            Text(DrillResultText.headline(run.result))
                .font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.limeDeep)
                .accessibilityIdentifier("live.drillProgress")
        }
    }
    /// For a challenge run: the share card REPLACES the plain drill result card (DC-5).
    private func challengeResultCard(_ finished: SessionStore.FinishedDrill) -> some View {
        Card(padding: 16) {
            HStack {
                Text("DRILL OF THE DAY").font(Theme.Fonts.eyebrow).tracking(1.4).foregroundStyle(Theme.Palette.inkMuted)
                Spacer()
                Button("Done") { session.dismissDrillResult(); challengeImage = nil }
                    .buttonStyle(.plain).font(Theme.Fonts.link).foregroundStyle(Theme.Palette.limeDeep)
                    .accessibilityIdentifier("live.challengeDone")
            }
            if let image = challengeImage {
                Image(decorative: image, scale: 3).resizable().scaledToFit()
                    .frame(maxWidth: .infinity).padding(.top, 8)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityElement()
                    .accessibilityLabel("Challenge result card, \(finished.drill.title)")
                    .accessibilityIdentifier("live.challengeImage")
                ShareLink(item: Image(decorative: image, scale: 3),
                          preview: SharePreview("My daily challenge", image: Image(decorative: image, scale: 3))) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(LimeButtonStyle())
                .padding(.top, 10)
                .accessibilityIdentifier("live.challengeShare")
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 20)
            }
        }
        .task(id: finished.challengeDate) {
            challengeImage = nil
            challengeImage = ChallengeShareImage.render(
                drillTitle: finished.drill.title,
                result: finished.result,
                weekRow: stores.challenge.recentWeek,
                streak: stores.challenge.streak,
                date: finished.challengeDate ?? Date(),
                simulated: stores.racket.isSimulated)
        }
    }

    /// What the drill that just ended came to (plain, non-challenge drill only).
    private func drillResultCard(_ finished: SessionStore.FinishedDrill) -> some View {
        Card(padding: 16) {
            Text("DRILL RESULT").font(Theme.Fonts.eyebrow).tracking(1.4).foregroundStyle(Theme.Palette.inkMuted)
            Text(finished.drill.title).font(Theme.Fonts.sectionTitle).foregroundStyle(Theme.Palette.ink).padding(.top, 4)
            Text(DrillResultText.headline(finished.result))
                .font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink).padding(.top, 6)
                .accessibilityIdentifier("live.drillResult")
            Text(DrillResultText.detail(finished.result))
                .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
            Button("Done") { session.dismissDrillResult() }
                .buttonStyle(.plain).font(Theme.Fonts.link).foregroundStyle(Theme.Palette.limeDeep).padding(.top, 8)
                .accessibilityIdentifier("live.drillResultDone")
        }
    }
    /// The finished session as a picture to share (DR-5).
    private func recapCard(_ recap: SessionRecap) -> some View {
        Card(padding: 16) {
            HStack {
                Text("SESSION RECAP").font(Theme.Fonts.eyebrow).tracking(1.4).foregroundStyle(Theme.Palette.inkMuted)
                Spacer()
                Button("Dismiss") { session.dismissRecap() }
                    .buttonStyle(.plain).font(Theme.Fonts.link).foregroundStyle(Theme.Palette.limeDeep)
                    .accessibilityIdentifier("live.recapDismiss")
            }
            if let image = recapImage {
                Image(decorative: image, scale: 3).resizable().scaledToFit()
                    .frame(maxWidth: .infinity).padding(.top, 8)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityElement()
                    .accessibilityLabel("Session recap card, \(recap.hits) hits")
                    .accessibilityIdentifier("live.recapImage")
                ShareLink(item: Image(decorative: image, scale: 3),
                          preview: SharePreview(recap.title, image: Image(decorative: image, scale: 3))) {
                    Label("Share recap", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(LimeButtonStyle())
                .padding(.top, 10)
                .accessibilityIdentifier("live.recapShare")
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 20)
            }
        }
        .task(id: recap.id) { recapImage = nil; recapImage = makeRecapImage(recap) }
    }
    private func makeRecapImage(_ recap: SessionRecap) -> CGImage? {
        var still: CGImage?
        if let best = recap.best, let film = stores.history.swingFilm(session: recap.sessionId, shotId: best.id),
           film.impact < film.frames.count {
            still = RacketScene.stillImage(film.frames[film.impact], pixelHeight: 340)
        }
        return RecapImage.render(recap, unit: unit, still: still)
    }
    @ViewBuilder private var sessionButton: some View {
        if session.isRecording {
            Button {
                session.stop()
            } label: {
                Label("Finish & save", systemImage: "stop.fill")
            }
            .buttonStyle(SoftButtonStyle(destructive: true))
            .accessibilityIdentifier("live.stop")
        } else {
            Button {
                session.start(simulated: racket.isSimulated)
            } label: {
                Label("Start session", systemImage: "play.fill")
            }
            .buttonStyle(LimeButtonStyle(tall: true))
            .accessibilityIdentifier("live.start")
        }
    }

    private var stats: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let columns = [GridItem(.flexible(), spacing: Theme.Spacing.gridGap),
                           GridItem(.flexible(), spacing: Theme.Spacing.gridGap),
                           GridItem(.flexible(), spacing: Theme.Spacing.gridGap)]
            LazyVGrid(columns: columns, spacing: Theme.Spacing.gridGap) {
                StatTile(label: "Time", value: elapsed(ctx.date))
                StatTile(label: "Swings", value: "\(session.liveShots.count)")
                StatTile(label: "Sweet spot", value: session.sweetSpotRate.map { "\(Int(($0 * 100).rounded()))" } ?? "--",
                         unit: session.sweetSpotRate == nil ? "" : "%")
            }
        }
    }

    private func elapsed(_ now: Date) -> String {
        guard let start = session.activeStartedAt else { return "--" }
        let s = Int(now.timeIntervalSince(start))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
                         : String(format: "%d:%02d", s / 60, s % 60)
    }
}
