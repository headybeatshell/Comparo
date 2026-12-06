import AppIntents

/// Rend « Nouveau pin » et « Pin express » disponibles dans Siri, Raccourcis et le bouton Action.
struct PinpinpinShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NewPinIntent(),
            phrases: [
                "Épingler avec \(.applicationName)",
                "Nouveau pin dans \(.applicationName)",
                "Pin avec \(.applicationName)",
            ],
            shortTitle: "Nouveau pin",
            systemImageName: "mappin.and.ellipse"
        )
        AppShortcut(
            intent: QuickSaveIntent(),
            phrases: [
                "Pin express avec \(.applicationName)",
                "Épingle ici avec \(.applicationName)",
            ],
            shortTitle: "Pin express",
            systemImageName: "mappin"
        )
    }
}
