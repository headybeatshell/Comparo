import Foundation
#if canImport(Accelerate)
import Accelerate
#endif

/// Masking detector, same analysis as the web version:
/// 8192-point STFT (Hann), 1/6-octave bands from 31.5 Hz, and per band and per moment a conflict score
/// that is high when both stems are active there with less than 12 dB between them.
struct GhostZone: Identifiable, Equatable {
    var id: Int
    var lo: Double, hi: Double, center: Double
    var score: Double   // average conflict over time, summed over the zone's bands
    var share: Double   // share of the time both are active and masking (0…1)
    var diff: Double    // A minus B in dB where they mask (positive: A louder)
}

struct GhostResult {
    var frames: Int, bands: Int, hop: Int, n: Int, sampleRate: Double
    var centers: [Double]
    var conflict: [Float]   // frames × bands, row-major by frame
    var avgA: [Double], avgB: [Double]
    var zones: [GhostZone]
}

enum GhostAnalysis {
    static func run(a: [Float], b: [Float], sampleRate sr: Double, progress: (Double) -> Void = { _ in }) -> GhostResult {
        let N = 8192
        let len = max(a.count, b.count)
        let hop = max(2048, Int((Double(max(0, len - N)) / 1800).rounded(.up)))
        let frames = max(1, max(0, len - N) / hop + 1)

        var centers: [Double] = [], lo: [Int] = [], hi: [Int] = []
        var k = 0
        while true {
            let f = 31.5 * pow(2, Double(k) / 6)
            if f > 16500 || f > sr / 2 * 0.9 { break }
            centers.append(f)
            let l = f * pow(2, -1.0 / 12), h = f * pow(2, 1.0 / 12)
            var bl = Int((l * Double(N) / sr).rounded(.up)), bh = Int((h * Double(N) / sr).rounded(.down))
            if bh < bl { bl = Int((f * Double(N) / sr).rounded()); bh = bl }
            lo.append(bl); hi.append(bh)
            k += 1
        }
        let B = centers.count
        let win = (0..<N).map { 0.5 - 0.5 * cos(2 * Double.pi * Double($0) / Double(N - 1)) }
        let dft = DFT(N)

        func spectrum(_ x: [Float], offset: Double) -> [Float] {
            var L = [Float](repeating: 0, count: frames * B)
            var re = [Double](repeating: 0, count: N), im = [Double](repeating: 0, count: N)
            for t in 0..<frames {
                let o = t * hop
                for i in 0..<N { re[i] = (o + i < x.count ? Double(x[o + i]) : 0) * win[i]; im[i] = 0 }
                dft.forward(&re, &im)
                for kk in 0..<B {
                    var p = 0.0
                    if lo[kk] <= hi[kk] { for j in lo[kk]...hi[kk] { p += re[j] * re[j] + im[j] * im[j] } }
                    L[t * B + kk] = Float(10 * log10(p * 16 / Double(N * N) + 1e-20))
                }
                if t % 50 == 0 { progress(Double(t) / Double(frames) * 0.5 + offset) }
            }
            return L
        }
        let LA = spectrum(a, offset: 0), LB = spectrum(b, offset: 0.5)

        func stats(_ L: [Float]) -> (g: Float, bm: [Float]) {
            var g = -Float.infinity
            var bm = [Float](repeating: -.infinity, count: B)
            for t in 0..<frames { for kk in 0..<B { let v = L[t * B + kk]; if v > g { g = v }; if v > bm[kk] { bm[kk] = v } } }
            return (g, bm)
        }
        let sa = stats(LA), sb = stats(LB)
        func clamp(_ v: Double) -> Double { v < 0 ? 0 : v > 1 ? 1 : v }

        var C = [Float](repeating: 0, count: frames * B)
        var sumC = [Double](repeating: 0, count: B), hits = sumC, either = sumC, diffW = sumC
        var pA = sumC, pB = sumC, nA = sumC, nB = sumC
        for t in 0..<frames {
            for kk in 0..<B {
                let i = t * B + kk, la = LA[i], lb = LB[i]
                let actA = la > sa.g - 50 && la > sa.bm[kk] - 24
                let actB = lb > sb.g - 50 && lb > sb.bm[kk] - 24
                if la > sa.g - 70 { pA[kk] += pow(10, Double(la) / 10); nA[kk] += 1 }
                if lb > sb.g - 70 { pB[kk] += pow(10, Double(lb) / 10); nB[kk] += 1 }
                if actA || actB { either[kk] += 1 }
                if !(actA && actB) { continue }
                let rel = min(clamp(Double(la - (sa.g - 50)) / 30), clamp(Double(lb - (sb.g - 50)) / 30))
                let c = clamp(1 - Double(abs(la - lb)) / 12) * rel
                C[i] = Float(c)
                sumC[kk] += c
                if c > 0.3 { hits[kk] += 1; diffW[kk] += Double(la - lb) * c }
            }
        }
        let avgA = (0..<B).map { nA[$0] > 0 ? 10 * log10(pA[$0] / nA[$0]) : -120 }
        let avgB = (0..<B).map { nB[$0] > 0 ? 10 * log10(pB[$0] / nB[$0]) : -120 }
        let score = sumC.map { $0 / Double(frames) }
        let maxS = max(score.max() ?? 0, 0)

        var zones: [GhostZone] = []
        if maxS > 0.02 {
            let thr = max(0.03, maxS * 0.3)
            var cur: (k0: Int, k1: Int, score: Double, peak: Int, hits: Double, diff: Double, w: Double)?
            for kk in 0...B {
                let on = kk < B && score[kk] >= thr
                if on {
                    if cur == nil { cur = (kk, kk, 0, kk, 0, 0, 0) }
                    cur!.k1 = kk
                    cur!.score += score[kk]
                    if score[kk] > score[cur!.peak] { cur!.peak = kk }
                    cur!.hits = max(cur!.hits, hits[kk] / max(1, either[kk]))
                    cur!.diff += diffW[kk]; cur!.w += sumC[kk]
                } else if let z = cur {
                    zones.append(GhostZone(id: 0, lo: centers[z.k0] * pow(2, -1.0 / 12), hi: centers[z.k1] * pow(2, 1.0 / 12),
                                           center: centers[z.peak], score: z.score, share: z.hits,
                                           diff: z.w > 0 ? z.diff / z.w : 0))
                    cur = nil
                }
            }
            zones.sort { $0.score > $1.score }
            zones = Array(zones.prefix(6))
            for i in zones.indices { zones[i].id = i }
        }
        progress(1)
        return GhostResult(frames: frames, bands: B, hop: hop, n: N, sampleRate: sr, centers: centers,
                           conflict: C, avgA: avgA, avgB: avgB, zones: zones)
    }

