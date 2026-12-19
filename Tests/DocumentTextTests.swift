import XCTest

/// A stand-in for the host app's text field. Like iOS, offsets are UTF-16 units and only text near the cursor is visible.
final class FakeDocument: NSObject, UITextDocumentProxy {
    private(set) var text: NSMutableString
    private(set) var cursor: Int
    private let window: Int
    var moves = 0

    init(_ text: String, cursor: Int, window: Int = 60) {
        self.text = NSMutableString(string: text); self.cursor = cursor; self.window = window
    }
    var documentContextBeforeInput: String? {
        let start = cursor - window <= 0 ? 0 : text.rangeOfComposedCharacterSequence(at: cursor - window).location
        return cursor == 0 ? nil : text.substring(with: NSRange(location: start, length: cursor - start))
    }
    var documentContextAfterInput: String? {
        var end = min(text.length, cursor + window)
        if end < text.length { end = text.rangeOfComposedCharacterSequence(at: end).location }
        return end == cursor ? nil : text.substring(with: NSRange(location: cursor, length: end - cursor))
    }
    var selectedText: String? { nil }
    var documentInputMode: UITextInputMode? { nil }
    let documentIdentifier = UUID()
    func adjustTextPosition(byCharacterOffset offset: Int) { moves += 1; cursor = min(max(cursor + offset, 0), text.length) }
    func setMarkedText(_ markedText: String, selectedRange: NSRange) {}
    func unmarkText() {}
    var hasText: Bool { text.length > 0 }
    func insertText(_ t: String) { text.insert(t, at: cursor); cursor += (t as NSString).length }
    func deleteBackward() {
        guard cursor > 0 else { return }
        let r = text.rangeOfComposedCharacterSequence(at: cursor - 1)
        text.deleteCharacters(in: r); cursor = r.location
    }
}

@MainActor
final class DocumentTextTests: XCTestCase {
    private let long = String(repeating: "The quick brown fox 🦊 jumps over it. ", count: 8)

    func testReadAllReturnsEverythingAndKeepsTheCursor() async {
        let doc = FakeDocument(long, cursor: 25)
        let snap = await DocumentText.readAll(doc)
        XCTAssertEqual(snap.text, long)
        XCTAssertTrue(snap.complete)
        XCTAssertEqual(doc.cursor, 25, "reading the text must not move the user's cursor")
    }

    func testCancelledReadStillRestoresTheCursor() async {
        let doc = FakeDocument(long, cursor: 25)
        let job = Task { await DocumentText.readAll(doc) }
        try? await Task.sleep(nanoseconds: 450_000_000)
        job.cancel()
        let snap = await job.value
        XCTAssertFalse(snap.complete)
        XCTAssertEqual(doc.cursor, 25)
    }

    func testReplaceAllFromTheMiddle() async {
        let doc = FakeDocument("i has a apple 🍎 today", cursor: 3)
        await DocumentText.replaceAll(doc, original: "i has a apple 🍎 today", corrected: "I have an apple 🍎 today")
        XCTAssertEqual(doc.text as String, "I have an apple 🍎 today")
    }
}
