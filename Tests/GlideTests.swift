import XCTest

/// Simulated finger paths over a QWERTY layout: straight lines between letters with a repeatable wobble.
final class GlideTests: XCTestCase {
    private static let lexicon: Lexicon = { let l = Lexicon(language: .english); l.loadIfNeeded(); l.loadGlideWords(); return l }()

    static let keyWidth: CGFloat = 39.5
    static let centers: [Character: CGPoint] = {
        var map: [Character: CGPoint] = [:]
        for (r, row) in ["qwertyuiop", "asdfghjkl", "zxcvbnm"].enumerated() {
            let offset = (10 - CGFloat(row.count)) / 2
            for (c, ch) in row.enumerated() {
                map[ch] = CGPoint(x: (CGFloat(c) + offset + 0.5) * keyWidth, y: (CGFloat(r) + 0.5) * 54)
            }
        }
        return map
    }()

    static func path(_ word: String, seed: UInt64) -> [CGPoint] {
        var state = seed &+ 0x9E37_79B9_7F4A_7C15
        func noise(_ amount: CGFloat) -> CGFloat {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return (CGFloat(state >> 33) / CGFloat(UInt32.max >> 1) - 0.5) * 2 * amount
        }
        let stops = word.compactMap { centers[$0] }.map { CGPoint(x: $0.x + noise(8), y: $0.y + noise(8)) }
        var out = [stops[0]]
        for (a, b) in zip(stops, stops.dropFirst()) {
            let steps = max(2, Int(hypot(b.x - a.x, b.y - a.y) / 9))
            for i in 1...steps {
                let t = CGFloat(i) / CGFloat(steps)
                out.append(CGPoint(x: a.x + (b.x - a.x) * t + noise(2), y: a.y + (b.y - a.y) * t + noise(2)))
            }
        }
        return out
    }

    private func accuracy(_ words: [String]) -> (top1: Int, top3: Int, missed: [String]) {
        var top1 = 0, top3 = 0, missed: [String] = []
        for w in words {
            for seed in UInt64(1)...3 {
                let guesses = GlideDecoder.decode(points: Self.path(w, seed: seed), centers: Self.centers,
                                                  keyWidth: Self.keyWidth, lexicon: Self.lexicon, previous: nil).map { $0.lowercased() }
                if guesses.first == w { top1 += 1 }
                if guesses.prefix(3).contains(w) { top3 += 1 } else if seed == 1 { missed.append(w) }
            }
        }
        return (top1, top3, missed)
    }

    static let common = ["the", "and", "hello", "there", "thanks", "where", "people", "because", "tomorrow", "morning",
                         "would", "about", "think", "really", "something", "going", "night", "please", "message", "home"]
    static let everyday = ["umbrella", "pharmacy", "elephant", "receipt", "awkward", "vacuum", "invoice", "neighbor",
                           "wallet", "laundry", "delicious", "annoying", "keyboard", "printer", "sandwich", "bicycle",
                           "mountain", "furniture", "blanket", "dentist", "airport", "luggage", "chocolate", "headache"]

    func testCommonWords() {
        let r = accuracy(Self.common)
        print("GLIDE common top1 \(r.top1)/\(Self.common.count * 3) top3 \(r.top3) missed \(r.missed)")
        XCTAssertGreaterThanOrEqual(r.top1, Self.common.count * 3 * 8 / 10)
    }

    func testEverydayWords() {
        let r = accuracy(Self.everyday)
        print("GLIDE everyday top1 \(r.top1)/\(Self.everyday.count * 3) top3 \(r.top3) missed \(r.missed)")
        XCTAssertGreaterThanOrEqual(r.top3, Self.everyday.count * 3 * 8 / 10)
    }

    func testLoadingExtraWordsIsQuick() {
        let l = Lexicon(language: .english)
        let t = CACurrentMediaTime()
        l.loadGlideWords()
        let ms = (CACurrentMediaTime() - t) * 1000
        print("PERF glide words load \(String(format: "%.0f", ms)) ms (background)")
        XCTAssertLessThan(ms, 500)
    }

    func testDecodeSpeed() {
        var worst = (word: "", ms: 0.0), total = 0.0
        let words = Self.common + Self.everyday
        for w in words {
            let p = Self.path(w, seed: 7)
            let t = CACurrentMediaTime()
            _ = GlideDecoder.decode(points: p, centers: Self.centers, keyWidth: Self.keyWidth, lexicon: Self.lexicon, previous: "the")
            let ms = (CACurrentMediaTime() - t) * 1000
            total += ms
            if ms > worst.ms { worst = (w, ms) }
        }
        print("PERF glide avg \(String(format: "%.1f", total / Double(words.count))) ms, worst \(worst.word) \(String(format: "%.1f", worst.ms)) ms")
        XCTAssertLessThan(total / Double(words.count), 60)
    }
}
