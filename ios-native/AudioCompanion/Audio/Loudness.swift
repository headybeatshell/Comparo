import Foundation
#if canImport(Accelerate)
import Accelerate
#endif

/// Integrated loudness (ITU-R BS.1770-4, K-weighting + gating) and true peak (4x oversampling).
/// Same algorithm as the web version. On iOS the heavy loops run with Accelerate (vDSP);
/// the plain Swift version is kept as the reference.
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
        #if canImport(Accelerate) || FAKE_ACCELERATE
        return measureFast(channels: channels, frames: n, sampleRate: sr)
        #else
        return measureScalar(channels: channels, frames: n, sampleRate: sr)
        #endif
    }

    private static func channelWeight(_ c: Int, _ count: Int) -> Double {
        count >= 5 && (c == 4 || c == 5) ? 1.41 : (count >= 6 && c == 3 ? 0 : 1)
    }

    /// Gating (absolute -70 LUFS, then relative -10 LU) on 400 ms blocks with 75 % overlap.
    private static func finish(segE: [Double], nseg: Int, seg: Int, peak: Double) -> LoudnessResult {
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

    #if canImport(Accelerate) || FAKE_ACCELERATE
    /// Same maths with vDSP, processed in chunks: a few seconds even for long 96 kHz files.
    static func measureFast(channels: [UnsafePointer<Float>], frames n: Int, sampleRate sr: Double) -> LoudnessResult {
        let (s1, s2) = kWeighting(sr)
        let c1 = [s1.b0, s1.b1, s1.b2, s1.a1, s1.a2], c2 = [s2.b0, s2.b1, s2.b2, s2.a1, s2.a2]
        let seg = Int((sr * 0.1).rounded())
        let nseg = seg > 0 ? n / seg : 0
        var segE = [Double](repeating: 0, count: max(nseg, 1))
        var peak: Float = 0
        let chunk = max(seg, 1) * 64
        // Work buffers, with 2 leading slots for the filter history (vDSP_deq22D convention)
        var xin = [Double](repeating: 0, count: chunk + 2)
        var y = [Double](repeating: 0, count: chunk + 2)
        var z = [Double](repeating: 0, count: chunk + 2)
        var conv = [Float](repeating: 0, count: chunk)
        let phasesF = phases.map { $0.map { Float($0) } }

        for (c, x) in channels.enumerated() {
            let wgt = channelWeight(c, channels.count)
            guard n > 0 else { continue }
            var m: Float = 0
            vDSP_maxmgv(x, 1, &m, vDSP_Length(n))
            peak = max(peak, m)

            // K-weighting, two biquads, then energy per 100 ms segment
            for i in 0..<2 { xin[i] = 0; y[i] = 0; z[i] = 0 }
            var start = 0
            while start < n {
                let len = min(chunk, n - start)
                xin.withUnsafeMutableBufferPointer { b in vDSP_vspdp(x + start, 1, b.baseAddress! + 2, 1, vDSP_Length(len)) }
                vDSP_deq22D(xin, 1, c1, &y, 1, vDSP_Length(len))
                vDSP_deq22D(y, 1, c2, &z, 1, vDSP_Length(len))
                var off = 0
                while off < len {
                    let si = (start + off) / seg
                    let take = min(seg - (start + off) % seg, len - off)
                    if si < nseg {
                        var e = 0.0
                        z.withUnsafeBufferPointer { b in vDSP_svesqD(b.baseAddress! + 2 + off, 1, &e, vDSP_Length(take)) }
                        segE[si] += wgt * e
                    }
                    off += take
                }
                // Carry the last two samples of each stage into the next chunk
                xin[0] = xin[len]; xin[1] = xin[len + 1]
                y[0] = y[len]; y[1] = y[len + 1]
                z[0] = z[len]; z[1] = z[len + 1]
                start += len
            }

            // True peak: the 3 in-between points of the 4x oversampling, as 16-tap correlations
            if n > 2 * H {
                let total = n - 2 * H + 1   // outputs; output k uses x[k ..< k + taps]
                for cf in phasesF {
                    var k = 0
                    while k < total {
                        let len = min(chunk, total - k)
                        conv.withUnsafeMutableBufferPointer { b in
                            vDSP_conv(x + k, 1, cf, 1, b.baseAddress!, 1, vDSP_Length(len), vDSP_Length(taps))
                            var mm: Float = 0
                            vDSP_maxmgv(b.baseAddress!, 1, &mm, vDSP_Length(len))
                            peak = max(peak, mm)
                        }
                        k += len
                    }
                }
            }
        }
        return finish(segE: segE, nseg: nseg, seg: seg, peak: Double(peak))
    }
    #endif

    /// Reference implementation in plain Swift.
    static func measureScalar(channels: [UnsafePointer<Float>], frames n: Int, sampleRate sr: Double) -> LoudnessResult {
        let (s1, s2) = kWeighting(sr)
        let seg = Int((sr * 0.1).rounded())
        let nseg = seg > 0 ? n / seg : 0
        var segE = [Double](repeating: 0, count: max(nseg, 1))
        var peak: Double = 0
        let count = channels.count
        for (c, x) in channels.enumerated() {
            let wgt = channelWeight(c, count)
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
        return finish(segE: segE, nseg: nseg, seg: seg, peak: peak)
    }
}
