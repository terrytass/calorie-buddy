import AppIntents
import Foundation

// Siri phrases that work as soon as the app is installed, with no Shortcuts to build.
// Apple requires the app's name in each built-in phrase. The app also answers to the alternative
// name "Calories" (INAlternativeAppNames in project.yml), so "Log \(.applicationName)" lets
// people say just "Hey Siri, log calories".

// MARK: - "Hey Siri, Calorie Buddy" menu

enum BuddyAction: String, AppEnum {
    case food, weight, fix, photo, ask, summary

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Calorie Buddy action"
    static var caseDisplayRepresentations: [BuddyAction: DisplayRepresentation] = [
        .food: DisplayRepresentation(title: "Add food", synonyms: ["food", "add calories", "log food", "a meal", "calories"]),
        .weight: DisplayRepresentation(title: "Add weight", synonyms: ["weight", "my weight", "new weight", "weigh in"]),
        .fix: DisplayRepresentation(title: "Challenge a meal", synonyms: ["fix", "challenge", "correct", "fix a meal", "that's wrong"]),
        .photo: DisplayRepresentation(title: "Take a photo", synonyms: ["photo", "picture", "camera", "snap"]),
        .ask: DisplayRepresentation(title: "Ask about food", synonyms: ["ask", "a question", "ask a question", "food question", "how many calories"]),
        .summary: DisplayRepresentation(title: "How am I doing", synonyms: ["how am I doing", "calories left", "summary"]),
    ]
}

struct CalorieBuddyMenuIntent: AppIntent, ForegroundContinuableIntent {
    static var title: LocalizedStringResource = "Calorie Buddy"
    static var description = IntentDescription("Asks what you'd like to do: add food, add weight, challenge a meal, take a photo, ask about food, or hear how you're doing.")
    static var openAppWhenRun = false

    @Parameter(title: "What to do",
               requestValueDialog: IntentDialog("What would you like to do? Add food, add weight, challenge a meal, take a photo, ask about food, or hear how you're doing?"))
    var action: BuddyAction

    @Parameter(title: "Details") var details: String?
    @Parameter(title: "Weight") var weight: Double?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        switch action {
        case .food:
            let t = try await $details.requestValue("What did you have?")
            return await Reply.run { try await API.say(t) }
        case .weight:
            let w = try await $weight.requestValue("What's your weight today?")
            return await Reply.run { try await API.say("My weight today is \(w)") }
        case .fix:
            let t = try await $details.requestValue("Which meal is wrong, and what should it be?")
            return await Reply.run { try await API.say("Correction: \(t)") }
        case .ask:
            let t = try await $details.requestValue("What's your food question?")
            return await Reply.run { try await API.ask(t) }
        case .summary:
            return await Reply.run { try await API.say("") }
        case .photo:
            UserDefaults.standard.set(true, forKey: "cb_open_camera")
            try await requestToContinueInForeground("Opening the camera.")
            return await Reply.run(requireKey: false) { "Take a photo of your meal." }
        }
    }
}

// MARK: - Direct phrases

struct LogCaloriesIntent: AppIntent {
    static var title: LocalizedStringResource = "Log calories"
    static var description = IntentDescription("Tell Calorie Buddy what you ate or drank. You can also correct an entry, log your weight, or undo the last one.")
    static var openAppWhenRun = false

    @Parameter(title: "What you had", requestValueDialog: IntentDialog("What did you have?"))
    var text: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await Reply.run { try await API.say(text) }
    }
}

struct LogWeightIntent: AppIntent {
    static var title: LocalizedStringResource = "Log weight"
    static var description = IntentDescription("Tell Calorie Buddy your weight today.")
    static var openAppWhenRun = false

    @Parameter(title: "Weight", requestValueDialog: IntentDialog("What's your weight today?"))
    var weight: Double

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await Reply.run { try await API.say("My weight today is \(weight)") }
    }
}

