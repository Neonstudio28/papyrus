import Foundation

enum Summarizer {
    private struct Message: Codable {
        var role: String
        var content: String
    }

    private struct Request: Encodable {
        var model: String
        var messages: [Message]
        var temperature: Double
    }

    private struct Response: Decodable {
        struct Choice: Decodable {
            struct Payload: Decodable { var content: String? }
            var message: Payload
        }
        var choices: [Choice]
    }

    static func summarize(
        subject: String,
        sender: String,
        body: String,
        config: AIConfig,
        style: String = "bullets"
    ) async throws -> String {
        guard let url = endpoint(from: config.baseURL) else {
            throw MailError.notConfigured("The API base URL in Settings is not valid.")
        }
        let truncated = String(body.prefix(12_000))
        let prompt = """
        Subject: \(subject)
        From: \(sender)

        \(truncated)
        """

        let instruction: String
        switch style {
        case "brief":
            instruction = """
            You summarise email for a busy inbox. Reply with plain text only — no markdown headings and no \
            preamble. Write at most two short sentences capturing what matters. Then, only if the mail \
            explicitly asks for something, one final line beginning "Next: " with the single most useful \
            action. Keep the whole reply under 60 words.
            """
        case "detailed":
            instruction = """
            You summarise email for a busy inbox. Reply with plain text only — no markdown headings and no \
            preamble. Write one compact paragraph of four to six sentences covering context, key details and \
            any deadlines. Then, only if the mail explicitly asks for something, one final line beginning \
            "Next: " with the single most useful action. Keep the whole reply under 170 words.
            """
        default:
            instruction = """
            You summarise email for a busy inbox. Reply with plain text only — no markdown headings, \
            no preamble, no restating these instructions. Use 3 to 5 short bullet lines starting with "• ". \
            Then, only if the mail explicitly asks for something, one final line beginning "Next: " with the \
            single most useful action. Keep the whole reply under 120 words.
            """
        }

        let requestBody = Request(
            model: config.model,
            messages: [
                Message(role: "system", content: instruction),
                Message(role: "user", content: prompt)
            ],
            temperature: 0.2
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(requestBody)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw MailError.server("The summariser did not respond.")
        }
        guard (200..<300).contains(http.statusCode) else {
            let detail = String(decoding: data.prefix(400), as: UTF8.self)
            throw MailError.server("Summariser error \(http.statusCode) — \(detail)")
        }
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        guard let content = decoded.choices.first?.message.content, !content.isEmpty else {
            throw MailError.server("The summariser returned an empty reply.")
        }
        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func endpoint(from base: String) -> URL? {
        var value = base.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        while value.hasSuffix("/") { value.removeLast() }
        if value.hasSuffix("/chat/completions") {
            return URL(string: value)
        }
        if value.hasSuffix("/v1") || value.hasSuffix("/openai") {
            return URL(string: value + "/chat/completions")
        }
        return URL(string: value + "/v1/chat/completions")
    }
}
