import Foundation

/// Adds named markers to a WAV file, in place: a "cue " chunk and a LIST/adtl chunk of labels,
/// the standard way WAV files carry markers (read by Reaper, Logic Pro's "Import Marker from
/// Audio File", and others). The audio data is not touched. Markers already in the file are
/// blanked out (their chunks become JUNK), so the file holds only the new ones.
/// Works on the file without loading it: only chunk headers are read and patched.
enum WavMarkers {
    struct Marker {
        let seconds: Double
        let label: String
    }

    enum Failure: Error { case notWav, tooLarge }

    static func write(_ markers: [Marker], to url: URL) throws {
        let h = try FileHandle(forUpdating: url)
        defer { try? h.close() }

        let fileSize = try h.seekToEnd()
        try h.seek(toOffset: 0)
        guard let head = try h.read(upToCount: 12), head.count == 12,
              head.ascii(0, 4) == "RIFF", head.ascii(8, 4) == "WAVE" else { throw Failure.notWav }

        // Walk the chunks: sample rate from "fmt ", blank out old markers
        var rate: UInt32 = 0
        var offset: UInt64 = 12
        while offset + 8 <= fileSize {
            try h.seek(toOffset: offset)
            guard let ch = try h.read(upToCount: 12), ch.count >= 8 else { break }
            let id = ch.ascii(0, 4)
            let size = UInt64(ch.u32(4))
            if id == "fmt " {
                try h.seek(toOffset: offset + 12)
                if let f = try h.read(upToCount: 4), f.count == 4 { rate = f.u32(0) }
            } else if id == "cue " || (id == "LIST" && ch.count == 12 && ch.ascii(8, 4) == "adtl") {
                try h.seek(toOffset: offset)
                h.write(Data("JUNK".utf8))
            }
            offset += 8 + size + (size & 1)
        }
        guard rate > 0 else { throw Failure.notWav }
        guard !markers.isEmpty else { return }

        // New chunks
        let sorted = markers.sorted { $0.seconds < $1.seconds }
        var cue = Data("cue ".utf8)
        cue.appendU32(UInt32(4 + 24 * sorted.count))
        cue.appendU32(UInt32(sorted.count))
        var labels = Data("adtl".utf8)
        for (i, m) in sorted.enumerated() {
            let id = UInt32(i + 1)
            let frame = UInt32(clamping: Int64((max(0, m.seconds) * Double(rate)).rounded()))
            cue.appendU32(id)            // dwName
            cue.appendU32(frame)         // dwPosition
            cue.append(Data("data".utf8))
            cue.appendU32(0)             // dwChunkStart
            cue.appendU32(0)             // dwBlockStart
            cue.appendU32(frame)         // dwSampleOffset

            var text = Data(m.label.utf8.prefix(240))
            text.append(0)
            labels.append(Data("labl".utf8))
            labels.appendU32(UInt32(4 + text.count))
            labels.appendU32(id)
            labels.append(text)
            if text.count & 1 == 1 { labels.append(0) }
        }
        var list = Data("LIST".utf8)
        list.appendU32(UInt32(labels.count))
        list.append(labels)

        // Append at the end (after a pad byte if the last chunk was left odd), then fix the RIFF size
        var tail = Data()
        if fileSize & 1 == 1 { tail.append(0) }
        tail.append(cue)
        tail.append(list)
        let newSize = fileSize + UInt64(tail.count)
        guard newSize - 8 <= UInt64(UInt32.max) else { throw Failure.tooLarge }
        try h.seekToEnd()
        h.write(tail)
        try h.seek(toOffset: 4)
        var riff = Data(); riff.appendU32(UInt32(newSize - 8))
        h.write(riff)
    }
}

private extension Data {
    func ascii(_ at: Int, _ n: Int) -> String {
        guard at + n <= count else { return "" }
        return String(decoding: self[(startIndex + at)..<(startIndex + at + n)], as: UTF8.self)
    }
    func u32(_ at: Int) -> UInt32 {
        let b = [UInt8](self[(startIndex + at)..<(startIndex + at + 4)])
        return UInt32(b[0]) | UInt32(b[1]) << 8 | UInt32(b[2]) << 16 | UInt32(b[3]) << 24
    }
    mutating func appendU32(_ v: UInt32) {
        append(contentsOf: [UInt8(v & 0xff), UInt8(v >> 8 & 0xff), UInt8(v >> 16 & 0xff), UInt8(v >> 24 & 0xff)])
    }
}
