import Foundation

enum AIProvider: String, Codable, CaseIterable, Identifiable {
    case claude, openAICompatible
    var id: String { rawValue }
    var title: String { self == .claude ? "Claude (Anthropic)" : "OpenAI-compatible" }
    var defaultModel: String { self == .claude ? "claude-sonnet-5-6" : "" }
    var defaultBaseURL: String { "https://api.openai.com/v1" }
}

struct AIConfig: Equatable {
    var provider: AIProvider
    var model: String
    var baseURL: String
    var key: String

    /// nil when no key is saved. Everything else in the app works without one.
    static func current(_ settings: AppSettings) -> AIConfig? {
        guard let key = Keychain.get(account: settings.aiProvider.rawValue), !key.isEmpty else { return nil }
        let model = settings.aiModel.trimmingCharacters(in: .whitespaces)
        guard !model.isEmpty else { return nil }
        return AIConfig(provider: settings.aiProvider, model: model, baseURL: settings.aiBaseURL, key: key)
    }
}

enum AIError: LocalizedError, Equatable {
    case badURL, offline, unauthorized, rateLimited, server(Int, String), unreadable, empty

    var errorDescription: String? {
        switch self {
        case .badURL: return "The address in AI settings isn't valid. It must start with https://."
        case .offline: return "You're offline. The answer is saved, so you can ask for feedback later."
        case .unauthorized: return "The AI key was refused. Check it in Settings."
        case .rateLimited: return "The AI service is busy or your limit is reached. Try again in a few minutes."
        case .server(let code, let message): return message.isEmpty ? "The AI service returned an error (\(code))." : "\(message) (\(code))"
        case .unreadable: return "The feedback came back in a form BandUp couldn't read. Try again."
        case .empty: return "The AI service sent an empty reply. Try again."
        }
    }
}

/// Sends one prompt and returns the text of the reply.
struct AIClient {
    let config: AIConfig
    var session: URLSession = .shared

    static func request(_ config: AIConfig, prompt: String, maxTokens: Int = 8000) throws -> URLRequest {
        let address: String
        var body: [String: Any] = ["model": config.model, "messages": [["role": "user", "content": prompt]]]
        switch config.provider {
        case .claude:
            address = "https://api.anthropic.com/v1/messages"
            body["max_tokens"] = maxTokens
        case .openAICompatible:
            var base = config.baseURL.trimmingCharacters(in: .whitespaces)
            while base.hasSuffix("/") { base.removeLast() }
            address = base + "/chat/completions"
        }
        guard let url = URL(string: address), url.scheme == "https", url.host != nil else { throw AIError.badURL }
        var r = URLRequest(url: url, timeoutInterval: 150)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "content-type")
        switch config.provider {
        case .claude:
            r.setValue(config.key, forHTTPHeaderField: "x-api-key")
            r.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        case .openAICompatible:
            r.setValue("Bearer \(config.key)", forHTTPHeaderField: "authorization")
        }
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        return r
    }

    static func text(from data: Data, provider: AIProvider) throws -> String {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw AIError.unreadable }
        var out = ""
        switch provider {
        case .claude:
            let blocks = json["content"] as? [[String: Any]] ?? []
            out = blocks.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined()
        case .openAICompatible:
            let choices = json["choices"] as? [[String: Any]] ?? []
            out = (choices.first?["message"] as? [String: Any])?["content"] as? String ?? ""
        }
        guard !out.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw AIError.empty }
        return out
    }

    func send(_ prompt: String, maxTokens: Int = 8000) async throws -> String {
        let request = try Self.request(config, prompt: prompt, maxTokens: maxTokens)
        let data: Data, response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let e as URLError where [.notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .dataNotAllowed].contains(e.code) {
            throw AIError.offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            switch status {
            case 401, 403: throw AIError.unauthorized
            case 429, 529: throw AIError.rateLimited
            default:
                let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                let message = (json?["error"] as? [String: Any])?["message"] as? String ?? ""
                throw AIError.server(status, String(message.prefix(200)))
            }
        }
        return try Self.text(from: data, provider: config.provider)
    }
}

/// Reads the marking out of the model's reply. Accepts extra text or a code fence around the JSON.
enum FeedbackParser {
    static func parse(_ text: String, criteria: [String]) throws -> AIFeedback {
        guard let a = text.firstIndex(of: "{"), let b = text.lastIndex(of: "}"), a < b,
              let json = try? JSONSerialization.jsonObject(with: Data(text[a...b].utf8)) as? [String: Any] else { throw AIError.unreadable }

        func number(_ v: Any?) -> Double? {
            if let d = v as? Double { return d }
            if let i = v as? Int { return Double(i) }
            if let s = v as? String { return Double(s.trimmingCharacters(in: .whitespaces)) }
            return nil
        }
        func clamp(_ d: Double) -> Double { min(9, max(0, Bands.roundHalf(d))) }

        let list = (json["criteria"] as? [[String: Any]] ?? []).compactMap { c -> AIFeedback.Criterion? in
            guard let name = c["name"] as? String, let band = number(c["band"]) else { return nil }
            return .init(name: name, band: clamp(band), comment: c["comment"] as? String ?? "")
        }
        guard !list.isEmpty else { throw AIError.unreadable }
        // Work the overall out from the criteria, so the numbers always agree.
        let overall = clamp(list.map(\.band).reduce(0, +) / Double(list.count))
        let corrections = (json["corrections"] as? [[String: Any]] ?? []).compactMap { c -> AIFeedback.Correction? in
            guard let o = c["original"] as? String, let n = c["better"] as? String, o != n else { return nil }
            return .init(original: o, better: n, why: c["why"] as? String ?? "")
        }
        let improved = (json["improved"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return AIFeedback(overall: overall, criteria: list, strengths: json["strengths"] as? [String] ?? [],
                          corrections: corrections, priorities: json["priorities"] as? [String] ?? [], improved: improved)
    }
}
