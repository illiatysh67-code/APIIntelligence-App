import Foundation

enum APIError: LocalizedError {
    case badURL
    case http(Int, String)
    case emptyReply

    var errorDescription: String? {
        switch self {
        case .badURL: return "The base URL for this key is invalid."
        case .http(let code, let body): return "Request failed (\(code)): \(body)"
        case .emptyReply: return "The model returned no text."
        }
    }
}

struct LLMClient {
    let entry: APIKeyEntry
    let apiKey: String

    func complete(model: String, messages: [ChatMessage]) async throws -> String {
        switch entry.provider {
        case .anthropic:
            return try await anthropic(model: model, messages: messages)
        case .openAI, .custom:
            return try await openAICompatible(model: model, messages: messages)
        }
    }

    private var trimmedBase: String {
        entry.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
    }

    private func post(_ urlString: String, headers: [String: String], body: [String: Any]) async throws -> [String: Any] {
        guard let url = URL(string: urlString) else { throw APIError.badURL }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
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

    private func openAICompatible(model: String, messages: [ChatMessage]) async throws -> String {
        let payload = messages.map { ["role": $0.role.rawValue, "content": $0.text] }
        let json = try await post("\(trimmedBase)/chat/completions",
                                  headers: ["Authorization": "Bearer \(apiKey)"],
                                  body: ["model": model, "messages": payload])
        guard let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let text = message["content"] as? String,
              !text.isEmpty else { throw APIError.emptyReply }
        return text
    }

    private func anthropic(model: String, messages: [ChatMessage]) async throws -> String {
        let payload = messages.map { ["role": $0.role.rawValue, "content": $0.text] }
        let json = try await post("\(trimmedBase)/messages",
                                  headers: ["x-api-key": apiKey, "anthropic-version": "2023-06-01"],
                                  body: ["model": model, "max_tokens": 2048, "messages": payload])
        guard let content = json["content"] as? [[String: Any]] else { throw APIError.emptyReply }
        let text = content.compactMap { $0["text"] as? String }.joined()
        guard !text.isEmpty else { throw APIError.emptyReply }
        return text
    }
}
