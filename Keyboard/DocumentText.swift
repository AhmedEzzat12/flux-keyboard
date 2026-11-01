import UIKit

/// Reads and replaces the whole text of the field the keyboard is typing into.
///
/// iOS only shows a keyboard the text around the cursor, so to read everything we move the
/// cursor to the end and walk it backwards, collecting each window of text (the approach
/// Grammarly's keyboard uses). Each move needs a moment for the host app to update the context.
@MainActor
enum DocumentText {
    private static let settle: UInt64 = 70_000_000   // 70 ms

    struct Snapshot {
        let text: String
        /// True when the walk was verified end to end; false means we only have the visible part.
        let complete: Bool
    }

    static func readAll(_ proxy: UITextDocumentProxy) async -> Snapshot {
        await moveToEnd(proxy)
        var collected = ""
        var complete = true
        for _ in 0..<200 {
            let before = proxy.documentContextBeforeInput ?? ""
            if before.isEmpty { break }
            collected = before + collected
            proxy.adjustTextPosition(byCharacterOffset: -offset(of: before))
            try? await Task.sleep(nanoseconds: settle)
            // After moving back, the text right after the cursor must be what we just read.
            let after = proxy.documentContextAfterInput ?? ""
            if !after.hasPrefix(String(before.prefix(12))) {
                complete = false
                break
            }
        }
        await moveToEnd(proxy)
        if !complete {
            let visible = (proxy.documentContextBeforeInput ?? "") + (proxy.documentContextAfterInput ?? "")
            return Snapshot(text: visible, complete: false)
        }
        return Snapshot(text: collected, complete: true)
    }

    static func moveToEnd(_ proxy: UITextDocumentProxy) async {
        for _ in 0..<200 {
            let after = proxy.documentContextAfterInput ?? ""
            if after.isEmpty { return }
            proxy.adjustTextPosition(byCharacterOffset: offset(of: after))
            try? await Task.sleep(nanoseconds: settle)
        }
    }

    /// Replaces `original` (the whole field, cursor at its end) with `corrected`,
    /// touching only the part that changed so long texts stay fast.
    static func replaceAll(_ proxy: UITextDocumentProxy, original: String, corrected: String) async {
        let a = Array(original), b = Array(corrected)
        var prefix = 0
        while prefix < a.count, prefix < b.count, a[prefix] == b[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < a.count - prefix, suffix < b.count - prefix, a[a.count - 1 - suffix] == b[b.count - 1 - suffix] {
            suffix += 1
        }
        let oldMiddle = a[prefix..<(a.count - suffix)]
        let newMiddle = String(b[prefix..<(b.count - suffix)])
        await moveToEnd(proxy)
        if suffix > 0 {
            proxy.adjustTextPosition(byCharacterOffset: -offset(of: String(a.suffix(suffix))))
            try? await Task.sleep(nanoseconds: settle)
        }
        for _ in 0..<oldMiddle.count { proxy.deleteBackward() }
        proxy.insertText(newMiddle)
        try? await Task.sleep(nanoseconds: settle)
        await moveToEnd(proxy)
    }

    /// Highlights all text in the field as marked text so the host app shows it selected,
    /// and returns the selected text.
    static func selectAll(_ proxy: UITextDocumentProxy) async -> String {
        if let selected = proxy.selectedText, !selected.isEmpty {
            proxy.adjustTextPosition(byCharacterOffset: offset(of: selected))
            try? await Task.sleep(nanoseconds: settle)
        }
        await moveToEnd(proxy)
        var collected = ""
        for _ in 0..<200 {
            let before = proxy.documentContextBeforeInput ?? ""
            if before.isEmpty { break }
            collected = before + collected
            let chars = before.count
            for _ in 0..<chars { proxy.deleteBackward() }
            if chars < 200 { break }
            try? await Task.sleep(nanoseconds: settle)
        }
        if !collected.isEmpty {
            proxy.setMarkedText(collected, selectedRange: NSRange(location: 0, length: offset(of: collected)))
        }
        return collected
    }

    /// `adjustTextPosition` counts UTF-16 units, not grapheme clusters (emoji count as 2+).
    static func offset(of text: String) -> Int { text.utf16.count }
}