    // MARK: - Texts (same wording as the web version)

    static func freq(_ f: Double) -> String {
        if f < 1000 { return "\(Int(f.rounded())) Hz" }
        let k = (f / 100).rounded() / 10
        return (k == k.rounded() ? String(Int(k)) : Lang.decimal(k, 1)) + " kHz"
    }

    static func range(_ a: Double, _ b: Double) -> String {
        a < 1000 && b < 1000 ? "\(Int(a.rounded()))–\(Int(b.rounded())) Hz" : "\(freq(a)) – \(freq(b))"
    }

    /// Internal name of the frequency region (picks the advice). `regionLabel` is what the user reads.
    static func region(_ f: Double) -> String {
        f < 60 ? "Sub" : f < 250 ? "Grave" : f < 500 ? "Bas-médium" : f < 2000 ? "Médium"
            : f < 4000 ? "Haut-médium" : f < 8000 ? "Présence" : "Air"
    }

    static func regionLabel(_ f: Double) -> String {
        switch region(f) {
        case "Sub": return L("Sub")
        case "Grave": return L("Grave")
        case "Bas-médium": return L("Bas-médium")
        case "Médium": return L("Médium")
        case "Haut-médium": return L("Haut-médium")
        case "Présence": return L("Présence")
        default: return L("Air")
        }
    }

    static func stats(_ z: GhostZone) -> String {
        let dom = abs(z.diff) < 1.5 ? L("niveaux très proches")
            : L("\(z.diff > 0 ? "A" : "B") plus fort de \(Format.db(abs(z.diff))) dB")
        return L("Masquage \(percent(z.share)) du temps · \(dom)")
    }

