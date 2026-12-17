import AVFoundation
import SwiftUI

@main
struct AudioCompanionApp: App {
    @StateObject private var app = AppState()
    @StateObject private var comparo = ComparoModel()
    @StateObject private var notes = NotesStore()
    @StateObject private var notesPlayer = NotesPlayer()
    @StateObject private var ghost = GhostModel()
    @Environment(\.scenePhase) private var phase

    init() {
        // Media playback: sound even with the silent switch on
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environmentObject(comparo)
                .environmentObject(notes)
                .environmentObject(notesPlayer)
                .environmentObject(ghost)
                .preferredColorScheme(.dark)
                // "Ouvrir dans Audio Companion" from Files, AirDrop, Mail…:
                // a new version of the open Notes project, a stem in Ghost, otherwise a track in Comparo
                .onOpenURL { url in
                    guard url.isFileURL else { return }
                    if app.tool == .notes, let pid = notes.openId {
                        Task { await notes.addBounce(to: pid, from: url) }
                    } else if app.tool == .ghost {
                        ghost.loadNext(url)
                    } else {
                        app.tool = .comparo
                        comparo.loadNext(url)
                    }
                }
        }
        .onChange(of: phase) { _, p in
            if p != .active { notes.flush() }
        }
    }
}
