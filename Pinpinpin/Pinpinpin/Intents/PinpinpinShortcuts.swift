import AppIntents

/// Rend « Nouveau pin » disponible dans Siri, Raccourcis et le bouton Action.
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
    }
}
