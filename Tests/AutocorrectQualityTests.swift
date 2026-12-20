import XCTest

/// Autocorrect over hundreds of generated typos, so a tuning change that helps one word can't quietly hurt the rest.
final class AutocorrectQualityTests: XCTestCase {
    static let en: Lexicon = { let l = Lexicon(language: .english); l.loadIfNeeded(); l.warmUpChecker(); return l }()
    static let ar: Lexicon = { let l = Lexicon(language: .arabic); l.loadIfNeeded(); l.warmUpChecker(); return l }()
    struct RNG: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s ^ (s >> 29) } }

    func typo(_ w: String, _ kind: Int, _ p: Proximity, _ r: inout RNG) -> String {
        var c = Array(w)
        let i = Int.random(in: 1..<(c.count - 1), using: &r)
        switch kind {
        case 0: c.swapAt(i, i + 1)
        case 1: c.remove(at: i)
        case 2: c.insert(c[i], at: i)
        default: if let n = p.neighbors(of: c[i]).filter({ $0.isLetter }).sorted().randomElement(using: &r) { c[i] = n }
        }
        return String(c)
    }
    func run(_ l: Lexicon, _ words: [String], _ name: String, atLeast: [Double]) {
        var r = RNG(s: 42)
        for (k, kn) in ["swap", "missing", "double", "neighbour"].enumerated() {
            var ok = 0, none = 0, n = 0, top3 = 0, bad: [String] = []
            for w in words {
                let t = typo(w, k, l.proximity, &r)
                if t == w || l.isKnown(t) { continue }
                n += 1
                let s = l.suggestions(for: t, previous: nil)
                if s.autocorrect?.lowercased() == w { ok += 1 } else { if s.autocorrect == nil { none += 1 }; bad.append("\(t)>\(s.autocorrect ?? "-")(\(w))") }
                if s.candidates.prefix(3).contains(where: { $0.lowercased() == w }) { top3 += 1 }
            }
print("PERF \(name) \(kn): fixed \(ok)/\(n) untouched \(none) top3 \(top3) e.g. \(bad.prefix(8).joined(separator: " "))")
            XCTAssertGreaterThanOrEqual(Double(ok) / Double(n), atLeast[k], "\(name) \(kn)")
        }
    }
    func testTypos() {
        let ranked = Self.en.ranked.map { $0.lowercased() }.filter { $0.count >= 4 && $0.allSatisfy(\.isLetter) }
        run(Self.en, stride(from: 0, to: ranked.count, by: 8).map { ranked[$0] }, "EN-common", atLeast: [0.88, 0.70, 0.92, 0.90])
        let ext = GlideWords.list.split(whereSeparator: \.isWhitespace).map(String.init).filter { $0.count >= 5 && $0.count <= 9 }
        run(Self.en, stride(from: 0, to: ext.count, by: 160).map { ext[$0] }, "EN-rare", atLeast: [0.75, 0.45, 0.82, 0.80])
        let ar = Self.ar.ranked.filter { $0.count >= 4 }
        run(Self.ar, stride(from: 0, to: ar.count, by: 5).map { ar[$0] }, "AR", atLeast: [0.9, 0.75, 0.94, 0.95])
    }
    func testFalseCorrections() {
        let ext = GlideWords.list.split(whereSeparator: \.isWhitespace).map(String.init)
        var bad: [String] = [], n = 0
        for i in stride(from: 0, to: ext.count, by: 40) { n += 1; if let a = Self.en.suggestions(for: ext[i], previous: nil).autocorrect { bad.append("\(ext[i])>\(a)") } }
        XCTAssertTrue(bad.isEmpty, "real words changed: \(bad.prefix(10)) of \(n)")
        for w in "habibi inshallah yalla lol omg idk tbh gonna wanna ngl btw hmm haha nah pls thx gg asap mins kg".split(separator: " ") {
            XCTAssertNil(Self.en.suggestions(for: String(w), previous: nil).autocorrect, String(w))
        }
        for w in "ازيك عامل النهارده عايز فين دلوقتي كده مش عشان بكره امبارح حبيبي تمام ماشي".split(separator: " ") {
            XCTAssertNil(Self.ar.suggestions(for: String(w), previous: nil).autocorrect, String(w))
        }
    }
    func testNamesAreCapitalisedNotReplaced() {
        let names = ["ahmed": "Ahmed", "sara": "Sara", "omar": "Omar", "youssef": "Youssef", "cairo": "Cairo",
                     "giza": "Giza", "github": "GitHub", "iphone": "iPhone"]
        for (typed, want) in names { XCTAssertEqual(Self.en.suggestions(for: typed, previous: nil).autocorrect, want) }
        let l = Lexicon(language: .english)
        for _ in 0..<3 { l.learn("Ahmed", previous: nil) }
        XCTAssertEqual(l.suggestions(for: "ahmed", previous: nil).autocorrect, "Ahmed", "still capitalised once learned")
        XCTAssertTrue(l.suggestions(for: "ahm", previous: nil).candidates.contains("Ahmed"))
    }
    func testSuggestionsStayFastWithThousandsOfLearnedWords() {
        let l = Lexicon(language: .english); l.loadIfNeeded()
        let ext = GlideWords.list.split(whereSeparator: \.isWhitespace).map(String.init)
        for i in 0..<4900 { l.learn(ext[i * 10], previous: "the", weight: 2) }
        for w in ["t", "stre", "recieve"] {
            _ = l.suggestions(for: w, previous: "the")
            let t = CACurrentMediaTime()
            for _ in 0..<5 { _ = l.suggestions(for: w, previous: "the") }
            XCTAssertLessThan((CACurrentMediaTime() - t) * 200, 10, w)
        }
    }
    func testEmojiSearch() {
        XCTAssertEqual(EmojiData.search("egypt").first, "🇪🇬")
        XCTAssertEqual(EmojiData.search("مصر").first, "🇪🇬")
        XCTAssertEqual(EmojiData.search("pizz").first, "🍕")
        XCTAssertEqual(EmojiData.search("thumbs up"), ["👍"])
        XCTAssertEqual(EmojiData.search("thank you").first, "🙏")
        XCTAssertFalse(EmojiData.search("ok").contains("💔"), "matches inside words are noise")
        XCTAssertEqual(EmojiData.suggestions(for: "letter").filter { $0.unicodeScalars.first!.value >= 0x1F1E6 && $0.unicodeScalars.first!.value <= 0x1F1FF }, [])
    }
}