struct FixMealIntent: AppIntent {
    static var title: LocalizedStringResource = "Challenge a meal"
    static var description = IntentDescription("Tell Calorie Buddy a meal's calories are wrong and why.")
    static var openAppWhenRun = false

    @Parameter(title: "What's wrong", requestValueDialog: IntentDialog("Which meal is wrong, and what should it be?"))
    var text: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await Reply.run { try await API.say("Correction: \(text)") }
    }
}

struct TakeMealPhotoIntent: AppIntent {
    static var title: LocalizedStringResource = "Take a meal photo"
    static var description = IntentDescription("Opens Calorie Buddy's camera so you can photograph your meal.")
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(true, forKey: "cb_open_camera")
        return .result()
    }
}

struct AskAboutFoodIntent: AppIntent {
    static var title: LocalizedStringResource = "Ask about food"
    static var description = IntentDescription("Ask a question about a food's calories or nutrition. Nothing is logged.")
    static var openAppWhenRun = false

    @Parameter(title: "Question", requestValueDialog: IntentDialog("What's your food question?"))
    var text: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await Reply.run { try await API.ask(text) }
    }
}

struct HowAmIDoingIntent: AppIntent {
    static var title: LocalizedStringResource = "How am I doing"
    static var description = IntentDescription("Hear how many calories you have left today.")
    static var openAppWhenRun = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await Reply.run { try await API.say("") }
    }
}

enum Reply {
    static func run(requireKey: Bool = true, _ work: () async throws -> String) async -> some IntentResult & ProvidesDialog {
        guard !requireKey || API.key != nil else {
            return .result(dialog: "Open Calorie Buddy once first to set up your log.")
        }
        do {
            let said = try await work()
            return .result(dialog: "\(said)")
        } catch {
            return .result(dialog: "\(error.localizedDescription)")
        }
    }
}

struct CalorieBuddyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CalorieBuddyMenuIntent(),
            phrases: [
                "\(.applicationName)",
                "Use \(.applicationName)",
                "I want to use \(.applicationName)",
                "Open \(.applicationName) menu",
            ],
            shortTitle: "Calorie Buddy menu",
            systemImageName: "list.bullet"
        )
        AppShortcut(
            intent: LogCaloriesIntent(),
            phrases: [
                "Log \(.applicationName)",
                "Log my \(.applicationName)",
                "Log calories in \(.applicationName)",
                "Log food in \(.applicationName)",
                "Tell \(.applicationName) what I ate",
            ],
            shortTitle: "Log calories",
            systemImageName: "fork.knife"
        )
        AppShortcut(
            intent: LogWeightIntent(),
            phrases: [
                "Log my weight in \(.applicationName)",
                "I have a new weight in \(.applicationName)",
                "New weight in \(.applicationName)",
                "\(.applicationName) weight",
            ],
            shortTitle: "Log weight",
            systemImageName: "scalemass"
        )
        AppShortcut(
            intent: TakeMealPhotoIntent(),
            phrases: [
                "Take a photo in \(.applicationName)",
                "I want to take a photo in \(.applicationName)",
                "\(.applicationName) photo",
                "Snap a meal in \(.applicationName)",
            ],
            shortTitle: "Meal photo",
            systemImageName: "camera"
        )
        AppShortcut(
            intent: FixMealIntent(),
            phrases: [
                "Challenge a meal in \(.applicationName)",
                "Fix a meal in \(.applicationName)",
            ],
            shortTitle: "Challenge a meal",
            systemImageName: "exclamationmark.bubble"
        )
        AppShortcut(
            intent: AskAboutFoodIntent(),
            phrases: [
                "Ask \(.applicationName)",
                "Ask \(.applicationName) about food",
                "Ask \(.applicationName) a question",
            ],
            shortTitle: "Ask about food",
            systemImageName: "questionmark.bubble"
        )
        AppShortcut(
            intent: HowAmIDoingIntent(),
            phrases: [
                "How am I doing in \(.applicationName)",
                "How many \(.applicationName) do I have left",
            ],
            shortTitle: "Calories left",
            systemImageName: "chart.bar"
        )
    }
}
