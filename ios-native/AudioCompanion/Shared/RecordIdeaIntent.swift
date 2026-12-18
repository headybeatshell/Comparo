import AppIntents

/// "Enregistrer une idée": opens Rec in Notes and starts recording right away.
/// Shows up by itself in the Raccourcis app, in Spotlight and for Siri; it can also be
/// put on the Action button (Réglages › Bouton Action › Raccourci).
struct RecordIdeaIntent: AppIntent {
    static var title: LocalizedStringResource = "Enregistrer une idée"
    static var description = IntentDescription("Ouvre Rec dans Studio Buddy et lance l’enregistrement.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppState.shared.requestQuickRecord()
        return .result()
    }
}

struct StudioBuddyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RecordIdeaIntent(),
            phrases: [
                "Enregistrer une idée dans \(.applicationName)",
                "Nouvelle idée dans \(.applicationName)",
            ],
            shortTitle: "Enregistrer une idée",
            systemImageName: "mic.fill"
        )
    }
}
