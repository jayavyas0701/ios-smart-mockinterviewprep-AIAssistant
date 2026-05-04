import Foundation

enum GeminiServiceError: LocalizedError {
    case missingAPIKey
    case badURL
    case emptyResponse
    case serverError(Int, String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Gemini API key is missing. Add it to Secrets.plist."
        case .badURL:
            return "Gemini endpoint URL could not be created."
        case .emptyResponse:
            return "Gemini returned an empty response."
        case .serverError(let status, let message):
            return "Gemini request failed (HTTP \(status)): \(message)"
        }
    }
}

struct GeminiInterviewEvaluation {
    let score: Int
    let strengths: [String]
    let improvements: [String]
    let modelAnswer: String
}

final class GeminiService {
    static let shared = GeminiService()

    private let baseURL = "https://generativelanguage.googleapis.com/v1beta/models"
    private let defaultModel = "gemini-2.5-flash"

    private init() {}

    var isConfigured: Bool {
        apiKey != nil
    }

    func answerFAQ(_ question: String) async throws -> String {
        let systemInstruction = """
        You are a Gemini-powered Personal Assistant FAQ Agent for a CMPE 277 iOS assignment.
        Teach technical concepts clearly for a student preparing for internships.
        Keep answers accurate, concise, and useful on mobile. Use 3-5 complete bullets or short paragraphs.
        Connect answers back to iOS, SwiftUI, AI agents, or interview preparation when relevant.
        Finish the answer completely and never end mid-sentence.
        """

        return try await generateText(
            prompt: "Student FAQ question: \(question)",
            systemInstruction: systemInstruction,
            temperature: 0.35,
            maxOutputTokens: 1400
        )
    }

    func evaluateInterview(answer: String, question: InterviewQuestion) async throws -> GeminiInterviewEvaluation {
        let systemInstruction = """
        You are a real-time internship interview preparation agent.
        Evaluate the student's answer for clarity, structure, technical depth, specificity, and internship readiness.
        Return valid JSON only. Do not wrap it in Markdown.
        Required JSON schema:
        {
          "score": 0,
          "strengths": ["short strength"],
          "improvements": ["specific improvement"],
          "modelAnswer": "a stronger sample answer the student can learn from"
        }
        """

        let prompt = """
        Interview category: \(question.category)
        Interview question: \(question.prompt)
        Expected signal points: \(question.modelPoints.joined(separator: ", "))

        Student answer:
        \(answer)
        """

        let rawJSON = try await generateText(
            prompt: prompt,
            systemInstruction: systemInstruction,
            temperature: 0.25,
            maxOutputTokens: 1800,
            responseMimeType: "application/json"
        )

        let cleaned = cleanJSON(rawJSON)
        guard let data = cleaned.data(using: .utf8) else {
            throw GeminiServiceError.emptyResponse
        }

        let decoded = try JSONDecoder().decode(GeminiInterviewEvaluationResponse.self, from: data)
        return GeminiInterviewEvaluation(
            score: min(100, max(0, decoded.score)),
            strengths: decoded.strengths,
            improvements: decoded.improvements,
            modelAnswer: decoded.modelAnswer
        )
    }

    private func generateText(
        prompt: String,
        systemInstruction: String,
        temperature: Double,
        maxOutputTokens: Int,
        responseMimeType: String? = nil
    ) async throws -> String {
        guard let apiKey else { throw GeminiServiceError.missingAPIKey }
        guard let url = URL(string: "\(baseURL)/\(modelName):generateContent") else {
            throw GeminiServiceError.badURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")

        let body = GeminiGenerateRequest(
            systemInstruction: GeminiContent(parts: [GeminiPart(text: systemInstruction)]),
            contents: [GeminiContent(role: "user", parts: [GeminiPart(text: prompt)])],
            generationConfig: GeminiGenerationConfig(
                temperature: temperature,
                maxOutputTokens: maxOutputTokens,
                responseMimeType: responseMimeType,
                thinkingConfig: GeminiThinkingConfig(thinkingBudget: 0)
            )
        )
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: request)
        if let httpResponse = response as? HTTPURLResponse, !(200...299).contains(httpResponse.statusCode) {
            let message = geminiErrorMessage(from: data) ?? "Check your Gemini API key, project API enablement, and key restrictions."
            throw GeminiServiceError.serverError(httpResponse.statusCode, message)
        }

        let decoded = try JSONDecoder().decode(GeminiGenerateResponse.self, from: data)
        let text = decoded.candidates?
            .map { $0.content.parts.compactMap(\.text).joined(separator: "\n") }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let text, !text.isEmpty else { throw GeminiServiceError.emptyResponse }
        return text
    }

    private var apiKey: String? {
        guard let key = configuration["GEMINI_API_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !key.isEmpty,
              !key.contains("PASTE_YOUR_GEMINI_API_KEY_HERE") else {
            return nil
        }
        return key
    }

    private var modelName: String {
        let configured = configuration["GEMINI_MODEL"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        return configured?.isEmpty == false ? configured! : defaultModel
    }

    private var configuration: [String: String] {
        guard let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let dictionary = plist as? [String: String] else {
            return [:]
        }
        return dictionary
    }

    private func geminiErrorMessage(from data: Data) -> String? {
        guard let decoded = try? JSONDecoder().decode(GeminiErrorResponse.self, from: data) else {
            return nil
        }

        if decoded.error.status == "PERMISSION_DENIED" {
            return "Gemini API is disabled or not allowed for this API key's Google Cloud project. Enable the Generative Language API in Google Cloud, wait a few minutes, then retry."
        }

        return decoded.error.message
    }

    private func cleanJSON(_ text: String) -> String {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```json") {
            cleaned.removeFirst("```json".count)
        } else if cleaned.hasPrefix("```") {
            cleaned.removeFirst("```".count)
        }
        if cleaned.hasSuffix("```") {
            cleaned.removeLast("```".count)
        }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)

        if let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}"), start <= end {
            return String(cleaned[start...end])
        }
        return cleaned
    }
}

private struct GeminiGenerateRequest: Encodable {
    let systemInstruction: GeminiContent
    let contents: [GeminiContent]
    let generationConfig: GeminiGenerationConfig
}

private struct GeminiContent: Codable {
    let role: String?
    let parts: [GeminiPart]

    init(role: String? = nil, parts: [GeminiPart]) {
        self.role = role
        self.parts = parts
    }

    enum CodingKeys: String, CodingKey {
        case role
        case parts
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(role, forKey: .role)
        try container.encode(parts, forKey: .parts)
    }
}

private struct GeminiPart: Codable {
    let text: String?

    init(text: String?) {
        self.text = text
    }
}

private struct GeminiGenerationConfig: Encodable {
    let temperature: Double
    let maxOutputTokens: Int
    let responseMimeType: String?
    let thinkingConfig: GeminiThinkingConfig?
}

private struct GeminiThinkingConfig: Encodable {
    let thinkingBudget: Int
}

private struct GeminiGenerateResponse: Decodable {
    let candidates: [GeminiCandidate]?
}

private struct GeminiCandidate: Decodable {
    let content: GeminiContent
}

private struct GeminiInterviewEvaluationResponse: Decodable {
    let score: Int
    let strengths: [String]
    let improvements: [String]
    let modelAnswer: String
}

private struct GeminiErrorResponse: Decodable {
    let error: GeminiAPIError
}

private struct GeminiAPIError: Decodable {
    let code: Int
    let message: String
    let status: String
}
