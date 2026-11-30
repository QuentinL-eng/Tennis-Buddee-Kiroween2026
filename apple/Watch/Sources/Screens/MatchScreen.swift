import SwiftUI

/// Match scoring: the score on top, two big panes to give a point. Long-press the score for undo or end.
struct MatchScreen: View {
    let model: WatchModel
    @State private var menu = false

    var body: some View {
        if let m = model.snapshot.match {
            board(m)
        } else {
            VStack(spacing: 8) {
                Text("MATCH").font(WatchTheme.display(26)).foregroundStyle(.white)
                Button { model.send(.startMatch) } label: {
                    Text("TENNIS SCORING").font(WatchTheme.display(17)).foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 36).background(WatchTheme.lime, in: Capsule())
                }
                .buttonStyle(.plain)
                Button { model.send(.startCount) } label: {
                    Text("COUNT POINTS").font(WatchTheme.display(17)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 36).background(WatchTheme.panel, in: Capsule())
                }
                .buttonStyle(.plain)
                if let note = model.note {
                    Text(note).font(WatchTheme.label(12)).foregroundStyle(WatchTheme.orange)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 8)
        }
    }

    private func board(_ m: WatchMatch) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: 3) {
                if m.isOver {
                    Text(m.iWon ? "YOU WON" : "\(m.opponent.uppercased()) WON")
                        .font(WatchTheme.display(30)).foregroundStyle(m.iWon ? WatchTheme.lime : .white)
                        .minimumScaleFactor(0.6).lineLimit(1)
                    Button { model.send(.endMatch) } label: {
                        Text("END MATCH").font(WatchTheme.display(16)).foregroundStyle(WatchTheme.orange)
                            .frame(maxWidth: .infinity, minHeight: 30).background(WatchTheme.brown, in: Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    HStack(spacing: 4) {
                        Text(m.pointsMe).foregroundStyle(WatchTheme.lime)
                        Text("–").foregroundStyle(WatchTheme.muted).font(WatchTheme.display(24))
                        Text(m.pointsThem).foregroundStyle(.white)
                    }
                    .font(WatchTheme.display(54))
                    .minimumScaleFactor(0.6).lineLimit(1)
                    if m.counting {
                        Text("YOU · \(m.opponent.isEmpty ? "OPP" : m.opponent.uppercased())")
                            .font(WatchTheme.label(12)).foregroundStyle(.white).lineLimit(1)
                        Text("POINTS").font(WatchTheme.label(11)).tracking(0.5).foregroundStyle(WatchTheme.muted)
                    } else {
                        row("YOU", games: m.gamesMe, serving: m.iServe, color: WatchTheme.lime)
                        row(m.opponent.isEmpty ? "OPP" : m.opponent.uppercased(), games: m.gamesThem,
                            serving: !m.iServe, color: .white)
                        Text(setLine(m)).font(WatchTheme.label(11)).tracking(0.5).foregroundStyle(WatchTheme.muted)
                            .padding(.top, 2)
                    }
                }
            }
            .padding(.horizontal, 8).padding(.top, 2)
            .contentShape(Rectangle())
            .onLongPressGesture { menu = true }
            Spacer(minLength: 4)
            if !m.isOver {
                HStack(spacing: 0) {
                    pane("+ ME", fill: WatchTheme.lime, ink: .black) { model.send(.pointMe) }
                    pane("+ \(m.opponent.isEmpty ? "THEM" : m.opponent.uppercased())", fill: WatchTheme.panel,
                         ink: .white) { model.send(.pointThem) }
                }
                .frame(height: 78)
            }
        }
        .confirmationDialog("Match", isPresented: $menu) {
            if m.canUndo { Button("Undo last point") { model.send(.undo) } }
            Button("End match", role: .destructive) { model.send(.endMatch) }
        }
    }

    /// Games in this set as seven pips, filled for each game won. A server dot sits before the name.
    private func row(_ name: String, games: Int, serving: Bool, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(serving ? WatchTheme.lime : .clear).frame(width: 5, height: 5)
            Text(name).font(WatchTheme.label(12)).foregroundStyle(.white).lineLimit(1).frame(width: 44, alignment: .leading)
            HStack(spacing: 2) {
                ForEach(0..<7, id: \.self) { i in
                    Capsule().fill(i < games ? color : Color(white: 0.2)).frame(height: 5)
                }
            }
        }
    }

    private func setLine(_ m: WatchMatch) -> String {
        var t = "SET \(m.finishedSets.count + 1)"
        if let last = m.finishedSets.last, last.count == 2 {
            t += " · SET \(m.finishedSets.count) \(last[0] > last[1] ? "WON" : "LOST") \(last[0])-\(last[1])"
        }
        return t
    }

    private func pane(_ title: String, fill: Color, ink: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(WatchTheme.display(20)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(fill)
        }
        .buttonStyle(.plain)
    }
}
