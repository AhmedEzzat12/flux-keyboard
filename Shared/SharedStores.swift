import ImageIO
import UIKit
import UniformTypeIdentifiers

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
    /// File name of a copied image in the clipboard image folder; `text` is empty for images.
    var imageFile: String? = nil

    var isImage: Bool { imageFile != nil }
}

enum SharedFile {
    static let personal = "personal-dictionary.json"
    static let learned = "learned-words.json"
    /// Learned words for every language (English, then Arabic).
    static let learnedFiles = [learned, "learned-words-ar.json"]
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
    static let maxUnpinned = 100
    private static let imageFolder = "clipboard-images"
    /// Last pasteboard change we saved, shared by the app and the keyboard so each copy is saved once.
    private static let changeCountKey = "clipboardChangeCount"

    /// How long unpinned items are kept; nil keeps them until the 100-item limit.
    static var retention: TimeInterval? {
        let hours = AppGroup.defaults.object(forKey: SettingKey.clipboardRetention) as? Int ?? 168
        return hours == 0 ? nil : TimeInterval(hours) * 3600
    }

    static func load() -> [ClipboardItem] {
        let items = SharedFile.load([ClipboardItem].self, from: SharedFile.clipboard) ?? []
        guard let retention else { return items }
        let now = Date()
        return items.filter { $0.pinned || now.timeIntervalSince($0.date) < retention }
    }

    static func save(_ items: [ClipboardItem]) {
        var unpinnedCount = 0
        let trimmed = items.filter { item in
            if item.pinned { return true }
            unpinnedCount += 1
            return unpinnedCount <= maxUnpinned
        }
        SharedFile.save(trimmed, to: SharedFile.clipboard)
        removeOrphanImages(keeping: Set(trimmed.compactMap(\.imageFile)))
    }

    /// The whole history is loaded into the keyboard's small memory, so huge copies (a pasted log) aren't kept.
    static let maxTextLength = 100_000

    /// Returns false if the text wasn't saved (empty or too long).
    @discardableResult
    static func add(_ text: String) -> Bool {
        guard text.utf16.count <= maxTextLength,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        var items = load()
        let wasPinned = items.first(where: { $0.text == text })?.pinned ?? false
        items.removeAll { $0.text == text && !$0.isImage }
        items.insert(ClipboardItem(text: text, pinned: wasPinned), at: 0)
        save(items)
        return true
    }

    private static let maxImageSide: CGFloat = 2048

    /// The copied image, already shrunk. `pasteboard.image` decodes at full size first (a 48 MP photo is
    /// ~190 MB, and iOS kills keyboards well below that), so read the compressed data and let ImageIO
    /// decode it straight to the small size.
    private static func readImage(_ pasteboard: UIPasteboard) -> UIImage? {
        let type = pasteboard.types.first { UTType($0)?.conforms(to: .image) == true }
        guard let type, let data = pasteboard.data(forPasteboardType: type) else { return pasteboard.image }
        return shrunkImage(from: data)
    }

