import SwiftUI

/// Players (APP-14): choose who is playing, add and delete players. Opened from Home's profile button and Settings.
struct PlayersView: View {
    let stores: AppStores
    @State private var name = ""
    @State private var rightHanded = true
    @State private var pendingDelete: Player?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Screen("Players", eyebrow: "Who is playing", trailing: {
            Button("Done") { dismiss() }
                .buttonStyle(.plain)
                .font(Theme.Fonts.link)
                .foregroundStyle(Theme.Palette.limeDeep)
                .accessibilityIdentifier("players.done")
        }) {
            if stores.players.players.isEmpty {
                Text("No players yet. Add one below.").font(Theme.Fonts.caption).foregroundStyle(Theme.Palette.inkMuted)
            }
            VStack(spacing: 10) {
                ForEach(stores.players.players) { p in
                    let active = stores.players.active?.id == p.id
                    Button { stores.players.select(p.id) } label: {
                        HStack(spacing: 12) {
                            Text(p.initials).font(Theme.Fonts.captionHeavy).foregroundStyle(Theme.Palette.ink)
                                .frame(width: 43, height: 43)
                                .background(Circle().fill(active ? Theme.Palette.lime : Theme.Palette.hairline))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).font(Theme.Fonts.rowTitle).foregroundStyle(Theme.Palette.ink)
                                Text(p.rightHanded ? "Right-handed" : "Left-handed").font(Theme.Fonts.caption)
                                    .foregroundStyle(Theme.Palette.inkMuted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            if active {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.Palette.limeDeep)
                            }
                        }
                        .padding(12)
                        .cardSurface(cornerRadius: Theme.Radius.row)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Delete player", systemImage: "trash", role: .destructive) { pendingDelete = p }
                    }
                }
            }
            SectionTitle("Add player")
            Card(padding: 16) {
                TextField("Name", text: $name)
                    .font(Theme.Fonts.sectionTitle)
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Theme.Palette.canvas))
                    .accessibilityIdentifier("players.name")
                Picker("Hand", selection: $rightHanded) {
                    Text("Right-handed").tag(true)
                    Text("Left-handed").tag(false)
                }
                .pickerStyle(.segmented)
                .padding(.top, 12)
                Button {
                    stores.players.add(name: name, rightHanded: rightHanded)
                    name = ""
                } label: {
                    Label("Add player", systemImage: "person.badge.plus")
                }
                .buttonStyle(LimeButtonStyle())
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                .padding(.top, 14)
                .accessibilityIdentifier("players.add")
            }
        }
        .confirmationDialog("Delete \(pendingDelete?.name ?? "player")?",
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("Delete player", role: .destructive) {
                if let p = pendingDelete { stores.players.delete(p.id) }
            }
        } message: {
            Text("Their sessions and matches stay in History.")
        }
    }
}
