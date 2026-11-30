import Foundation
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    static let maxKeys = 20

    @Published private(set) var keys: [APIKeyEntry]
    @Published private(set) var chats: [ChatThread]
    @Published private(set) var settings: AppSettings
    @Published private(set) var usageByKey: [UUID: KeyUsage]

    init() {
        keys = FileStore.load([APIKeyEntry].self, from: "keys.json", default: [])
        chats = FileStore.load([ChatThread].self, from: "chats.json", default: [])
        settings = FileStore.load(AppSettings.self, from: "settings.json", default: AppSettings())
        usageByKey = FileStore.load([UUID: KeyUsage].self, from: "usage.json", default: [:])
    }

    var canAddKey: Bool { keys.count < Self.maxKeys }

    func key(for id: UUID?) -> APIKeyEntry? {
        guard let id else { return nil }
        return keys.first { $0.id == id }
    }

    func secret(for entry: APIKeyEntry) -> String? {
        KeychainStore.read(for: entry.id)
    }

    func usage(for id: UUID?) -> KeyUsage {
        guard let id else { return KeyUsage() }
        return usageByKey[id] ?? KeyUsage()
    }

    func recordUsage(keyID: UUID, input: Int, output: Int, image: Bool) {
        var u = usageByKey[keyID] ?? KeyUsage()
        u.requests += 1
        u.inputTokens += input
        u.outputTokens += output
        if image { u.images += 1 }
        usageByKey[keyID] = u
        FileStore.save(usageByKey, to: "usage.json")
    }

    func resetUsage() {
        usageByKey = [:]
        FileStore.save(usageByKey, to: "usage.json")
    }

    @discardableResult
    func addKey(_ entry: APIKeyEntry, secret: String) -> Bool {
        guard canAddKey else { return false }
        KeychainStore.save(secret, for: entry.id)
        keys.append(entry)
        if settings.defaultKeyID == nil {
            settings.defaultKeyID = entry.id
            settings.defaultModel = entry.models.first
            FileStore.save(settings, to: "settings.json")
        }
        FileStore.save(keys, to: "keys.json")
        return true
    }

    func updateKey(_ entry: APIKeyEntry, newSecret: String?) {
        guard let i = keys.firstIndex(where: { $0.id == entry.id }) else { return }
        keys[i] = entry
        if let s = newSecret, !s.isEmpty {
            KeychainStore.save(s, for: entry.id)
        }
        if settings.defaultKeyID == entry.id,
           let model = settings.defaultModel, !entry.models.contains(model) {
            settings.defaultModel = entry.models.first
            FileStore.save(settings, to: "settings.json")
        }
        FileStore.save(keys, to: "keys.json")
    }

    func deleteKey(_ entry: APIKeyEntry) {
        KeychainStore.delete(for: entry.id)
        keys.removeAll { $0.id == entry.id }
        if settings.defaultKeyID == entry.id {
            settings.defaultKeyID = keys.first?.id
            settings.defaultModel = keys.first?.models.first
            FileStore.save(settings, to: "settings.json")
        }
        FileStore.save(keys, to: "keys.json")
    }

    func newChat() -> ChatThread {
        ChatThread(keyID: settings.defaultKeyID, model: settings.defaultModel)
    }

    /// Chats are stored only once they contain a message.
    func save(_ chat: ChatThread) {
        guard !chat.messages.isEmpty else { return }
        if let i = chats.firstIndex(where: { $0.id == chat.id }) {
            chats[i] = chat
        } else {
            chats.insert(chat, at: 0)
        }
        chats.sort { $0.updated > $1.updated }
        FileStore.save(chats, to: "chats.json")
    }

    func deleteChat(_ chat: ChatThread) {
        chats.removeAll { $0.id == chat.id }
        FileStore.save(chats, to: "chats.json")
    }

    func deleteAllChats() {
        chats = []
        FileStore.save(chats, to: "chats.json")
    }

    func updateSettings(_ mutate: (inout AppSettings) -> Void) {
        mutate(&settings)
        FileStore.save(settings, to: "settings.json")
    }
}
