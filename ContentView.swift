import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: PrepStore

    var body: some View {
        TabView {
            AssistantView()
                .tabItem {
                    Label("Agent", systemImage: "sparkles")
                }

            InterviewDashboardView()
                .tabItem {
                    Label("Interview", systemImage: "person.badge.clock")
                }

            LearningProgressView()
                .tabItem {
                    Label("Progress", systemImage: "chart.line.uptrend.xyaxis")
                }
        }
        .tint(.indigo)
    }
}

private struct AssistantView: View {
    @EnvironmentObject private var store: PrepStore
    @State private var draft = ""

    private let suggestions = [
        "What is an AI agent?",
        "How does SwiftUI state work?",
        "How do mobile apps call backend APIs?"
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Mode", selection: $store.mode) {
                    ForEach(AgentMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .padding([.horizontal, .top])

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            ForEach(store.messages) { message in
                                MessageBubble(message: message)
                                    .id(message.id)
                            }
                        }
                        .padding()
                    }
                    .onChange(of: store.messages) { _, messages in
                        withAnimation {
                            proxy.scrollTo(messages.last?.id, anchor: .bottom)
                        }
                    }
                }

                if store.mode == .faq {
                    SuggestionRow(suggestions: suggestions) { store.askSuggestedFAQ($0) }
                }

                HStack(spacing: 10) {
                    TextField(store.mode == .faq ? "Ask a technical FAQ..." : "Type your interview answer...", text: $draft, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(1...4)

                    Button {
                        store.send(draft)
                        draft = ""
                    } label: {
                        Image(systemName: "paperplane.fill")
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding()
                .background(.thinMaterial)
            }
            .navigationTitle("Prep Assistant")
        }
    }
}

private struct InterviewDashboardView: View {
    @EnvironmentObject private var store: PrepStore
    @State private var answer = ""
    @FocusState private var isAnswerFocused: Bool

    private var canSubmit: Bool {
        !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Current Question") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(store.currentQuestion.category.uppercased())
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.indigo)
                        Text(store.currentQuestion.prompt)
                            .font(.headline)
                        Button {
                            store.startInterview()
                        } label: {
                            Label(store.records.isEmpty ? "Start Simulated Interview" : "Next Practice Question", systemImage: "mic.badge.plus")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.vertical, 4)
                }

                Section("Your Answer") {
                    TextField("Answer using STAR or a clear problem-action-result structure...", text: $answer, axis: .vertical)
                        .lineLimit(4...8)
                        .focused($isAnswerFocused)

                    Button {
                        submitAnswer()
                    } label: {
                        Label("Submit for Feedback", systemImage: "paperplane.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSubmit)
                }

                if let latestRecord = store.records.first {
                    Section("Latest Feedback") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("\(latestRecord.score)/100")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(scoreColor(latestRecord.score))
                            Text(latestRecord.question)
                                .font(.subheadline.weight(.semibold))
                            Text(latestRecord.feedback)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Agent Evaluation") {
                    MetricRow(title: "Practice Attempts", value: "\(store.records.count)", icon: "checklist.checked")
                    MetricRow(title: "Average Score", value: store.records.isEmpty ? "--" : "\(store.averageScore)", icon: "speedometer")
                    MetricRow(title: "Learning Loop", value: store.records.isEmpty ? "Ready" : "Active", icon: "arrow.triangle.2.circlepath")
                }
            }
            .navigationTitle("Interview Prep")
        }
    }

    private func submitAnswer() {
        guard canSubmit else { return }
        store.mode = .interview
        store.send(answer)
        answer = ""
        isAnswerFocused = false
    }

    private func scoreColor(_ score: Int) -> Color {
        score >= 80 ? .green : score >= 65 ? .orange : .red
    }
}

private struct LearningProgressView: View {
    @EnvironmentObject private var store: PrepStore

    var body: some View {
        NavigationStack {
            List {
                if store.records.isEmpty {
                    ContentUnavailableView(
                        "No Practice Yet",
                        systemImage: "chart.bar.doc.horizontal",
                        description: Text("Start an interview session and the agent will track your scores and improvement themes.")
                    )
                } else {
                    Section("Recent Feedback") {
                        ForEach(store.records) { record in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("\(record.score)/100")
                                        .font(.headline)
                                        .foregroundStyle(scoreColor(record.score))
                                    Spacer()
                                    Text(record.date, style: .time)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Text(record.question)
                                    .font(.subheadline.weight(.semibold))
                                Text(record.feedback)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .navigationTitle("Progress")
        }
    }

    private func scoreColor(_ score: Int) -> Color {
        score >= 80 ? .green : score >= 65 ? .orange : .red
    }
}

private struct MessageBubble: View {
    let message: ChatMessage

    var body: some View {
        HStack {
            if message.role == .user {
                Spacer(minLength: 36)
            }

            Text(message.text)
                .font(.body)
                .foregroundStyle(message.role == .user ? .white : .primary)
                .padding(12)
                .background(message.role == .user ? Color.indigo : Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            if message.role == .agent {
                Spacer(minLength: 36)
            }
        }
    }
}

private struct SuggestionRow: View {
    let suggestions: [String]
    let action: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(suggestions, id: \.self) { suggestion in
                    Button(suggestion) {
                        action(suggestion)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .background(Color(.systemBackground))
    }
}

private struct MetricRow: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        HStack {
            Image(systemName: icon)
                .foregroundStyle(.indigo)
                .frame(width: 28)
            Text(title)
            Spacer()
            Text(value)
                .font(.headline)
                .foregroundStyle(.secondary)
        }
    }
}
