import SwiftUI
import SwiftData

struct ProfileInterview: View {
    static let name = "What should I call you?"
    private let questions = [
        name, "What does your usual workweek look like?", "How do you prefer to communicate?",
        "Which reminders help you?", "What income and expenses are you tracking?",
        "What financial goal matters most?", "What health and fitness goals do you have?",
        "Which daily habits are you building?", "What are your long-term goals?",
        "Which projects are active?", "Who is important to you?", "What would you like to automate?",
        "How should Compass sound?", "What should stay private?"
    ]
    @Query(sort: \CompassMemory.updatedAt, order: .reverse) private var memories: [CompassMemory]
    @State private var selection: Question?
    private struct Question: Identifiable { let id: String }

    var body: some View {
        List {
            Text("Skip any question. Answers are saved as memories and can be shared through encrypted sync or chat when you opt in. Delete them in Memory. Answers do not grant permissions or change settings.")
            ForEach(questions, id: \.self) { prompt in
                Button { selection = Question(id: prompt) } label: {
                    VStack(alignment: .leading) {
                        Text(prompt)
                        if let item = memories.first(where: { $0.title == prompt }) {
                            Text(item.content).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                }
            }
            NavigationLink("Manage memories") { NativeMemoryScreen() }
        }
        .navigationTitle("Your profile")
        .sheet(item: $selection) { question in
            AddNativeMemorySheet(original: memories.first { $0.title == question.id }, prompt: question.id)
        }
    }
}