    static func shrunkImage(from data: Data, maxSide: CGFloat = maxImageSide) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxSide,
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }

    static func add(image: UIImage) {
        let scaled = image.downscaled(maxSide: maxImageSide)
        guard let data = scaled.jpegData(compressionQuality: 0.82) else { return }
        let name = UUID().uuidString + ".jpg"
        try? FileManager.default.createDirectory(at: imagesURL, withIntermediateDirectories: true)
        guard (try? data.write(to: imagesURL.appendingPathComponent(name))) != nil else { return }
        var items = load()
        items.insert(ClipboardItem(text: "", imageFile: name), at: 0)
        save(items)
    }

    /// Small, decoded thumbnails for the clipboard lists, so a few dozen images don't cost tens of MB
    /// (keyboards are killed by iOS above a modest memory limit).
    private static let thumbnails: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 60
        return cache
    }()

    static func cachedThumbnail(for item: ClipboardItem) -> UIImage? {
        guard let file = item.imageFile else { return nil }
        return thumbnails.object(forKey: file as NSString)
    }

    /// Reads and shrinks the image off the main thread, then calls back on the main thread.
    static func loadThumbnail(for item: ClipboardItem, maxSide: CGFloat = 240, completion: @escaping (UIImage?) -> Void) {
        guard let file = item.imageFile else { completion(nil); return }
        if let cached = thumbnails.object(forKey: file as NSString) { completion(cached); return }
        let url = imagesURL.appendingPathComponent(file)
        DispatchQueue.global(qos: .userInitiated).async {
            // ImageIO builds the thumbnail straight from the file, without decoding the full image.
            var thumb: UIImage?
            if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
               let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                   kCGImageSourceCreateThumbnailFromImageAlways: true,
                   kCGImageSourceCreateThumbnailWithTransform: true,
                   kCGImageSourceShouldCacheImmediately: true,
                   kCGImageSourceThumbnailMaxPixelSize: maxSide,
               ] as CFDictionary) {
                thumb = UIImage(cgImage: cg)
                thumbnails.setObject(thumb!, forKey: file as NSString)
            }
            DispatchQueue.main.async { completion(thumb) }
        }
    }

    static func image(for item: ClipboardItem) -> UIImage? {
        guard let file = item.imageFile else { return nil }
        return UIImage(contentsOfFile: imagesURL.appendingPathComponent(file).path)
    }

    /// Saves whatever is on the system clipboard if it changed since the last save.
    /// Returns the new item, or nil if nothing new. Checking `changeCount` and `has…`
    /// never triggers the iOS paste prompt; only reading the content can.
    /// Standard marker apps set on passwords and card numbers so clipboard managers skip them.
    static let concealedType = "org.nspasteboard.ConcealedType"

    static func isConcealed(_ pasteboard: UIPasteboard = .general) -> Bool {
        pasteboard.contains(pasteboardTypes: [concealedType])
    }

    @discardableResult
    static func captureIfChanged(_ pasteboard: UIPasteboard = .general) -> ClipboardItem? {
        let count = pasteboard.changeCount
        guard count != AppGroup.defaults.integer(forKey: changeCountKey) else { return nil }
        if isConcealed(pasteboard) {
            AppGroup.defaults.set(count, forKey: changeCountKey)
            return nil
        }
        var saved: ClipboardItem?
        if pasteboard.hasStrings || pasteboard.hasURLs {
            // Can come back nil if iOS refused the read (app not in the foreground, paste denied).
            guard let text = readText(pasteboard) else { return nil }
            if add(text) { saved = load().first }
        } else if pasteboard.hasImages {
            guard let image = readImage(pasteboard) else { return nil }
            add(image: image)
            saved = load().first
        }
        // Only mark this copy as handled once it was actually read, so a refused read is retried.
        // Read changeCount again in case materializing a Universal Clipboard item from Mac bumped it.
        AppGroup.defaults.set(pasteboard.changeCount, forKey: changeCountKey)
        return saved
    }

    /// Removes saved items: everything, or everything except pinned items.
    static func deleteAll(keepPinned: Bool) {
        save(keepPinned ? load().filter(\.pinned) : [])
    }

    /// Applies a "delete all" made in the other side (app or keyboard keep separate copies without an App Group).
    static func applyRemoteDeleteIfNeeded() {
        let requested = AppGroup.defaults.double(forKey: SettingKey.clipboardResetAt)
        let applied = UserDefaults.standard.double(forKey: "clipboardResetApplied")
        guard requested > applied else { return }
        deleteAll(keepPinned: AppGroup.defaults.bool(forKey: SettingKey.clipboardResetKeepsPinned))
        UserDefaults.standard.set(requested, forKey: "clipboardResetApplied")
    }

    /// Deletes here and asks the other side to do the same.
    static func deleteAllEverywhere(keepPinned: Bool) {
        deleteAll(keepPinned: keepPinned)
        let now = Date().timeIntervalSince1970
        UserDefaults.standard.set(now, forKey: "clipboardResetApplied")
        AppGroup.defaults.set(keepPinned, forKey: SettingKey.clipboardResetKeepsPinned)
        AppGroup.defaults.set(now, forKey: SettingKey.clipboardResetAt)
        SettingsSync.publish()
    }

    /// The copied text or link, with a single read: each read can show iOS's "pasted from…" notice.
    static func readText(_ pasteboard: UIPasteboard = .general) -> String? {
        if pasteboard.hasStrings { return pasteboard.string }
        if pasteboard.hasURLs { return pasteboard.url?.absoluteString }
        return nil
    }

    /// Call after Flux itself writes to the clipboard so that write isn't saved again.
    static func markCurrentPasteboardSeen(_ pasteboard: UIPasteboard = .general) {
        AppGroup.defaults.set(pasteboard.changeCount, forKey: changeCountKey)
    }

    private static var imagesURL: URL { AppGroup.containerURL.appendingPathComponent(imageFolder) }

    private static func removeOrphanImages(keeping files: Set<String>) {
        let fm = FileManager.default
        guard let existing = try? fm.contentsOfDirectory(atPath: imagesURL.path) else { return }
        for name in existing where !files.contains(name) {
            try? fm.removeItem(at: imagesURL.appendingPathComponent(name))
        }
    }
}

extension UIImage {
    /// `maxSide` is in pixels, whatever the image's or the screen's scale.
    func downscaled(maxSide: CGFloat) -> UIImage {
        let longest = max(size.width, size.height) * scale
        guard longest > maxSide else { return self }
        let ratio = maxSide / longest * scale
        let target = CGSize(width: (size.width * ratio).rounded(), height: (size.height * ratio).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
    }
}
