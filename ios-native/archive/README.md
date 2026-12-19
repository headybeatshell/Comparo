# Code mis de côté

- `Ghost/` : le détecteur de masquage (présent dans la 1.0), retiré de la version 2.0 le 19 décembre 2026.
  Pour le remettre : redéplacer le dossier dans `AudioCompanion/`, puis rétablir le cas `.ghost` de `Tool`,
  le logo (`GhostLogo.swift`, à recoller dans `Shared/AppShell.swift`), `GhostModel` dans `AudioCompanionApp.swift`
  (objet d'environnement et « Ouvrir dans »), `GhostView` dans `RootView`, et la section Ghost de `HelpView`.
  Voir le commit « Remove Ghost from 2.0 » pour le détail. Les fonctions Ghost de `Audio/PlaybackEngine.swift` sont restées en place.

Ce dossier est hors de `AudioCompanion/` : Xcode ne le compile pas.
