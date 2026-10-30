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
        var settings: [String: Any] = [:]
        for key in KeyboardSettings.defaultValues.keys {
            if let value = defaults.object(forKey: key) { settings[key] = value }
        }
        let now = Date()
        var payload: [String: Any] = ["date": now, "settings": settings]
        if let personal = try? Data(contentsOf: SharedFile.url(SharedFile.personal)) { payload["personal"] = personal }
        guard let data = try? PropertyListSerialization.data(fromPropertyList: payload, format: .binary, options: 0) else { return }
        pasteboard.setData(data, forPasteboardType: type)
        defaults.set(now.timeIntervalSince1970, forKey: localDateKey)
    }

    /// Applies the other side's snapshot if it's newer than ours. Returns true if anything changed.
    @discardableResult
    static func pull() -> Bool {
        guard !appGroupWorks, let pasteboard, let data = pasteboard.data(forPasteboardType: type),
              let payload = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let date = payload["date"] as? Date else { return false }
        let defaults = AppGroup.defaults
        guard date.timeIntervalSince1970 > defaults.double(forKey: localDateKey) + 0.001 else { return false }
        applying = true
        defer { applying = false }
        for (key, value) in payload["settings"] as? [String: Any] ?? [:] { defaults.set(value, forKey: key) }
        if let personal = payload["personal"] as? Data {
            try? personal.write(to: SharedFile.url(SharedFile.personal), options: .atomic)
        }
        defaults.set(date.timeIntervalSince1970, forKey: localDateKey)
        return true
    }
}
