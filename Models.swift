import Foundation
import SwiftUI

enum AgentMode: String, CaseIterable, Identifiable {
    case faq = "FAQ"
    case interview = "Interview"

    var id: String { rawValue }
}

struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    let role: MessageRole
    let text: String
    let timestamp = Date()
}

enum MessageRole {
    case user
    case agent
}

struct FAQItem: Identifiable {
    let id = UUID()
    let topic: String
    let question: String
    let answer: String
    let tags: [String]
}

struct InterviewQuestion: Identifiable {
    let id = UUID()
    let category: String
    let prompt: String
    let modelPoints: [String]
}

struct InterviewFeedback {
    let score: Int
    let strengths: [String]
    let improvements: [String]
    let nextQuestion: InterviewQuestion
}

struct PracticeRecord: Identifiable {
    let id = UUID()
    let question: String
    let score: Int
    let feedback: String
    let date = Date()
}

@MainActor
final class PrepStore: ObservableObject {
    @Published var mode: AgentMode = .faq
    @Published var messages: [ChatMessage] = [
        ChatMessage(role: .agent, text: "Hi Jaya, I am your personal prep assistant. Ask a technical question or switch to Interview for a simulated internship interview.")
    ]
    @Published var records: [PracticeRecord] = []
    @Published var currentQuestion: InterviewQuestion = AgentBrain.shared.firstQuestion()
    @Published var isThinking = false

    var averageScore: Int {
        guard !records.isEmpty else { return 0 }
        return records.map(\.score).reduce(0, +) / records.count
    }

    var agentProvider: String {
        GeminiService.shared.isConfigured ? "Gemini API" : "Local fallback"
    }

    func send(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isThinking else { return }

        messages.append(ChatMessage(role: .user, text: trimmed))
        isThinking = true
        defer { isThinking = false }

        switch mode {
        case .faq:
            await answerFAQ(trimmed)
        case .interview:
            await evaluateInterviewAnswer(trimmed)
        }
    }

    func startInterview() {
        mode = .interview
        messages.append(ChatMessage(role: .agent, text: "Interview mode is on. Answer this like a real internship interview:\n\n\(currentQuestion.prompt)"))
    }

    func askSuggestedFAQ(_ question: String) {
        mode = .faq
        Task { await send(question) }
    }

    private func answerFAQ(_ question: String) async {
        do {
            let response = try await GeminiService.shared.answerFAQ(question)
            messages.append(ChatMessage(role: .agent, text: "Gemini FAQ Agent\n\n\(response)"))
        } catch {
            let response = AgentBrain.shared.answerFAQ(question)
            messages.append(ChatMessage(role: .agent, text: "\(response)\n\nNote: Gemini was unavailable, so I used the local fallback. \(error.localizedDescription)"))
        }
    }

    private func evaluateInterviewAnswer(_ answer: String) async {
        do {
            let feedback = try await GeminiService.shared.evaluateInterview(answer: answer, question: currentQuestion)
            let nextQuestion = AgentBrain.shared.nextQuestion(after: currentQuestion)
            let summary = "Score: \(feedback.score)/100\n\nStrengths:\n\(feedback.strengths.bulleted)\n\nImprove next:\n\(feedback.improvements.bulleted)\n\nSample stronger answer:\n\(feedback.modelAnswer)\n\nNext question:\n\(nextQuestion.prompt)"
            let recordFeedback = "Strengths: \(feedback.strengths.joined(separator: " ")) Improve next: \(feedback.improvements.joined(separator: " "))"
            records.insert(PracticeRecord(question: currentQuestion.prompt, score: feedback.score, feedback: recordFeedback), at: 0)
            currentQuestion = nextQuestion
            messages.append(ChatMessage(role: .agent, text: summary))
        } catch {
            let feedback = AgentBrain.shared.evaluateAnswer(answer, for: currentQuestion)
            let summary = "Score: \(feedback.score)/100\n\nStrengths:\n\(feedback.strengths.bulleted)\n\nImprove next:\n\(feedback.improvements.bulleted)\n\nNext question:\n\(feedback.nextQuestion.prompt)\n\nNote: Gemini was unavailable, so I used the local fallback. \(error.localizedDescription)"
            let recordFeedback = "Strengths: \(feedback.strengths.joined(separator: " ")) Improve next: \(feedback.improvements.joined(separator: " "))"
            records.insert(PracticeRecord(question: currentQuestion.prompt, score: feedback.score, feedback: recordFeedback), at: 0)
            currentQuestion = feedback.nextQuestion
            messages.append(ChatMessage(role: .agent, text: summary))
        }
    }
}

private extension Array where Element == String {
    var bulleted: String {
        map { "- \($0)" }.joined(separator: "\n")
    }
}
