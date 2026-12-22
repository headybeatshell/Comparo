import AVFoundation
import SwiftUI

@main
struct AudioCompanionApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var app = AppState.shared
    @StateObject private var comparo = ComparoModel()
    @StateObject private var notes = NotesStore()
    @StateObject private var notesPlayer = NotesPlayer()
    @StateObject private var chop = ChopModel()
    @StateObject private var ideas = IdeasStore()
    @StateObject private var recorder = IdeaRecorder()
    @StateObject private var pro = ProStore()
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
                .environmentObject(chop)
                .environmentObject(ideas)
                .environmentObject(recorder)
                .environmentObject(pro)
                .preferredColorScheme(.dark)
                // "Ouvrir dans Studio Buddy" from Files, AirDrop, Mail…:
                // a new version of the open Notes project, an idea in the notebook, a jam in Chop,
                // otherwise a track in Comparo
                .onOpenURL { url in
                    // studiobuddy://rec: the Rec widget, straight to recording
                    if url.scheme == "studiobuddy" {
                        if url.host == "rec" { app.requestQuickRecord() }
                        return
                    }
                    guard url.isFileURL else { return }
                    if app.tool == .notes, let pid = notes.openId {
                        Task { await notes.addBounce(to: pid, from: url) }
                    } else if app.tool == .notes, app.notesSection == .ideas {
                        Task { await ideas.importFile(url) }
                    } else if app.tool == .chop {
                        Task { await chop.importFile(url) }
                    } else {
                        app.tool = .comparo
                        comparo.loadNext(url)
                    }
                }
        }
        .onChange(of: phase) { _, p in
            if p != .active { notes.flush(); ideas.flush(); chop.flush() }
        }
    }
}
