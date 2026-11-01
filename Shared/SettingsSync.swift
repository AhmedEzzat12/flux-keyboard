import CryptoKit
import UIKit

/// Keeps settings and the personal dictionary in step between the app and the keyboard when the
/// App Group isn't available (free Apple developer accounts can't use App Groups).
///
/// Both sides publish a snapshot to a private named pasteboard, which iOS only shares between apps
/// signed by the same team. The newest snapshot wins. The keyboard needs Full Access to read it.
///
/// Reading the pasteboard is slow (a round trip to the pasteboard service), so each side remembers the
/// pasteboard's change count and a digest of what it last published or applied, and skips the reads
/// when neither has changed.
enum SettingsSync {
    private static let pasteboardName = UIPasteboard.Name("com.ahmedsalama.flux.sync")
    private static let type = "com.ahmedsalama.flux.settings"
    /// When this side last published or applied a snapshot.
    private static let localDateKey = "syncSnapshotDate"
    /// The sync pasteboard's change count when this side last read or wrote it.
    private static let seenChangeKey = "syncSeenChangeCount"
    /// Digest of the content this side last published or applied.
    private static let digestKey = "syncContentDigest"
    private static var applying = false

    /// True when the App Group works, in which case nothing needs syncing.
    static let appGroupWorks: Bool =
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id) != nil

    private static let pasteboard: UIPasteboard? = UIPasteboard(name: pasteboardName, create: true)

    private struct Content {
        var settings: [String: Any]
        var personal: Data?
        var autofill: Data?

        /// Stable across launches (sorted keys), so an unchanged setup always gives the same digest.
        var digest: String {
            var text = settings.keys.sorted().map { "\($0)=\(settings[$0]!)" }.joined(separator: "\n")
            text += "\npersonal:" + (personal?.base64EncodedString() ?? "-")
            text += "\nautofill:" + (autofill?.base64EncodedString() ?? "-")
            return SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
        }
    }

    private static func localContent() -> Content {
        let defaults = AppGroup.defaults
        var settings: [String: Any] = [:]
        for key in Array(KeyboardSettings.defaultValues.keys) + [SettingKey.fullAccessSeen, SettingKey.learnedResetAt,
                                                                  SettingKey.clipboardResetAt, SettingKey.clipboardResetKeepsPinned] {
            if let value = defaults.object(forKey: key) { settings[key] = value }
        }
        return Content(settings: settings,
                       personal: try? Data(contentsOf: SharedFile.url(SharedFile.personal)),
                       autofill: try? Data(contentsOf: SharedFile.url(AutoFillStore.file)))
    }

    /// Writes this side's settings and personal dictionary for the other side to pick up.
    static func publish() {
        guard !appGroupWorks, !applying, let pasteboard else { return }
        let defaults = AppGroup.defaults
        // Never overwrite a newer snapshot we haven't applied yet (e.g. right after launch).
        if pasteboard.changeCount != defaults.integer(forKey: seenChangeKey), pull() { return }
        let content = localContent()
        let digest = content.digest
        // Skip when nothing changed, so idle publishes don't bump the timestamp.
        guard digest != defaults.string(forKey: digestKey) else { return }
        let now = Date()
        var payload: [String: Any] = ["date": now, "settings": content.settings]
        if let personal = content.personal { payload["personal"] = personal }
        if let autofill = content.autofill { payload["autofill"] = autofill }
        guard let data = try? PropertyListSerialization.data(fromPropertyList: payload, format: .binary, options: 0) else { return }
        pasteboard.setData(data, forPasteboardType: type)
        defaults.set(now.timeIntervalSince1970, forKey: localDateKey)
        defaults.set(pasteboard.changeCount, forKey: seenChangeKey)
        defaults.set(digest, forKey: digestKey)
    }

    private static func remoteSnapshot() -> (date: Date, payload: [String: Any])? {
        guard let pasteboard, let data = pasteboard.data(forPasteboardType: type),
              let payload = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let date = payload["date"] as? Date else { return nil }
        return (date, payload)
    }

    /// Applies the other side's snapshot if it's newer than ours. Returns true if anything changed.
    @discardableResult
    static func pull() -> Bool {
        guard !appGroupWorks, let pasteboard else { return false }
        let defaults = AppGroup.defaults
        let count = pasteboard.changeCount
        // Nothing was written since we last looked: no need to read it again.
        guard count != defaults.integer(forKey: seenChangeKey) else { return false }
        defaults.set(count, forKey: seenChangeKey)
        guard let (date, payload) = remoteSnapshot(),
              date.timeIntervalSince1970 > defaults.double(forKey: localDateKey) + 0.001 else { return false }
        applying = true
        defer { applying = false }
        for (key, value) in payload["settings"] as? [String: Any] ?? [:] { defaults.set(value, forKey: key) }
        if let personal = payload["personal"] as? Data {
            try? personal.write(to: SharedFile.url(SharedFile.personal), options: .atomic)
        }
        if let autofill = payload["autofill"] as? Data {
            try? autofill.write(to: SharedFile.url(AutoFillStore.file), options: .atomic)
        }
        defaults.set(date.timeIntervalSince1970, forKey: localDateKey)
        // What we now hold is what the other side published; don't echo it back.
        defaults.set(localContent().digest, forKey: digestKey)
        return true
    }
}
