import UIKit
import AVFoundation
import Capacitor

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        configureAudioSession()
        return true
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        // Une autre app (appel, Musique…) a pu reprendre la main sur l'audio.
        configureAudioSession()
    }

    /// Lecture « média » : le son passe même quand l'interrupteur silencieux est activé,
    /// et l'app ne se mélange pas avec la musique d'une autre app pendant une écoute.
    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            print("Audio Companion : session audio non configurée (\(error))")
        }
    }

    /// Fichier reçu via « Ouvrir dans Audio Companion » (app Fichiers, AirDrop, Mail…).
    /// Le fichier est copié dans le dossier temporaire de l'app, puis l'URL de la copie
    /// est transmise à la page web (événement appUrlOpen du plugin App).
    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        if url.isFileURL, let local = copyIncomingFile(url) {
            return ApplicationDelegateProxy.shared.application(app, open: local, options: options)
        }
        return ApplicationDelegateProxy.shared.application(app, open: url, options: options)
    }

    private func copyIncomingFile(_ url: URL) -> URL? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("Incoming", isDirectory: true)
        let dest = dir.appendingPathComponent(url.lastPathComponent)
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            var coordError: NSError?
            var copyError: Error?
            NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordError) { readURL in
                do { try fm.copyItem(at: readURL, to: dest) } catch { copyError = error }
            }
            if let e = coordError ?? copyError as NSError? { throw e }
            return dest
        } catch {
            print("Audio Companion : copie du fichier impossible (\(error))")
            return nil
        }
    }

    func application(_ application: UIApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        return ApplicationDelegateProxy.shared.application(application, continue: userActivity, restorationHandler: restorationHandler)
    }

}
