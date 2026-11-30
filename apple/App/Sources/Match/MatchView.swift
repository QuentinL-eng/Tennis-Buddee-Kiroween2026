import SwiftUI

/// Match scoring (APP-13, APP-14). A TV-style scoreboard on Home's dark card, two big tap panels to score the
/// point, racket taps too, and past matches.
struct MatchView: View {
    let stores: AppStores
    @State private var opponent = ""
    @State private var bestOf = 3
    @State private var iServeFirst = true
    @State private var mode = ScoringMode.tennis
    @State private var confirmEnd = false

    private var match: MatchStore { stores.match }
    private var me: String { stores.players.active?.firstName ?? "You" }

    var body: some View {
        Screen("Match", eyebrow: eyebrow) {
            if match.isPlaying {
                if let score = match.score {
                    Scoreboard(score: score, me: me, them: match.opponent)
                } else if let count = match.count {
                    CountScoreboard(count: count, me: me, them: match.opponent)
                }
                pointPanels(over: isOver).padding(.top, 14)
                HStack(spacing: 10) {
                    Button {
                        match.undo()
                    } label: {
                        Label("Undo", systemImage: "arrow.uturn.backward")
                    }
                    .buttonStyle(SoftButtonStyle())
                    .disabled(!match.canUndo)
                    .opacity(match.canUndo ? 1 : 0.5)
                    .accessibilityIdentifier("match.undo")
                    Button {
                        if isOver { match.end() } else { confirmEnd = true }
                    } label: {
                        Label(isOver ? "Save match" : "End match", systemImage: "flag.checkered")
                    }
                    .buttonStyle(SoftButtonStyle(destructive: !isOver))
                    .accessibilityIdentifier("match.end")
                }
                .padding(.top, 10)
                tapHelp.padding(.top, 14)
            } else {
                setup
            }
            if !match.history.isEmpty { pastMatches }
        }
        .confirmationDialog("End the match now?", isPresented: $confirmEnd) {
            Button("End and save") { match.end() }
        } message: {
            Text("The score so far is saved.")
        }
    }

    // MARK: Scoring

    private var isOver: Bool { match.score?.isOver ?? false }

    private var eyebrow: String {
        switch match.mode {
        case .tennis?: "\(formatName(match.bestOf)) · live"
        case .count?: "Points · live"
        case nil: "Keep score"
        }
    }

    private func pointPanels(over: Bool) -> some View {
        HStack(spacing: 10) {
            panel(name: me, filled: true, id: "match.iWon", label: "I won") { match.point(.me) }
            panel(name: match.opponent, filled: false, id: "match.theyWon", label: "They won") { match.point(.them) }
        }
        .disabled(over)
        .opacity(over ? 0.5 : 1)
    }

    private func panel(name: String, filled: Bool, id: String, label: String,
                       action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundStyle(filled ? Theme.Palette.limeDeep : Theme.Palette.ink)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(filled ? Theme.Palette.inkOnDark : MetricAccent.lime.background))
                Text("Point").font(Theme.Fonts.caption).foregroundStyle(filled ? Theme.Palette.ink : Theme.Palette.inkMuted)
                Text(name).font(Theme.Fonts.sectionTitle).foregroundStyle(Theme.Palette.ink).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 156)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .fill(filled ? Theme.Palette.lime : Theme.Palette.surface)
            )
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .strokeBorder(filled ? Color.clear : Theme.Palette.hairline))
            .shadow(color: (filled ? Theme.Palette.limeDeep : Theme.Palette.ink).opacity(filled ? 0.17 : 0.05),
                    radius: 9, y: 7)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label): point to \(name)")
        .accessibilityIdentifier(id)
    }

    private var tapHelp: some View {
        Card(padding: 14) {
            HStack(spacing: 12) {
                Image(systemName: "hand.tap.fill")
                    .foregroundStyle(MetricAccent.lime.foreground)
                    .frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.tile).fill(MetricAccent.lime.background))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Score with the racket").font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink)
                    Text("2 taps on the face: your point · 2 on the edge: theirs")
                        .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
                }
            }
            if stores.racket.isSimulated && stores.racket.isConnected {
                HStack(spacing: 8) {
                    Button("2 on face") { stores.racket.simulateTap(2, side: .face) }
                        .buttonStyle(PillButtonStyle())
                        .accessibilityIdentifier("match.tapFace")
                    Button("2 on edge") { stores.racket.simulateTap(2, side: .edge) }
                        .buttonStyle(PillButtonStyle())
                        .accessibilityIdentifier("match.tapEdge")
                }
                .padding(.top, 12)
            }
        }
    }

    // MARK: Setup

    private var setup: some View {
        VStack(alignment: .leading, spacing: 0) {
            FeatureCard {
                StatusPill(title: "NEW MATCH")
                Text("Who are you playing?")
                    .font(Theme.Fonts.title).tracking(-0.9).foregroundStyle(Theme.Palette.inkOnDark)
                    .padding(.top, 14)
                TextField("", text: $opponent, prompt: Text("Opponent name").foregroundStyle(Theme.Palette.inkOnDarkMuted))
                    .font(Theme.Fonts.sectionTitle)
                    .foregroundStyle(Theme.Palette.inkOnDark)
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.08)))
                    .padding(.top, 12)
                    .accessibilityIdentifier("match.opponent")
            }
            SectionTitle("Scoring")
            ChipRow(items: [(ScoringMode.tennis, "Tennis"), (ScoringMode.count, "Points")], selection: $mode)
            if mode == .tennis {
                SectionTitle("Format")
                ChipRow(items: [(1, "1 set"), (3, "Best of 3"), (5, "Best of 5")], selection: $bestOf)
                SectionTitle("First to serve")
                ChipRow(items: [(true, me), (false, opponent.isEmpty ? "Opponent" : opponent)], selection: $iServeFirst)
            }
            SectionTitle("Options")
            VStack(spacing: 10) {
                Button { stores.router.showPlayers = true } label: {
                    NavRow(symbol: "person.fill", accent: .blue, title: "Player",
                           subtitle: stores.players.active?.name ?? "Add player")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("match.player")
                Card(padding: 12) {
                    Toggle(isOn: Binding(get: { stores.settings.speakScore }, set: { stores.settings.setSpeakScore($0) })) {
                        HStack(spacing: 12) {
                            Image(systemName: "speaker.wave.2.fill")
                                .foregroundStyle(MetricAccent.violet.foreground)
                                .frame(width: 36, height: 36)
                                .background(RoundedRectangle(cornerRadius: Theme.Radius.tile).fill(MetricAccent.violet.background))
                            Text("Call the score out loud").font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink)
                        }
                    }
                    .tint(Theme.Palette.limeDeep)
                }
            }
            Button {
                match.start(opponent: opponent, bestOf: bestOf, iServeFirst: iServeFirst, mode: mode)
            } label: {
                Label("Start match", systemImage: "play.fill")
            }
            .buttonStyle(LimeButtonStyle(tall: true))
            .padding(.top, 18)
            .accessibilityIdentifier("match.start")
        }
    }

    private var pastMatches: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Past matches")
            VStack(spacing: 10) {
                ForEach(match.history) { m in
                    HStack(spacing: 12) {
                        Text(m.won ? "W" : "L")
                            .font(Theme.Fonts.badgeDay)
                            .foregroundStyle(m.won ? MetricAccent.lime.foreground : MetricAccent.orange.foreground)
                            .frame(width: 46, height: 48)
                            .background(RoundedRectangle(cornerRadius: Theme.Radius.badge)
                                .fill(m.won ? MetricAccent.lime.background : MetricAccent.orange.background))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("vs \(m.opponent)").font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink)
                            Text(m.date.formatted(date: .abbreviated, time: .shortened))
                                .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(m.sets).font(Theme.Fonts.sectionTitle).monospacedDigit().foregroundStyle(Theme.Palette.ink)
                    }
                    .padding(12)
                    .cardSurface(cornerRadius: Theme.Radius.row)
                    .contextMenu {
                        Button("Delete", systemImage: "trash", role: .destructive) { match.delete(m.id) }
                    }
                }
            }
        }
    }

    private func formatName(_ n: Int) -> String { n == 1 ? "1 set" : "Best of \(n)" }
}

