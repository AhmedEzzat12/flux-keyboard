import XCTest

/// Autocorrect, suggestions and their speed. Each test uses a fresh lexicon with nothing learned.
final class LexiconTests: XCTestCase {
    private static let lexicon: Lexicon = {
        let l = Lexicon(language: .english)
        l.loadIfNeeded()
        l.warmUpChecker()
        return l
    }()
    private var lexicon: Lexicon { Self.lexicon }

    private func correction(_ word: String, after previous: String? = nil) -> String? {
        lexicon.suggestions(for: word, previous: previous).autocorrect
    }

    func testCommonTyposAreCorrected() {
        let cases = ["teh": "the", "recieve": "receive", "dont": "don't", "im": "I'm", "adn": "and", "becuase": "because",
                     "thier": "their", "wierd": "weird", "tommorow": "tomorrow", "definately": "definitely",
                     "freind": "friend", "beleive": "believe", "untill": "until", "i": "I", "cant": "can't"]
        let wrong = cases.compactMap { typed, want -> String? in
            let got = correction(typed)
            return got == want ? nil : "\(typed) → \(got ?? "nil"), want \(want)"
        }
        XCTAssertTrue(wrong.isEmpty, wrong.joined(separator: "; "))
    }

    func testRealWordsAreLeftAlone() {
        let words = ["umbrella", "pharmacy", "laundry", "the", "were", "well", "ill", "its", "wallet", "invoice", "hello"]
        let wrong = words.compactMap { w in correction(w).map { "\(w) → \($0)" } }
        XCTAssertTrue(wrong.isEmpty, wrong.joined(separator: "; "))
    }

    func testDeliberateSpellingsAreLeftAlone() {
        let words = ["h2o", "mp3s", "covid19", "NASA", "ASAP", "JSONB", "iPhone", "iOS", "McDnald", "GitHb", "b2b", "4th"]
        let wrong = words.compactMap { w in correction(w).map { "\(w) → \($0)" } }
        XCTAssertTrue(wrong.isEmpty, wrong.joined(separator: "; "))
    }

    func testContractionsKeepTheTypedCase() {
        XCTAssertEqual(correction("Dont"), "Don't")
        XCTAssertEqual(correction("DONT"), "DON'T")
        XCTAssertEqual(correction("im"), "I'm")
    }

    func testLetsDependsOnContext() {
        XCTAssertEqual(correction("lets"), "let's")
        XCTAssertEqual(correction("lets", after: "so"), "let's")
        XCTAssertNil(correction("lets", after: "he"))
        XCTAssertNil(correction("lets", after: "which"))
    }

    func testAddressesHandlesAndTagsAreDetected() {
        for text in ["@sarra", "hi @sarra", "#tbtt", "see example.co", "me@sitte", "a/pathh", "www.exampel", "snake_casee"] {
            XCTAssertTrue(Lexicon.isInsideAddress(text), text)
        }
        for text in ["", "hello teh", "End. teh", "...so", "wait...teh", "(teh", "well-knwon", "dont", "@sara teh", "@sara "] {
            XCTAssertFalse(Lexicon.isInsideAddress(text), text)
        }
    }

    func testUndoingOneCorrectionDoesNotDisableIt() {
        let l = Lexicon(language: .english)
        // What the keyboard does: correct, undo, then finish the word as typed.
        l.learn("receive", previous: nil)
        l.unlearn("receive", previous: nil)
        l.learn("recieve", previous: nil)
        XCTAssertNil(l.learned.unigrams["receive"])
        XCTAssertEqual(l.suggestions(for: "recieve", previous: nil).autocorrect, "receive")
        l.learn("recieve", previous: nil)   // Typed on purpose again: now it's the user's word.
        XCTAssertNil(l.suggestions(for: "recieve", previous: nil).autocorrect)
    }

    func testSuggestionSpeed() {
        let words = ["t", "th", "thi", "s", "st", "str", "stre", "c", "co", "con", "comp", "xyl", "teh", "wrld", "ppl",
                     "recieve", "tommorow", "p", "pr", "pre"]
        var worst = (word: "", ms: 0.0), total = 0.0
        for w in words { _ = lexicon.suggestions(for: w, previous: "the") }   // Warm the checker caches.
        for w in words {
            let t = CACurrentMediaTime()
            for _ in 0..<5 { _ = lexicon.suggestions(for: w, previous: "the") }
            let ms = (CACurrentMediaTime() - t) * 1000 / 5
            total += ms
            if ms > worst.ms { worst = (w, ms) }
        }
        print("PERF suggestions avg \(String(format: "%.2f", total / Double(words.count))) ms, worst \(worst.word) \(String(format: "%.2f", worst.ms)) ms")
        XCTAssertLessThan(worst.ms, 60)
    }
}
