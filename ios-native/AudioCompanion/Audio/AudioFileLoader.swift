import AVFoundation

/// What the file itself says, before any conversion.
struct AudioInfo {
    var sampleRate: Double
    var channels: Int
    var bitDepth: Int?      // linear PCM only
    var isFloat: Bool
    var duration: Double

    /// "48 kHz · 24 bit · stéréo · 3:21"
    var summary: String {
        var parts = [Format.khz(sampleRate)]
        if let bitDepth { parts.append(isFloat ? "\(bitDepth) bit float" : "\(bitDepth) bit") }
        parts.append(channels == 1 ? "mono" : channels == 2 ? L("stéréo") : L("\(channels) canaux"))
        parts.append(Format.time(duration))
        return parts.joined(separator: " · ")
    }
}

/// A decoded file held in memory as 32-bit float, at its own sample rate.
final class LoadedAudio {
    let name: String
    let info: AudioInfo
    let buffer: AVAudioPCMBuffer

    init(name: String, info: AudioInfo, buffer: AVAudioPCMBuffer) {
        self.name = name; self.info = info; self.buffer = buffer
    }

    var frames: Int { Int(buffer.frameLength) }
    var sampleRate: Double { buffer.format.sampleRate }

    /// Channel pointers (at least one).
    var channelPointers: [UnsafePointer<Float>] {
        guard let data = buffer.floatChannelData else { return [] }
        return (0..<Int(buffer.format.channelCount)).map { UnsafePointer(data[$0]) }
    }
}

enum AudioLoadError: LocalizedError {
    case unreadable, empty
    var errorDescription: String? {
        switch self {
        case .unreadable: return L("Fichier illisible")
        case .empty: return L("Fichier vide")
        }
    }
}

enum AudioFileLoader {
    /// Reads the whole file (WAV, AIFF, CAF, FLAC, MP3, AAC…) without resampling.
    static func load(_ url: URL) throws -> LoadedAudio {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let file: AVAudioFile
        do { file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false) }
        catch { throw AudioLoadError.unreadable }

        let frames = AVAudioFrameCount(file.length)
        guard frames > 0 else { throw AudioLoadError.empty }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames) else {
            throw AudioLoadError.unreadable
        }
        do { try file.read(into: buffer) } catch { throw AudioLoadError.unreadable }

        let ff = file.fileFormat
        let settings = ff.settings
        let isPCM = ff.streamDescription.pointee.mFormatID == kAudioFormatLinearPCM
        let info = AudioInfo(
            sampleRate: ff.sampleRate,
            channels: Int(ff.channelCount),
            bitDepth: isPCM ? (settings[AVLinearPCMBitDepthKey] as? Int) : nil,
            isFloat: isPCM && ((settings[AVLinearPCMIsFloatKey] as? Bool) ?? false),
            duration: Double(buffer.frameLength) / file.processingFormat.sampleRate)
        return LoadedAudio(name: url.lastPathComponent, info: info, buffer: buffer)
    }

    /// Sample-rate conversion, only used when A and B differ (B follows A).
    static func resample(_ src: AVAudioPCMBuffer, to rate: Double) -> AVAudioPCMBuffer? {
        guard let outFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate,
                                            channels: src.format.channelCount, interleaved: false),
              let converter = AVAudioConverter(from: src.format, to: outFormat) else { return nil }
        converter.sampleRateConverterQuality = AVAudioQuality.max.rawValue
        converter.sampleRateConverterAlgorithm = AVSampleRateConverterAlgorithm_Mastering
        let capacity = AVAudioFrameCount(Double(src.frameLength) * rate / src.format.sampleRate) + 1024
        guard let out = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: capacity) else { return nil }
        var fed = false
        var error: NSError?
        let status = converter.convert(to: out, error: &error) { _, inputStatus in
            if fed { inputStatus.pointee = .endOfStream; return nil }
            fed = true
            inputStatus.pointee = .haveData
            return src
        }
        return status == .error ? nil : out
    }
}
