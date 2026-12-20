import UIKit

/// Reads and replaces the whole text of the field the keyboard is typing into.
///
/// iOS only shows a keyboard the text around the cursor, so to read everything we move the
/// cursor to the end and walk it backwards, collecting each window of text (the approach
/// Grammarly's keyboard uses). Each move needs a moment for the host app to update the context.
@MainActor
enum DocumentText {
    private static let settle: UInt64 = 70_000_000   // 70 ms

    /// Waits for the host app to update the text context, even if the task was cancelled (the keyboard
    /// closing). Reading or deleting without this wait would see stale text, and a delete could then
    /// remove text that was never read back.
    private static func settleAfterEdit() async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.asyncAfter(deadline: .now() + .nanoseconds(Int(settle))) { done.resume() }
        }
    }

    struct Snapshot {
        let text: String
        /// True when the walk was verified end to end; false means we only have the visible part.
        let complete: Bool
    }

    /// Reads the whole field and puts the cursor back where it was. Stops early if the task is cancelled.
    static func readAll(_ proxy: UITextDocumentProxy) async -> Snapshot {
        let fromEnd = await moveToEnd(proxy)
        var collected = ""
        var complete = true
        for _ in 0..<200 {
            if Task.isCancelled { complete = false; break }
            let before = proxy.documentContextBeforeInput ?? ""
            if before.isEmpty { break }
            collected = before + collected
            proxy.adjustTextPosition(byCharacterOffset: -offset(of: before))
            await settleAfterEdit()
            // After moving back, the text right after the cursor must be what we just read.
            // Busy apps can take longer to report it; wait a little more before giving up on the walk.
            let expected = String(before.prefix(12))
            var arrived = (proxy.documentContextAfterInput ?? "").hasPrefix(expected)
            for _ in 0..<3 where !arrived {
                await settleAfterEdit()
                arrived = (proxy.documentContextAfterInput ?? "").hasPrefix(expected)
            }
            if !arrived {
                complete = false
                break
            }
        }
        var text = collected
        if complete {
            // The cursor is at the start: one move back to where the user left it.
            proxy.adjustTextPosition(byCharacterOffset: offset(of: collected) - fromEnd)
        } else {
            await moveToEnd(proxy)
            text = (proxy.documentContextBeforeInput ?? "") + (proxy.documentContextAfterInput ?? "")
            proxy.adjustTextPosition(byCharacterOffset: -fromEnd)
        }
        await settleAfterEdit()
        return Snapshot(text: text, complete: complete)
    }

    /// Moves the cursor to the end and returns how far it moved (UTF-16 units).
    @discardableResult
    static func moveToEnd(_ proxy: UITextDocumentProxy) async -> Int {
        var moved = 0
        for _ in 0..<200 {
            let after = proxy.documentContextAfterInput ?? ""
            if after.isEmpty { break }
            proxy.adjustTextPosition(byCharacterOffset: offset(of: after))
            moved += offset(of: after)
            await settleAfterEdit()
        }
        return moved
    }

    /// Replaces `original` (the whole field) with `corrected`,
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
            await settleAfterEdit()
        }
        for _ in 0..<oldMiddle.count { proxy.deleteBackward() }
        proxy.insertText(newMiddle)
        await settleAfterEdit()
        await moveToEnd(proxy)
    }

    /// Highlights all text in the field as marked text so the host app shows it selected,
    /// and returns the selected text.
    static func selectAll(_ proxy: UITextDocumentProxy) async -> String {
        if let selected = proxy.selectedText, !selected.isEmpty {
            proxy.adjustTextPosition(byCharacterOffset: offset(of: selected))
            await settleAfterEdit()
        }
        await moveToEnd(proxy)
        var collected = ""
        for _ in 0..<200 {
            let before = proxy.documentContextBeforeInput ?? ""
            if before.isEmpty { break }
            collected = before + collected
            for _ in 0..<before.count { proxy.deleteBackward() }
            await settleAfterEdit()
        }
        if !collected.isEmpty {
            proxy.setMarkedText(collected, selectedRange: NSRange(location: 0, length: offset(of: collected)))
        }
        return collected
    }

    /// `adjustTextPosition` counts UTF-16 units, not grapheme clusters (emoji count as 2+).
    static func offset(of text: String) -> Int { text.utf16.count }
}
