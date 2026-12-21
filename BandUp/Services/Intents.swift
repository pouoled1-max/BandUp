import AppIntents

/// Siri and the Shortcuts app can start audio practice without touching the phone.
struct StartListeningIntent: AppIntent {
    static var title: LocalizedStringResource = "Start a listening round"
    static var description = IntentDescription("Opens BandUp and starts about five minutes of audio.")
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppState.shared.open(.listen)
        return .result()
    }
}

struct StartSpeakingIntent: AppIntent {
    static var title: LocalizedStringResource = "Start a speaking round"
    static var description = IntentDescription("Opens BandUp and asks you questions out loud.")
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppState.shared.open(.speak)
        return .result()
    }
}

struct BandUpShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartListeningIntent(), phrases: ["Start listening in \(.applicationName)", "Start a listening round in \(.applicationName)"],
                    shortTitle: "Listening round", systemImageName: "headphones")
        AppShortcut(intent: StartSpeakingIntent(), phrases: ["Start speaking in \(.applicationName)", "Start a speaking round in \(.applicationName)"],
                    shortTitle: "Speaking round", systemImageName: "mic")
    }
}
