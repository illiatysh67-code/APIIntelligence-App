import Foundation

enum ProviderKind: String, Codable, CaseIterable, Identifiable {
    case openAI, anthropic, google, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .openAI: return "OpenAI"
        case .anthropic: return "Anthropic"
        case .google: return "Google Gemini"
        case .custom: return "Custom (OpenAI-compatible)"
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .openAI: return "https://api.openai.com/v1"
        case .anthropic: return "https://api.anthropic.com/v1"
        case .google: return "https://generativelanguage.googleapis.com/v1beta/openai"
        case .custom: return "https://"
        }
    }

    /// Gemini 2.5 Flash and Flash-Lite are on the free tier, so they're preloaded.
    var defaultModels: [String] {
        switch self {
        case .openAI: return ["gpt-4o-mini", "gpt-4o", "gpt-4.1"]
        case .anthropic: return ["claude-3-5-haiku-latest", "claude-3-5-sonnet-latest"]
        case .google: return ["gemini-2.5-flash", "gemini-2.5-flash-lite"]
        case .custom: return []
        }
    }

    var imageModel: String? {
        switch self {
        case .openAI: return "gpt-image-1"
        case .google: return "imagen-4.0-generate-001"
        case .custom: return "dall-e-3"
        case .anthropic: return nil
        }
    }

    static func detect(from secret: String) -> ProviderKind? {
        let s = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("sk-ant-") { return .anthropic }
        if s.hasPrefix("AIza") { return .google }
        if s.hasPrefix("sk-") { return .openAI }
        return nil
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
    var imageData: Data?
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

struct KeyUsage: Codable {
    var requests: Int = 0
    var inputTokens: Int = 0
    var outputTokens: Int = 0
    var images: Int = 0
    var totalTokens: Int { inputTokens + outputTokens }
}

enum AppearanceMode: String, Codable, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct AppSettings: Codable {
    var userName: String = ""
    var defaultKeyID: UUID?
    var defaultModel: String?
    var appearance: AppearanceMode = .system
    var fallbackEnabled: Bool = false
    var highlightImportant: Bool = true
}
