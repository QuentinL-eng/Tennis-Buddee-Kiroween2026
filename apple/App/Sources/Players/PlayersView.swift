import SwiftUI

/// Players (APP-14): choose who is playing, add and delete players. Opened from Home's profile button.
struct PlayersView: View {
    let stores: AppStores
    @State private var name = ""
    @State private var rightHanded = true
    @State private var pendingDelete: Player?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section("Who is playing") {
                if stores.players.players.isEmpty {
                    Text("No players yet. Add one below.").foregroundStyle(Theme.Palette.inkMuted)
                }
                ForEach(stores.players.players) { p in
                    Button {
                        stores.players.select(p.id)
                    } label: {
                        HStack {
                            Text(p.initials).font(Theme.Fonts.captionHeavy).frame(width: 34, height: 34)
                                .background(Circle().fill(Theme.Palette.hairline))
                            VStack(alignment: .leading) {
                                Text(p.name).foregroundStyle(Theme.Palette.ink)
                                Text(p.rightHanded ? "Right-handed" : "Left-handed").font(Theme.Fonts.caption)
                                    .foregroundStyle(Theme.Palette.inkMuted)
                            }
                            Spacer()
                            if stores.players.active?.id == p.id {
                                Image(systemName: "checkmark").foregroundStyle(Theme.Palette.limeDeep)
                            }
                        }
                    }
                    .swipeActions {
                        Button("Delete player", systemImage: "trash", role: .destructive) { pendingDelete = p }
                    }
                }
            }
            Section("Add player") {
                TextField("Name", text: $name)
                    .accessibilityIdentifier("players.name")
                Picker("Hand", selection: $rightHanded) {
                    Text("Right").tag(true)
                    Text("Left").tag(false)
                }
                .pickerStyle(.segmented)
                Button("Add player", systemImage: "person.badge.plus") {
                    stores.players.add(name: name, rightHanded: rightHanded)
                    name = ""
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityIdentifier("players.add")
            }
            Section("Units") {
                Picker("Speed", selection: Binding(get: { stores.settings.speedUnit },
                                                   set: { stores.settings.setSpeedUnit($0) })) {
                    ForEach(SpeedUnit.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            }
        }
        .navigationTitle("Players")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }.accessibilityIdentifier("players.done")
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
