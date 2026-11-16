import SwiftUI

/// Match scoring (APP-13, APP-14): set up, score by buttons or racket taps, end and save, past matches.
struct MatchView: View {
    let stores: AppStores
    @State private var opponent = ""
    @State private var bestOf = 3
    @State private var confirmEnd = false

    private var match: MatchStore { stores.match }

    var body: some View {
        List {
            if let score = match.score {
                scoreboard(score)
                Section {
                    HStack(spacing: 12) {
                        Button("I won") { match.point(.me) }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("match.iWon")
                        Button("They won") { match.point(.them) }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("match.theyWon")
                    }
                    .frame(maxWidth: .infinity)
                    .disabled(score.isOver)
                    Button("Undo last point", systemImage: "arrow.uturn.backward") { match.undo() }
                        .disabled(!score.canUndo)
                        .accessibilityIdentifier("match.undo")
                    Button(score.isOver ? "Save match" : "End match", systemImage: "flag.checkered") {
                        if score.isOver { match.end() } else { confirmEnd = true }
                    }
                    .accessibilityIdentifier("match.end")
                } footer: {
                    Text("Racket taps: 1 tap = your point, 2 taps = their point, 3 taps = undo.")
                }
                if stores.racket.isSimulated && stores.racket.isConnected {
                    Section("Simulated taps") {
                        HStack {
                            ForEach(1...3, id: \.self) { n in
                                Button("\(n) tap\(n > 1 ? "s" : "")") { stores.racket.simulateTap(n) }
                                    .buttonStyle(.bordered)
                                    .accessibilityIdentifier("match.tap\(n)")
                            }
                        }
                    }
                }
            } else {
                setup
            }
            if !match.history.isEmpty {
                Section("Past matches") {
                    ForEach(match.history) { m in
                        HStack {
                            VStack(alignment: .leading) {
                                Text("vs \(m.opponent)").font(Theme.Fonts.rowTitle)
                                Text(m.date.formatted(date: .abbreviated, time: .shortened)).font(Theme.Fonts.caption)
                                    .foregroundStyle(Theme.Palette.inkMuted)
                            }
                            Spacer()
                            Text(m.sets).monospacedDigit()
                            Text(m.won ? "W" : "L").font(Theme.Fonts.button)
                                .foregroundStyle(m.won ? Theme.Palette.limeDeep : Theme.Palette.amber)
                        }
                        .swipeActions { Button("Delete", role: .destructive) { match.delete(m.id) } }
                    }
                }
            }
        }
        .navigationTitle("Match")
        .confirmationDialog("End the match now?", isPresented: $confirmEnd) {
            Button("End and save") { match.end() }
        } message: {
            Text("The score so far is saved.")
        }
    }

    private var setup: some View {
        Section("New match") {
            LabeledContent("Player") {
                Button(stores.players.active?.name ?? "Add player") { stores.router.showPlayers = true }
                    .accessibilityIdentifier("match.player")
            }
            TextField("Opponent name", text: $opponent)
                .accessibilityIdentifier("match.opponent")
            Picker("Format", selection: $bestOf) {
                Text("1 set").tag(1)
                Text("Best of 3").tag(3)
                Text("Best of 5").tag(5)
            }
            Toggle("Announce score", isOn: Binding(get: { stores.settings.speakScore },
                                                   set: { stores.settings.setSpeakScore($0) }))
            Button("Start match", systemImage: "play.fill") { match.start(opponent: opponent, bestOf: bestOf) }
                .accessibilityIdentifier("match.start")
        }
    }

    private func scoreboard(_ s: RacketKitScore) -> some View {
        let points = s.pointDisplay
        return Section {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                GridRow {
                    Text("")
                    ForEach(Array(s.finishedSets.enumerated()), id: \.offset) { i, _ in Text("S\(i + 1)") }
                    Text("Games")
                    Text("Points")
                }
                .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
                row(stores.players.active?.firstName ?? "You", sets: s.finishedSets.map(\.me), games: s.games.me,
                    points: points.me)
                row(match.opponent, sets: s.finishedSets.map(\.them), games: s.games.them, points: points.them)
            }
            if let w = s.winner {
                Text(w == .me ? "You won the match" : "\(match.opponent) won the match")
                    .font(Theme.Fonts.sectionTitle).foregroundStyle(Theme.Palette.limeDeep)
            } else {
                Text(s.inTieBreak ? "Tie-break" : s.pointCall.capitalized).font(Theme.Fonts.caption)
            }
        }
    }

    private func row(_ name: String, sets: [Int], games: Int, points: String) -> some View {
        GridRow {
            Text(name).font(Theme.Fonts.rowTitle).lineLimit(1)
            ForEach(Array(sets.enumerated()), id: \.offset) { Text("\($1)").monospacedDigit() }
            Text("\(games)").font(Theme.Fonts.sectionTitle).monospacedDigit()
            Text(points).font(Theme.Fonts.sectionTitle).foregroundStyle(Theme.Palette.limeDeep).monospacedDigit()
        }
    }
}
