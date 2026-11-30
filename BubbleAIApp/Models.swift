import Foundation

enum ProviderKind: String, Codable, CaseIterable, Identifiable {
    case openAI, anthropic, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .openAI: return "OpenAI"
        case .anthropic: return "Anthropic"
        case .custom: return "Custom (OpenAI-compatible)"
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .openAI: return "https://api.openai.com/v1"
        case .anthropic: return "https://api.anthropic.com/v1"
        case .custom: return "https://"
        }
    }

    var defaultModels: [String] {
        switch self {
        case .openAI: return ["gpt-4o-mini", "gpt-4o", "gpt-4.1"]
        case .anthropic: return ["claude-3-5-haiku-latest", "claude-3-5-sonnet-latest"]
        case .custom: return []
        }
    }
}

struct APIKeyEntry: Identifiable, Codable {
    var id: UUID = UUID()
    var name: String
    var provider: ProviderKind
    var baseURL: String
    var models: [String]
}

struct ChatMessage: Identifiable, Codable {
    enum Role: String, Codable { case user, assistant }
    var id: UUID = UUID()
    var role: Role
    var text: String
    var date: Date = Date()
}

struct ChatThread: Identifiable, Codable {
    var id: UUID = UUID()
    var title: String = "New Chat"
    var keyID: UUID?
    var model: String?
    var messages: [ChatMessage] = []
    var updated: Date = Date()
}

enum AppearanceMode: String, Codable, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct AppSettings: Codable {
    var defaultKeyID: UUID?
    var defaultModel: String?
    var appearance: AppearanceMode = .system
}
