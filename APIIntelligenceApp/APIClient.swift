import Foundation

struct LLMReply {
    var text: String
    var imageData: Data?
    var inputTokens: Int
    var outputTokens: Int
}

enum APIError: LocalizedError {
    case badURL
    case http(Int, String)
    case emptyReply
    case unsupported(String)

    var errorDescription: String? {
        switch self {
        case .badURL: return "The base URL for this key is invalid."
        case .http(let code, let body): return "Request failed (\(code)): \(body)"
        case .emptyReply: return "The model returned nothing."
        case .unsupported(let message): return message
        }
    }

    /// True when the provider says the account is out of credits or quota.
    var isOutOfCredits: Bool {
        guard case .http(let code, let body) = self else { return false }
        if code == 402 { return true }
        let b = body.lowercased()
        return b.contains("insufficient_quota") || b.contains("credit balance")
            || b.contains("quota") || b.contains("billing")
    }
}

struct LLMClient {
    let entry: APIKeyEntry
    let apiKey: String

    private var base: String {
        entry.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
    }

    func complete(model: String, messages: [ChatMessage]) async throws -> LLMReply {
        // Assistant messages with no text (e.g. generated images) aren't sent back.
        let history = messages.filter { !($0.role == .assistant && $0.text.isEmpty) }
        if entry.provider == .anthropic {
            return try await anthropicChat(model: model, messages: history)
        }
        return try await openAIChat(model: model, messages: history)
    }

    func generateImage(prompt: String, model: String) async throws -> LLMReply {
        guard entry.provider != .anthropic else {
            throw APIError.unsupported("Anthropic keys can't generate images. Use an OpenAI or Google key.")
        }
        let json = try await post("\(base)/images/generations",
                                  headers: ["Authorization": "Bearer \(apiKey)"],
                                  body: ["model": model, "prompt": prompt, "n": 1, "size": "1024x1024"])
        guard let items = json["data"] as? [[String: Any]], let first = items.first else {
            throw APIError.emptyReply
        }
        var image: Data?
        if let b64 = first["b64_json"] as? String {
            image = Data(base64Encoded: b64)
        } else if let urlString = first["url"] as? String, let url = URL(string: urlString) {
            image = try await URLSession.shared.data(from: url).0
        }
        guard let data = image else { throw APIError.emptyReply }
        return LLMReply(text: "", imageData: data, inputTokens: 0, outputTokens: 0)
    }

    private func openAIChat(model: String, messages: [ChatMessage]) async throws -> LLMReply {
        let payload: [[String: Any]] = messages.map { openAIMessage($0) }
        let json = try await post("\(base)/chat/completions",
                                  headers: ["Authorization": "Bearer \(apiKey)"],
                                  body: ["model": model, "messages": payload])
        guard let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let text = message["content"] as? String, !text.isEmpty else {
            throw APIError.emptyReply
        }
        let usage = json["usage"] as? [String: Any]
        return LLMReply(text: text, imageData: nil,
                        inputTokens: (usage?["prompt_tokens"] as? Int) ?? 0,
                        outputTokens: (usage?["completion_tokens"] as? Int) ?? 0)
    }

    private func anthropicChat(model: String, messages: [ChatMessage]) async throws -> LLMReply {
        let payload: [[String: Any]] = messages.map { anthropicMessage($0) }
        let json = try await post("\(base)/messages",
                                  headers: ["x-api-key": apiKey, "anthropic-version": "2023-06-01"],
                                  body: ["model": model, "max_tokens": 2048, "messages": payload])
        guard let content = json["content"] as? [[String: Any]] else { throw APIError.emptyReply }
        let text = content.compactMap { $0["text"] as? String }.joined()
        guard !text.isEmpty else { throw APIError.emptyReply }
        let usage = json["usage"] as? [String: Any]
        return LLMReply(text: text, imageData: nil,
                        inputTokens: (usage?["input_tokens"] as? Int) ?? 0,
                        outputTokens: (usage?["output_tokens"] as? Int) ?? 0)
    }

    private func openAIMessage(_ m: ChatMessage) -> [String: Any] {
        guard m.role == .user, let data = m.imageData else {
            return ["role": m.role.rawValue, "content": m.text]
        }
        let parts: [[String: Any]] = [
            ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + data.base64EncodedString()]],
            ["type": "text", "text": m.text.isEmpty ? "What is in this image?" : m.text]
        ]
        return ["role": "user", "content": parts]
    }

    private func anthropicMessage(_ m: ChatMessage) -> [String: Any] {
        guard m.role == .user, let data = m.imageData else {
            return ["role": m.role.rawValue, "content": m.text]
        }
        let parts: [[String: Any]] = [
            ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": data.base64EncodedString()]],
            ["type": "text", "text": m.text.isEmpty ? "What is in this image?" : m.text]
        ]
        return ["role": "user", "content": parts]
    }

    private func post(_ urlString: String, headers: [String: String], body: [String: Any]) async throws -> [String: Any] {
        guard let url = URL(string: urlString) else { throw APIError.badURL }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (field, value) in headers {
            request.setValue(value, forHTTPHeaderField: field)
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(code) else {
            throw APIError.http(code, String(data: data, encoding: .utf8) ?? "")
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw APIError.emptyReply
        }
        return json
    }
}