    /// "42 %" in French, "42%" in English
    static func percent(_ share: Double) -> String {
        let n = Int((share * 100).rounded())
        return Lang.isFrench ? "\(n) %" : "\(n)%"
    }

    static func advice(_ z: GhostZone) -> String {
        let close = abs(z.diff) < 1.5
        let strong = z.diff > 0 ? "A" : "B", weak = z.diff > 0 ? "B" : "A"
        let at = freq(z.center), r = region(z.center), inter = z.share < 0.4
        let low = r == "Sub" || r == "Grave"
        if low && inter {
            return L("Conflit par moments vers \(at). Un sidechain ou un EQ dynamique sur l’un des deux, déclenché par l’autre, libère la place seulement quand ils jouent ensemble.")
        }
        let amount = low ? L("de 2 à 4 dB") : (r == "Bas-médium" || r == "Médium" || r == "Haut-médium") ? L("de 2 à 3 dB") : L("de 1 à 3 dB")
        let cut = close ? L("Décidez lequel des deux doit occuper cette zone, puis creusez l’autre \(amount) vers \(at)")
            : L("\(strong) domine ici : creusez \(weak) \(amount) vers \(at)")
        if low { return L("\(cut) avec un Q moyen. Si le grave n’est pas son rôle, un filtre passe-haut juste en dessous aide aussi.") }
        if r == "Bas-médium" { return L("\(cut). C’est souvent là que le mix devient boueux.") }
        if r == "Médium" || r == "Haut-médium" { return L("\(cut) pour laisser l’autre devant. Un panoramique différent peut aussi les séparer.") }
        return L("\(cut), ou décalez la zone de brillance de l’un des deux.")
    }
}

/// Forward complex DFT, unscaled (same convention as the web version's FFT).
final class DFT {
    let n: Int
    #if canImport(Accelerate) || FAKE_ACCELERATE
    private let setup: vDSP_DFT_SetupD
    private var outRe: [Double], outIm: [Double]
    init(_ n: Int) {
        self.n = n
        setup = vDSP_DFT_zop_CreateSetupD(nil, vDSP_Length(n), .FORWARD)!
        outRe = [Double](repeating: 0, count: n); outIm = outRe
    }
    deinit { vDSP_DFT_DestroySetupD(setup) }
    func forward(_ re: inout [Double], _ im: inout [Double]) {
        vDSP_DFT_ExecuteD(setup, re, im, &outRe, &outIm)
        swap(&re, &outRe); swap(&im, &outIm)
    }
    #else
    private let cosT: [Double], sinT: [Double]
    init(_ n: Int) {
        self.n = n
        cosT = (0..<n / 2).map { cos(2 * Double.pi * Double($0) / Double(n)) }
        sinT = (0..<n / 2).map { sin(2 * Double.pi * Double($0) / Double(n)) }
    }
    func forward(_ re: inout [Double], _ im: inout [Double]) { DFT.radix2(&re, &im, cosT, sinT) }
    #endif

    /// Plain radix-2 FFT, kept as the reference.
    static func radix2(_ re: inout [Double], _ im: inout [Double], _ cosT: [Double], _ sinT: [Double]) {
        let n = re.count
        var j = 0
        for i in 1..<n {
            var bit = n >> 1
            while j & bit != 0 { j ^= bit; bit >>= 1 }
            j ^= bit
            if i < j { re.swapAt(i, j); im.swapAt(i, j) }
        }
        var size = 2
        while size <= n {
            let half = size >> 1, step = n / size
            var i = 0
            while i < n {
                var kk = 0
                for jj in 0..<half {
                    let a = i + jj, b = a + half
                    let tr = re[b] * cosT[kk] + im[b] * sinT[kk]
                    let ti = -re[b] * sinT[kk] + im[b] * cosT[kk]
                    re[b] = re[a] - tr; im[b] = im[a] - ti
                    re[a] += tr; im[a] += ti
                    kk += step
                }
                i += size
            }
            size <<= 1
        }
    }
}