/// The TV scoreboard: one row per player with the serve ball, finished sets, games and the point score.
struct Scoreboard: View {
    let score: RacketKitScore
    let me: String
    let them: String

    var body: some View {
        let points = score.pointDisplay
        FeatureCard(padding: 18) {
            HStack {
                StatusPill(title: banner.text, dotColor: banner.hot ? Theme.Palette.amber : Theme.Palette.limeBright)
                Spacer()
                Text("SET \(min(score.finishedSets.count + 1, 5))")
                    .font(Theme.Fonts.eyebrow).tracking(1.3).foregroundStyle(Theme.Palette.inkOnDarkMuted)
            }
            .padding(.bottom, 14)
            row(name: me, side: .me, sets: score.finishedSets.map(\.me), games: score.games.me, point: points.me)
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1).padding(.vertical, 8)
            row(name: them, side: .them, sets: score.finishedSets.map(\.them), games: score.games.them, point: points.them)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("match.scoreboard")
    }

    private var banner: (text: String, hot: Bool) {
        if let w = score.winner { return ("\(w == .me ? me : them) WINS".uppercased(), false) }
        switch score.situation {
        case .matchPoint: return ("MATCH POINT", true)
        case .setPoint: return ("SET POINT", true)
        case .breakPoint: return ("BREAK POINT", true)
        case .gamePoint: return ("GAME POINT", false)
        case .none: return (score.inTieBreak ? "TIE-BREAK" : score.pointCall.uppercased(), false)
        }
    }

    private func row(name: String, side: RacketKitScore.Side, sets: [Int], games: Int, point: String) -> some View {
        let winning = score.winner == side
        return HStack(spacing: 12) {
            Image(systemName: "tennisball.fill")
                .font(.system(size: 13))
                .foregroundStyle(Theme.Palette.limeBright)
                .opacity(!score.isOver && score.server == side ? 1 : 0)
                .accessibilityLabel(score.server == side ? "serving" : "")
            Text(name)
                .font(Theme.Fonts.sectionTitle)
                .foregroundStyle(Theme.Palette.inkOnDark)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(sets.enumerated()), id: \.offset) { _, g in
                Text("\(g)").font(Theme.Fonts.sectionTitle).monospacedDigit()
                    .foregroundStyle(Theme.Palette.inkOnDarkMuted).frame(width: 22)
            }
            Text("\(games)")
                .font(.system(size: 30, weight: .heavy)).monospacedDigit()
                .foregroundStyle(winning ? Theme.Palette.limeOnDark : Theme.Palette.inkOnDark)
                .frame(width: 34)
            Text(point)
                .font(.system(size: 30, weight: .heavy)).monospacedDigit()
                .foregroundStyle(Theme.Palette.ink)
                .frame(width: 64, height: 50)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.Palette.lime))
                .opacity(score.isOver ? 0.35 : 1)
        }
        .accessibilityElement(children: .combine)
    }
}
