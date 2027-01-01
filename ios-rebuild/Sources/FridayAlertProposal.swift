import Foundation

struct FridayAlertProposal {
    let command: FridayAlertCommand
    let expires = Date().addingTimeInterval(90)

    @MainActor func answer(_ response: String) async throws -> String {
        let word = SpokenAction.normalized(response).lowercased()
        guard word == "confirm" else { return "Cancelled. No timer or reminder was scheduled." }
        guard expires > Date() else { return "Confirmation expired. Ask again." }
        try Task.checkCancellation()
        switch command {
        case .timer(let minutes, let pomodoro):
            try await FocusClock.shared.start(minutes:minutes, pomodoro:pomodoro)
            return pomodoro ? "Started four \(minutes)-minute Pomodoro rounds with five-minute breaks." : "Started a \(minutes)-minute focus timer."
        case .reminder(let title, let date, let frequency):
            guard date > Date() else { return "That time passed. Please choose another time." }
            let rule: AlertRepeat
            switch frequency {
            case .once: rule = .once
            case .daily: rule = .daily
            case .weekly: rule = .weekly
            }
            try await AlertHub.shared.remind(title:title, date:date, repeatRule:rule)
            return "Compass reminder scheduled \(frequency.rawValue) from \(date.formatted())."
        case .clarify(let text): return text
        }
    }
}
