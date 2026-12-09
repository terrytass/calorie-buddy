import AppIntents

// Siri phrases that work as soon as the app is installed, with no Shortcuts to build.
// Apple requires the app's name in each built-in phrase. The app also answers to the alternative
// name "Calories" (INAlternativeAppNames in project.yml), so "Log \(.applicationName)" lets
// people say just "Hey Siri, log calories".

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

struct HowAmIDoingIntent: AppIntent {
    static var title: LocalizedStringResource = "How am I doing"
    static var description = IntentDescription("Hear how many calories you have left today.")
    static var openAppWhenRun = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await Reply.run { try await API.say("") }
    }
}

enum Reply {
    static func run(_ work: () async throws -> String) async -> some IntentResult & ProvidesDialog {
        guard API.key != nil else {
            return .result(dialog: "Open Calorie Buddy first and paste your invite link.")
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
            intent: LogCaloriesIntent(),
            phrases: [
                "Log \(.applicationName)",
                "Log my \(.applicationName)",
                "Log calories in \(.applicationName)",
                "Log my calories in \(.applicationName)",
                "Log food in \(.applicationName)",
                "Log a meal in \(.applicationName)",
                "\(.applicationName) log calories",
                "Tell \(.applicationName) what I ate",
            ],
            shortTitle: "Log calories",
            systemImageName: "fork.knife"
        )
        AppShortcut(
            intent: LogWeightIntent(),
            phrases: [
                "Log my weight in \(.applicationName)",
                "Log weight in \(.applicationName)",
            ],
            shortTitle: "Log weight",
            systemImageName: "scalemass"
        )
        AppShortcut(
            intent: HowAmIDoingIntent(),
            phrases: [
                "How am I doing in \(.applicationName)",
                "How many calories do I have left in \(.applicationName)",
            ],
            shortTitle: "Calories left",
            systemImageName: "chart.bar"
        )
    }
}
