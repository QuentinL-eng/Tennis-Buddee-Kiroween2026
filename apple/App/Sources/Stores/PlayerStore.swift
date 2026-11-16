import Foundation
import Observation

/// Players (APP-14). The active player owns new sessions and matches.
@MainActor @Observable
final class PlayerStore {
    private(set) var players: [Player] = []
    @ObservationIgnored private let persistence: Persistence
    @ObservationIgnored private let settings: SettingsStore

    init(persistence: Persistence, settings: SettingsStore) {
        self.persistence = persistence
        self.settings = settings
        reload()
    }

    var active: Player? {
        players.first { $0.id == settings.activePlayerId } ?? players.first
    }

    func add(name: String, rightHanded: Bool) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        let p = PlayerRecord(name: n, rightHanded: rightHanded)
        try? persistence.insert(p)
        if settings.activePlayerId == nil { settings.setActivePlayerId(p.id) }
        reload()
    }

    func select(_ id: UUID) { settings.setActivePlayerId(id) }

    func delete(_ id: UUID) {
        if let p = persistence.players().first(where: { $0.id == id }) { try? persistence.delete(p) }
        if settings.activePlayerId == id { settings.setActivePlayerId(nil) }
        reload()
    }

    private func reload() {
        players = persistence.players().map { Player(id: $0.id, name: $0.name, rightHanded: $0.rightHanded) }
    }
}
