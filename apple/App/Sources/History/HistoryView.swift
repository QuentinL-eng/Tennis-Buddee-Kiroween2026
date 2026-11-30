import SwiftUI

/// All sessions (APP-12). Long-press a session to rename or delete it.
struct HistoryView: View {
    let stores: AppStores
    @State private var renaming: SessionSummary?
    @State private var newTitle = ""

    var body: some View {
        DetailScreen("Sessions", eyebrow: "\(stores.history.sessions.count) saved") {
            if stores.history.sessions.isEmpty {
                Card(padding: 20) {
                    Text("No sessions yet").font(Theme.Fonts.sectionTitle).foregroundStyle(Theme.Palette.ink)
                    Text("Start a session on Home or Live.").font(Theme.Fonts.caption)
                        .foregroundStyle(Theme.Palette.inkMuted).padding(.top, 4)
                }
            }
            VStack(spacing: 10) {
                ForEach(stores.history.sessions) { s in
                    NavigationLink(value: HomeRoute.session(s.id)) {
                        SessionRow(session: s, speedUnit: stores.settings.speedUnit)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("history.session")
                    .contextMenu {
                        Button("Rename session", systemImage: "pencil") { beginRename(s) }
                        Button("Delete", systemImage: "trash", role: .destructive) { stores.history.delete(s.id) }
                    }
                }
            }
        }
        .renameAlert(item: $renaming, title: $newTitle) { stores.history.rename($0.id, to: newTitle) }
    }

    private func beginRename(_ s: SessionSummary) {
        newTitle = s.title
        renaming = s
    }
}

/// One session: summary numbers and its shots.
struct SessionDetailView: View {
    let stores: AppStores
    let sessionId: UUID
    @State private var renaming: SessionSummary?
    @State private var newTitle = ""
    @State private var confirmDelete = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let unit = stores.settings.speedUnit
        let summary = stores.history.sessions.first { $0.id == sessionId } ?? stores.history.summary(sessionId)
        let shots = stores.history.shots(in: sessionId)
        DetailScreen(summary?.title ?? "Session",
                     eyebrow: summary?.date.formatted(date: .abbreviated, time: .shortened),
                     trailing: { menu(summary) }) {
            if let s = summary {
                let columns = [GridItem(.flexible(), spacing: Theme.Spacing.gridGap),
                               GridItem(.flexible(), spacing: Theme.Spacing.gridGap),
                               GridItem(.flexible(), spacing: Theme.Spacing.gridGap)]
                LazyVGrid(columns: columns, spacing: Theme.Spacing.gridGap) {
                    StatTile(label: "Swings", value: "\(s.swingCount)")
                    StatTile(label: "Avg swing", value: s.averageSwingSpeed.map(unit.format) ?? "--", unit: unit.label)
                    StatTile(label: "Time", value: "\(Int((s.durationSeconds / 60).rounded()))", unit: "min")
                }
                if s.simulated {
                    Label("Recorded with the simulated racket", systemImage: "wand.and.stars")
                        .font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted).padding(.top, 10)
                }
            }
            SectionTitle("Shots", trailing: "\(shots.count)")
            if shots.isEmpty {
                Text("No shots in this session.").font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
            }
            VStack(spacing: 10) {
                ForEach(shots) { shot in
                    NavigationLink(value: HomeRoute.shot(session: sessionId, shot: shot.id)) {
                        ShotRow(shot: shot, speedUnit: unit)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .renameAlert(item: $renaming, title: $newTitle) { stores.history.rename($0.id, to: newTitle) }
        .confirmationDialog("Delete this session and its shots?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) {
                stores.history.delete(sessionId)
                dismiss()
            }
        }
    }

    private func menu(_ summary: SessionSummary?) -> some View {
        Menu {
            Button("Rename session", systemImage: "pencil") {
                newTitle = summary?.title ?? ""
                renaming = summary
            }
            Button("Delete session", systemImage: "trash", role: .destructive) { confirmDelete = true }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Theme.Palette.ink)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Theme.Palette.surface))
                .overlay(Circle().strokeBorder(Theme.Palette.hairline))
        }
        .accessibilityLabel("More")
        .accessibilityIdentifier("session.more")
    }
}

extension View {
    func renameAlert(item: Binding<SessionSummary?>, title: Binding<String>,
                     save: @escaping (SessionSummary) -> Void) -> some View {
        alert("Rename session", isPresented: Binding(get: { item.wrappedValue != nil },
                                                     set: { if !$0 { item.wrappedValue = nil } })) {
            TextField("Name", text: title)
            Button("Save") { if let s = item.wrappedValue { save(s) } }
            Button("Cancel", role: .cancel) {}
        }
    }
}
