import AVFoundation

/// Plays one version at a time, straight from its copy in the app.
@MainActor
final class NotesPlayer: ObservableObject {
    @Published private(set) var playing = false
    @Published private(set) var position: Double = 0
    @Published private(set) var loadedId: String?

    private var player: AVAudioPlayer?
    private var timer: Timer?

    func load(_ bounceId: String, url: URL?) {
        guard loadedId != bounceId || player?.url != url else { return }
        stop()
        loadedId = bounceId
        position = 0
        guard let url else { player = nil; return }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.prepareToPlay()
    }

    var canPlay: Bool { player != nil }

    func toggle() { playing ? pause() : play() }

    func play() {
        guard let p = player else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        if p.currentTime >= p.duration - 0.01 { p.currentTime = 0 }
        p.play()
        playing = true
        startTimer()
    }

    func pause() {
        player?.pause()
        playing = false
        if let p = player { position = p.currentTime }
        timer?.invalidate(); timer = nil
    }

    func stop() {
        pause()
        player = nil
        loadedId = nil
    }

    func seek(_ t: Double, play shouldPlay: Bool = false) {
        guard let p = player else { position = max(0, t); return }
        p.currentTime = max(0, min(t, p.duration))
        position = p.currentTime
        if shouldPlay && !playing { play() }
    }

    private func startTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        guard let p = player else { return }
        position = p.currentTime
        if !p.isPlaying {   // reached the end
            playing = false
            timer?.invalidate(); timer = nil
        }
    }
}
