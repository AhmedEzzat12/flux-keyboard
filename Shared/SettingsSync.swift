import UIKit

/// Keeps settings and the personal dictionary in step between the app and the keyboard when the
/// App Group isn't available (free Apple developer accounts can't use App Groups).
///
/// Both sides publish a snapshot to a private named pasteboard, which iOS only shares between apps
/// signed by the same team. The newest snapshot wins. The keyboard needs Full Access to read it.
enum SettingsSync {
    private static let pasteboardName = UIPasteboard.Name("com.ahmedsalama.flux.sync")
    private static let type = "com.ahmedsalama.flux.settings"
    /// When this side last published or applied a snapshot.
    private static let localDateKey = "syncSnapshotDate"
    private static var applying = false

    /// True when the App Group works, in which case nothing needs syncing.
    static let appGroupWorks: Bool =
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id) != nil

    private static var pasteboard: UIPasteboard? { UIPasteboard(name: pasteboardName, create: true) }

    /// Writes this side's settings and personal dictionary for the other side to pick up.
    static func publish() {
        guard !appGroupWorks, !applying, let pasteboard else { return }
        let defaults = AppGroup.defaults
        // Never overwrite a newer snapshot we haven't applied yet (e.g. right after launch).
        if let remote = remoteSnapshot(), remote.date.timeIntervalSince1970 > defaults.double(forKey: localDateKey) + 0.001 {
            pull()
            return
        }
        var settings: [String: Any] = [:]
        for key in Array(KeyboardSettings.defaultValues.keys) + [SettingKey.fullAccessSeen] {
            if let value = defaults.object(forKey: key) { settings[key] = value }
        }
        let personal = try? Data(contentsOf: SharedFile.url(SharedFile.personal))
        let autofill = try? Data(contentsOf: SharedFile.url(AutoFillStore.file))
        // Skip when nothing changed, so idle publishes don't bump the timestamp.
        if let remote = remoteSnapshot(), NSDictionary(dictionary: remote.payload["settings"] as? [String: Any] ?? [:])
            .isEqual(to: settings), remote.payload["personal"] as? Data == personal,
           remote.payload["autofill"] as? Data == autofill {
            return
        }
        let now = Date()
        var payload: [String: Any] = ["date": now, "settings": settings]
        if let personal { payload["personal"] = personal }
        if let autofill { payload["autofill"] = autofill }
        guard let data = try? PropertyListSerialization.data(fromPropertyList: payload, format: .binary, options: 0) else { return }
        pasteboard.setData(data, forPasteboardType: type)
        defaults.set(now.timeIntervalSince1970, forKey: localDateKey)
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
        guard !appGroupWorks, let (date, payload) = remoteSnapshot() else { return false }
        let defaults = AppGroup.defaults
        guard date.timeIntervalSince1970 > defaults.double(forKey: localDateKey) + 0.001 else { return false }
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
        return true
    }
}
