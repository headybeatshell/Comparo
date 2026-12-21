import Accelerate
import AVFoundation

/// Brings a finished take up to a −1 dBFS peak with a plain gain: no compression, no limiting,
/// so the dynamics and the tone stay as played. The gain is capped (+24 dB) so a near-silent
/// take does not turn into loud noise. The file is rewritten in place, in the same format.
enum TakeNormalizer {
    static let target: Float = 0.891          // −1 dBFS
    static let maxGain: Float = 15.85         // +24 dB
    private static let chunk: AVAudioFrameCount = 32_768

    static func run(_ url: URL) {
        guard let peak = peak(url), peak > 0 else { return }
        let gain = min(target / peak, maxGain)
        guard gain > 1.05 else { return }      // already loud enough (less than 0.4 dB to gain)
        let tmp = url.deletingLastPathComponent()
            .appendingPathComponent(".\(url.deletingPathExtension().lastPathComponent)-norm.wav")
        do {
            try apply(gain, from: url, to: tmp)
            _ = try FileManager.default.replaceItemAt(url, withItemAt: tmp)
        } catch {
            try? FileManager.default.removeItem(at: tmp)
        }
    }

    private static func peak(_ url: URL) -> Float? {
        guard let file = try? AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false),
              let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: chunk) else { return nil }
        var peak: Float = 0
        while file.framePosition < file.length {
            guard (try? file.read(into: buf, frameCount: chunk)) != nil, buf.frameLength > 0,
                  let data = buf.floatChannelData else { break }
            for c in 0..<Int(buf.format.channelCount) {
                var m: Float = 0
                vDSP_maxmgv(data[c], 1, &m, vDSP_Length(buf.frameLength))
                peak = max(peak, m)
            }
        }
        return peak
    }

    private static func apply(_ gain: Float, from src: URL, to dst: URL) throws {
        let input = try AVAudioFile(forReading: src, commonFormat: .pcmFormatFloat32, interleaved: false)
        let output = try AVAudioFile(forWriting: dst, settings: input.fileFormat.settings,
                                     commonFormat: .pcmFormatFloat32, interleaved: false)
        guard let buf = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: chunk) else {
            throw AudioLoadError.unreadable
        }
        var g = gain
        while input.framePosition < input.length {
            try input.read(into: buf, frameCount: chunk)
            guard buf.frameLength > 0, let data = buf.floatChannelData else { break }
            for c in 0..<Int(buf.format.channelCount) {
                vDSP_vsmul(data[c], 1, &g, data[c], 1, vDSP_Length(buf.frameLength))
            }
            try output.write(from: buf)
        }
    }
}
