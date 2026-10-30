import Foundation

/// A word the user added in the app, optionally with a shortcut ("omw" -> "On my way!").
struct PersonalEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var word: String
    var shortcut: String = ""
}

/// What the keyboard learns from typing: word counts, word pairs, and words the user removed.
struct LearnedData: Codable {
    var unigrams: [String: Int] = [:]
    var bigrams: [String: [String: Int]] = [:]
    var blocked: Set<String> = []
}

struct ClipboardItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var text: String
    var date = Date()
    var pinned = false
}

enum SharedFile {
    static let personal = "personal-dictionary.json"
    static let learned = "learned-words.json"
    static let clipboard = "clipboard-history.json"

    static func url(_ name: String) -> URL { AppGroup.containerURL.appendingPathComponent(name) }

    static func load<T: Decodable>(_ type: T.Type, from name: String) -> T? {
        guard let data = try? Data(contentsOf: url(name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    static func save<T: Encodable>(_ value: T, to name: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: url(name), options: .atomic)
    }

    static func delete(_ name: String) {
        try? FileManager.default.removeItem(at: url(name))
    }
}

enum ClipboardStore {
    static let maxUnpinned = 30
    /// Unpinned items older than this are dropped, like Gboard's 1-hour expiry.
    static let expiry: TimeInterval = 60 * 60

    static func load() -> [ClipboardItem] {
        let items = SharedFile.load([ClipboardItem].self, from: SharedFile.clipboard) ?? []
        let now = Date()
        return items.filter { $0.pinned || now.timeIntervalSince($0.date) < expiry }
    }

    static func save(_ items: [ClipboardItem]) {
        var unpinnedCount = 0
        let trimmed = items.filter { item in
            if item.pinned { return true }
            unpinnedCount += 1
            return unpinnedCount <= maxUnpinned
        }
        SharedFile.save(trimmed, to: SharedFile.clipboard)
    }

    static func add(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        var items = load()
        let wasPinned = items.first(where: { $0.text == text })?.pinned ?? false
        items.removeAll { $0.text == text }
        items.insert(ClipboardItem(text: text, pinned: wasPinned), at: 0)
        save(items)
    }
}
