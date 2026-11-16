import SwiftUI

/// All sessions (APP-12). Swipe or long-press to rename or delete.
struct HistoryView: View {
    let stores: AppStores
    @State private var renaming: SessionSummary?
    @State private var newTitle = ""

    var body: some View {
        List {
            if stores.history.sessions.isEmpty {
                ContentUnavailableView("No sessions yet", systemImage: "figure.tennis",
                                       description: Text("Start a session on Home or Live."))
            }
            ForEach(stores.history.sessions) { s in
                NavigationLink(value: HomeRoute.session(s.id)) {
                    SessionRow(session: s, speedUnit: stores.settings.speedUnit)
                }
                .listRowSeparator(.hidden)
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) { stores.history.delete(s.id) }
                    Button("Rename", systemImage: "pencil") { beginRename(s) }
                }
                .contextMenu {
                    Button("Rename session", systemImage: "pencil") { beginRename(s) }
                    Button("Delete", systemImage: "trash", role: .destructive) { stores.history.delete(s.id) }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Sessions")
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
        List {
            if let s = summary {
                Section {
                    LabeledContent("Date", value: s.date.formatted(date: .abbreviated, time: .shortened))
                    LabeledContent("Swings", value: "\(s.swingCount)")
                    LabeledContent("Average swing", value: s.averageSwingSpeed.map { "\(unit.format($0)) \(unit.label)" } ?? "--")
                    if s.simulated { Label("Recorded with the simulated racket", systemImage: "wand.and.stars") }
                }
            }
            Section("Shots") {
                if shots.isEmpty { Text("No shots in this session.").foregroundStyle(Theme.Palette.inkMuted) }
                ForEach(shots) { shot in
                    NavigationLink(value: HomeRoute.shot(session: sessionId, shot: shot.id)) {
                        ShotRow(shot: shot, speedUnit: unit)
                    }
                }
            }
        }
        .navigationTitle(summary?.title ?? "Session")
        .toolbar {
            Menu("More", systemImage: "ellipsis.circle") {
                Button("Rename session", systemImage: "pencil") {
                    newTitle = summary?.title ?? ""
                    renaming = summary
                }
                Button("Delete session", systemImage: "trash", role: .destructive) { confirmDelete = true }
            }
            .accessibilityIdentifier("session.more")
        }
        .renameAlert(item: $renaming, title: $newTitle) { stores.history.rename($0.id, to: newTitle) }
        .confirmationDialog("Delete this session and its shots?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) {
                stores.history.delete(sessionId)
                dismiss()
            }
        }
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
