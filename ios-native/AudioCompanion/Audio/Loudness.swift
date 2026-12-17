import Foundation

/// Integrated loudness (ITU-R BS.1770-4, K-weighting + gating) and true peak (4x oversampling).
/// Pure Swift so it can be checked outside iOS. Same algorithm as the web version.
struct LoudnessResult: Equatable {
    var lufs: Double   // -inf when silent
    var truePeak: Double // dBTP, -inf when silent
}

enum Loudness {
    private struct Biquad { var b0, b1, b2, a1, a2: Double }

    private static func kWeighting(_ fs: Double) -> (Biquad, Biquad) {
        var f0 = 1681.974450955533, q = 0.7071752369554196
        let g = 3.999843853973347
        var k = tan(Double.pi * f0 / fs)
        let vh = pow(10, g / 20), vb = pow(vh, 0.4996667741545416)
        var a0 = 1 + k / q + k * k
        let s1 = Biquad(b0: (vh + vb * k / q + k * k) / a0, b1: 2 * (k * k - vh) / a0,
                        b2: (vh - vb * k / q + k * k) / a0, a1: 2 * (k * k - 1) / a0, a2: (1 - k / q + k * k) / a0)
        f0 = 38.13547087602444; q = 0.5003270373238773; k = tan(Double.pi * f0 / fs)
        a0 = 1 + k / q + k * k
        let s2 = Biquad(b0: 1, b1: -2, b2: 1, a1: 2 * (k * k - 1) / a0, a2: (1 - k / q + k * k) / a0)
        return (s1, s2)
    }

    // 4x oversampling: windowed-sinc interpolation of the 3 in-between points
    private static let P = 4, H = 8, taps = 16
    private static let phases: [[Double]] = (1..<P).map { p in
        (0..<taps).map { j in
            let k = Double(j - H + 1), d = Double(p) / Double(P) - k
            let sinc = sin(Double.pi * d) / (Double.pi * d)
            let w = 0.5 * (1 + cos(Double.pi * d / (Double(H) + 0.5)))
            return sinc * w
        }
    }

    /// - Parameters:
    ///   - channels: one pointer per channel, all `frames` long
    static func measure(channels: [UnsafePointer<Float>], frames n: Int, sampleRate sr: Double) -> LoudnessResult {
        let (s1, s2) = kWeighting(sr)
        let seg = Int((sr * 0.1).rounded())
        let nseg = seg > 0 ? n / seg : 0
        var segE = [Double](repeating: 0, count: max(nseg, 1))
        var peak: Double = 0
        let count = channels.count
        for (c, x) in channels.enumerated() {
            let wgt: Double = count >= 5 && (c == 4 || c == 5) ? 1.41 : (count >= 6 && c == 3 ? 0 : 1)
            var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0, z1 = 0.0, z2 = 0.0
            for i in 0..<n {
                let v = Double(x[i])
                let a = abs(v); if a > peak { peak = a }
                let y = s1.b0 * v + s1.b1 * x1 + s1.b2 * x2 - s1.a1 * y1 - s1.a2 * y2
                x2 = x1; x1 = v
                let z = y - 2 * y1 + y2 - s2.a1 * z1 - s2.a2 * z2
                y2 = y1; y1 = y
                z2 = z1; z1 = z
                let si = i / seg
                if si < nseg { segE[si] += wgt * z * z }
            }
            if n > 2 * H {
                for p in 0..<(P - 1) {
                    let cf = phases[p]
                    for i in (H - 1)..<(n - H) {
                        let base = i - H + 1
                        var s = 0.0
                        for j in 0..<taps { s += Double(x[base + j]) * cf[j] }
                        let a = abs(s)
                        if a > peak { peak = a }
                    }
                }
            }
        }
        var blocks: [Double] = []
        if nseg >= 4 {
            for j in 0..<(nseg - 3) {
                blocks.append((segE[j] + segE[j + 1] + segE[j + 2] + segE[j + 3]) / Double(4 * seg))
            }
        }
        func L(_ z: Double) -> Double { -0.691 + 10 * log10(z) }
        func mean(_ a: [Double]) -> Double { a.reduce(0, +) / Double(a.count) }
        var lufs = -Double.infinity
        let absGated = blocks.filter { L($0) > -70 }
        if !absGated.isEmpty {
            let rel = L(mean(absGated)) - 10
            let g = absGated.filter { L($0) > rel }
            if !g.isEmpty { lufs = L(mean(g)) }
        }
        return LoudnessResult(lufs: lufs, truePeak: peak > 0 ? 20 * log10(peak) : -.infinity)
    }
}
