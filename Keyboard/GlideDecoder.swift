import CoreGraphics
import Foundation

/// Turns a finger path over the letter keys into ranked word guesses.
/// Shape-and-location matching in the style of SHARK2, scored with word frequency.
enum GlideDecoder {
    static func decode(points raw: [CGPoint], centers: [Character: CGPoint], keyWidth kw: CGFloat,
                       lexicon: Lexicon, previous: String?) -> [String] {
        guard raw.count >= 2, !centers.isEmpty, kw > 0 else { return [] }
        let user = resample(raw, count: 64)
        let userShape = normalize(resample(raw, count: 32))
        let userLength = pathLength(raw)

        let radius = kw * 1.35
        let start = user.first!, end = user.last!
        let firsts = Set(centers.filter { distance($0.value, start) < radius }.map { $0.key })
        let lasts = Set(centers.filter { distance($0.value, end) < radius }.map { $0.key })
        guard !firsts.isEmpty, !lasts.isEmpty else { return [] }

        var results: [(String, Double)] = []
        var seen = Set<String>()
        for word in lexicon.glideCandidates(first: firsts, last: lasts) {
            let lower = word.lowercased()
            guard seen.insert(lower).inserted else { continue }
            var path: [CGPoint] = []
            var lastChar: Character?
            var valid = true
            for ch in lower where ch.isLetter {
                guard let c = centers[ch] else { valid = false; break }
                if ch != lastChar { path.append(c) }
                lastChar = ch
            }
            guard valid, !path.isEmpty else { continue }
            if path.count == 1 { path.append(path[0]) }

            let idealLength = pathLength(path)
            if abs(idealLength - userLength) > max(kw * 2.5, idealLength * 0.7) { continue }

            guard let alignment = alignmentCost(letters: path, user: user, limit: kw * 1.4) else { continue }
            let location = Double(alignment / kw)
            let shape = meanDistance(normalize(resample(path, count: 32)), userShape)
            let lengthPenalty = Double(abs(idealLength - userLength) / max(userLength, kw))
            let d = location * 1.0 + shape * 2.2 + lengthPenalty * 0.6
            let s = -d * 7 + lexicon.score(word, previous: previous) * 0.9
            results.append((word, s))
        }
        return results.sorted { $0.1 > $1.1 }.prefix(5).map { $0.0 }
    }

    /// Monotonic alignment of each letter to its nearest point on the user path.
    /// Returns the mean distance, or nil if any letter is too far from the path.
    private static func alignmentCost(letters: [CGPoint], user: [CGPoint], limit: CGFloat) -> CGFloat? {
        // Reject words with a letter far from the path first: that's most of them, and it's the cheap check.
        let near = limit * limit
        for letter in letters {
            let reached = user.contains { p in
                let dx = p.x - letter.x, dy = p.y - letter.y
                return dx * dx + dy * dy <= near
            }
            if !reached { return nil }
        }
        let n = user.count, m = letters.count
        var prev = [CGFloat](repeating: .greatestFiniteMagnitude, count: n)
        // First letter is anchored to the start of the path, last letter to the end.
        prev[0] = distance(letters[0], user[0])
        for i in 1..<m {
            var cur = [CGFloat](repeating: .greatestFiniteMagnitude, count: n)
            var runningMin = CGFloat.greatestFiniteMagnitude
            for j in 0..<n {
                runningMin = min(runningMin, prev[j])
                let d = distance(letters[i], user[j])
                if runningMin < .greatestFiniteMagnitude { cur[j] = runningMin + d }
            }
            prev = cur
        }
        let total = prev[n - 1]
        guard total < .greatestFiniteMagnitude else { return nil }
        return total / CGFloat(m)
    }

    static func resample(_ points: [CGPoint], count: Int) -> [CGPoint] {
        guard points.count > 1 else { return Array(repeating: points.first ?? .zero, count: count) }
        let total = pathLength(points)
        guard total > 0 else { return Array(repeating: points[0], count: count) }
        let step = total / CGFloat(count - 1)
        var out = [points[0]]
        out.reserveCapacity(count + 1)
        var acc: CGFloat = 0
        var from = points[0]
        var i = 1
        while i < points.count, out.count < count {
            let to = points[i]
            let d = distance(from, to)
            if acc + d >= step, d > 0 {
                let t = (step - acc) / d
                from = CGPoint(x: from.x + t * (to.x - from.x), y: from.y + t * (to.y - from.y))
                out.append(from)
                acc = 0
            } else {
                acc += d
                from = to
                i += 1
            }
        }
        while out.count < count { out.append(points.last!) }
        return Array(out.prefix(count))
    }

    private static func normalize(_ points: [CGPoint]) -> [CGPoint] {
        let xs = points.map(\.x), ys = points.map(\.y)
        let w = (xs.max()! - xs.min()!), h = (ys.max()! - ys.min()!)
        let scale = max(w, h, 1)
        let cx = xs.reduce(0, +) / CGFloat(xs.count), cy = ys.reduce(0, +) / CGFloat(ys.count)
        return points.map { CGPoint(x: ($0.x - cx) / scale, y: ($0.y - cy) / scale) }
    }

    private static func meanDistance(_ a: [CGPoint], _ b: [CGPoint]) -> Double {
        let n = min(a.count, b.count)
        guard n > 0 else { return 1 }
        var total: CGFloat = 0
        for i in 0..<n { total += distance(a[i], b[i]) }
        return Double(total / CGFloat(n))
    }

    static func pathLength(_ points: [CGPoint]) -> CGFloat {
        zip(points, points.dropFirst()).reduce(0) { $0 + distance($1.0, $1.1) }
    }

    static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
}
