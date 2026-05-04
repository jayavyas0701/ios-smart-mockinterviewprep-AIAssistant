import Foundation

final class AgentBrain {
    static let shared = AgentBrain()

    private let faqItems: [FAQItem]
    private let interviewQuestions: [InterviewQuestion]
    private var questionIndex = 0

    private init() {
        faqItems = [
            FAQItem(
                topic: "Agentic AI",
                question: "What is an AI agent?",
                answer: "An AI agent is software that can reason over a goal, choose actions, use tools or knowledge, and return useful results with less step-by-step human control. In this app, the agent combines an FAQ tutor with an interview coach.",
                tags: ["agent", "agentic", "ai", "assistant", "goal"]
            ),
            FAQItem(
                topic: "SwiftUI",
                question: "How does SwiftUI state management work?",
                answer: "SwiftUI redraws views from state. Use @State for local view values, @StateObject when the view owns an observable model, @ObservedObject when another owner provides it, and @EnvironmentObject for shared app-level models.",
                tags: ["swiftui", "state", "stateobject", "observedobject", "environmentobject"]
            ),
            FAQItem(
                topic: "iOS Architecture",
                question: "How should an iOS app integrate an AI assistant?",
                answer: "A clean design separates UI, agent orchestration, and knowledge. The UI captures user intent, the agent layer selects FAQ or interview behavior, and the data layer stores progress so the app can personalize future practice.",
                tags: ["ios", "architecture", "integration", "assistant", "personalization"]
            ),
            FAQItem(
                topic: "REST",
                question: "How do mobile apps call backend APIs?",
                answer: "A mobile app usually creates a URLRequest, sends it with URLSession, decodes JSON into Codable models, handles loading and error states, and updates the UI on the main actor.",
                tags: ["api", "rest", "urlsession", "json", "codable"]
            ),
            FAQItem(
                topic: "Interview",
                question: "How do I answer behavioral interview questions?",
                answer: "Use STAR: Situation, Task, Action, Result. Keep the context short, spend most time on your action, and include a measurable result or lesson learned.",
                tags: ["behavioral", "star", "interview", "result"]
            ),
            FAQItem(
                topic: "Databases",
                question: "When should I use local storage in an iOS app?",
                answer: "Use local storage for data that should survive app restarts: preferences, cached content, progress, and offline-first workflows. UserDefaults fits small settings; SwiftData or Core Data fits structured records.",
                tags: ["database", "storage", "swiftdata", "coredata", "userdefaults"]
            )
        ]

        interviewQuestions = [
            InterviewQuestion(
                category: "Behavioral",
                prompt: "Tell me about a time you learned a difficult technical concept quickly.",
                modelPoints: ["situation", "task", "action", "result", "learning", "deadline"]
            ),
            InterviewQuestion(
                category: "iOS",
                prompt: "Explain how you would design a SwiftUI app that integrates a personal assistant agent.",
                modelPoints: ["state", "viewmodel", "agent", "data", "error", "user experience"]
            ),
            InterviewQuestion(
                category: "Systems",
                prompt: "How would you design an interview preparation agent for students?",
                modelPoints: ["requirements", "questions", "feedback", "scoring", "personalization", "privacy"]
            ),
            InterviewQuestion(
                category: "Technical",
                prompt: "What is the difference between synchronous and asynchronous execution in mobile apps?",
                modelPoints: ["blocking", "main thread", "async", "await", "responsiveness", "network"]
            ),
            InterviewQuestion(
                category: "Project",
                prompt: "Walk me through a project you built and one engineering tradeoff you made.",
                modelPoints: ["problem", "architecture", "tradeoff", "implementation", "testing", "impact"]
            )
        ]
    }

    func firstQuestion() -> InterviewQuestion {
        interviewQuestions[0]
    }

    func nextQuestion(after current: InterviewQuestion) -> InterviewQuestion {
        if let index = interviewQuestions.firstIndex(where: { $0.prompt == current.prompt }) {
            return interviewQuestions[(index + 1) % interviewQuestions.count]
        }
        return interviewQuestions[0]
    }

    func answerFAQ(_ query: String) -> String {
        let normalized = tokens(from: query)
        let ranked: [(item: FAQItem, score: Int)] = faqItems
            .map { item -> (item: FAQItem, score: Int) in
                let score = item.tags.reduce(0) { partial, tag in
                    partial + (normalized.contains(tag.lowercased()) ? 2 : 0)
                } + tokens(from: item.question).intersection(normalized).count
                return (item, score)
            }
            .sorted { left, right in
                left.score > right.score
            }

        guard let match = ranked.first, match.score > 0 else {
            return "I do not have an exact FAQ for that yet. A strong next step is to add it to the knowledge base with: definition, why it matters for iOS, one example, and one interview-style question."
        }

        return "\(match.item.topic)\n\n\(match.item.answer)\n\nTry asking: \"\(relatedPrompt(for: match.item.topic))\""
    }

    func evaluateAnswer(_ answer: String, for question: InterviewQuestion) -> InterviewFeedback {
        let answerTokens = tokens(from: answer)
        let matchedPoints = question.modelPoints.filter { answerTokens.contains($0.lowercased()) }
        let lengthScore = min(answer.count / 6, 35)
        let coverageScore = matchedPoints.count * 10
        let structureScore = containsStructureMarkers(answer) ? 20 : 8
        let score = min(100, max(45, lengthScore + coverageScore + structureScore))

        let strengths = [
            matchedPoints.isEmpty ? "You gave a starting answer and stayed on the question." : "You covered \(matchedPoints.prefix(3).joined(separator: ", ")).",
            answer.count > 180 ? "Your response had enough detail for an interviewer to evaluate." : "Your answer was concise."
        ]

        var improvements: [String] = []
        if !containsStructureMarkers(answer) {
            improvements.append("Use STAR or a clear problem, action, result structure.")
        }
        if matchedPoints.count < 3 {
            improvements.append("Add more role-specific keywords: \(question.modelPoints.prefix(4).joined(separator: ", ")).")
        }
        if answer.count < 220 {
            improvements.append("Include one concrete example, metric, or result.")
        }
        if improvements.isEmpty {
            improvements.append("Make the ending sharper by connecting the example back to internship impact.")
        }

        return InterviewFeedback(
            score: score,
            strengths: strengths,
            improvements: improvements,
            nextQuestion: nextQuestion(after: question)
        )
    }

    private func tokens(from text: String) -> Set<String> {
        let words = text
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        return Set(words)
    }

    private func containsStructureMarkers(_ text: String) -> Bool {
        let lower = text.lowercased()
        return ["situation", "task", "action", "result", "first", "then", "finally", "because"].contains { lower.contains($0) }
    }

    private func relatedPrompt(for topic: String) -> String {
        switch topic {
        case "SwiftUI":
            return "How would you explain @StateObject in an interview?"
        case "Interview":
            return "Give me a STAR answer template."
        case "iOS Architecture":
            return "How should the agent layer connect to SwiftUI?"
        default:
            return "Create an interview question for this topic."
        }
    }
}
