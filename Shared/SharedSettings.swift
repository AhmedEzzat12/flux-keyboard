import UIKit

/// Settings shared between the container app and the keyboard extension
/// through an App Group. The keyboard can only read them when the user has
/// granted "Allow Full Access"; otherwise it falls back to defaults.
enum AppGroup {
    static let id = "group.com.zod.flux"

    static let defaults: UserDefaults = UserDefaults(suiteName: id) ?? .standard

    /// Shared container, or the target's own Application Support folder when
    /// the App Group is unavailable (e.g. keyboard without Full Access).
    static var containerURL: URL {
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) {
            return url
        }
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

enum SettingKey {
    static let theme = "theme"
    static let keyBorders = "keyBorders"
    static let numberRow = "numberRow"
    static let symbolHints = "symbolHints"
    static let keyPopup = "keyPopup"
    static let sound = "sound"
    static let haptics = "haptics"
    static let hapticStrength = "hapticStrength"
    static let longPressDelay = "longPressDelay"
    static let autoCapitalize = "autoCapitalize"
    static let autoCorrect = "autoCorrect"
    static let showSuggestions = "showSuggestions"
    static let nextWord = "nextWord"
    static let emojiSuggestions = "emojiSuggestions"
    static let doubleSpacePeriod = "doubleSpacePeriod"
    static let autoSpacePunctuation = "autoSpacePunctuation"
    static let glideTyping = "glideTyping"
    static let glideTrail = "glideTrail"
    static let deleteGesture = "deleteGesture"
    static let cursorGesture = "cursorGesture"
    static let layout = "layout"
    static let heightScale = "heightScale"
    /// Size of the letters and icons on the keys, relative to the default.
    static let keyTextScale = "keyTextScale"
    /// Width of each key inside its slot (1 = default gaps; larger = narrower gaps).
    static let keyWidthScale = "keyWidthScale"
    static let oneHanded = "oneHanded"
    static let learnWords = "learnWords"
    static let clipboard = "clipboard"
    static let incognito = "incognito"
    static let emojiKey = "emojiKey"
    static let blockOffensive = "blockOffensive"
    static let languages = "languages"
    static let arabicDigits = "arabicDigits"
    /// Written by the keyboard so the app can show whether Full Access is on.
    static let fullAccessSeen = "fullAccessSeen"
    /// Hours to keep unpinned clipboard items; 0 means keep until the item limit.
    static let clipboardRetention = "clipboardRetention"
    static let numberRowSize = "numberRowSize"
    static let animations = "animations"
    static let autofill = "autofill"
    /// Set while the app's AutoFill screen is frontmost, so the keyboard doesn't offer "Add your email ›" there.
    static let autofillEditorOpen = "autofillEditorOpen"
    /// Shows a Select all button in the keyboard's toolbar.
    static let selectAllShortcut = "selectAllShortcut"
    /// When the user last asked to delete learned words; the keyboard clears its own copy when it sees a newer one.
    static let learnedResetAt = "learnedResetAt"
    /// When the user last deleted all clipboard items, and whether pinned ones were kept.
    static let clipboardResetAt = "clipboardResetAt"
    static let clipboardResetKeepsPinned = "clipboardResetKeepsPinned"
}

/// Allowed key size adjustments (1 = default), shared by the app's sliders and the keyboard.
enum KeySize {
    static let heightRange: ClosedRange<Double> = 0.75...1.4
    static let textRange: ClosedRange<Double> = 0.8...1.35
    static let widthRange: ClosedRange<Double> = 0.8...1.15

    /// Horizontal gap on each side of a key cap. The touch area is always the full slot; only the
    /// drawn key gets wider or narrower.
    static func horizontalInset(slotWidth: CGFloat, widthScale: Double) -> CGFloat {
        let base: CGFloat = slotWidth < 30 ? 2.75 : 3.25
        let cap = (slotWidth - base * 2) * CGFloat(widthScale)
        return max(0.75, (slotWidth - cap) / 2)
    }
}

enum NumberRowSize: String, CaseIterable, Identifiable {
    case compact, medium, full
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var shortTitle: String { ["S", "M", "L"][Self.allCases.firstIndex(of: self)!] }
    /// Height relative to a letter row.
    var scale: CGFloat { [0.72, 0.86, 1.0][Self.allCases.firstIndex(of: self)!] }
}

enum KeyboardLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case arabic = "ar"
    var id: String { rawValue }
    var name: String { self == .english ? "English" : "العربية" }
    var englishName: String { self == .english ? "English" : "Arabic" }
    var shortCode: String { self == .english ? "EN" : "ع" }
    var isRTL: Bool { self == .arabic }
    var checkerLanguage: String { self == .english ? "en_US" : "ar" }
}

enum KeyboardLayoutID: String, CaseIterable, Identifiable {
    case qwerty, qwertz, azerty, dvorak, colemak
    var id: String { rawValue }
    var title: String {
        switch self {
        case .qwerty, .qwertz, .azerty: return rawValue.uppercased()
        case .dvorak: return "Dvorak"
        case .colemak: return "Colemak"
        }
    }
}

enum OneHandedMode: String, CaseIterable, Identifiable {
    case off, left, right
    var id: String { rawValue }
}

enum HapticStrength: Int, CaseIterable, Identifiable {
    case light, medium, rigid
    var id: Int { rawValue }
    var title: String { ["Light", "Medium", "Strong"][rawValue] }
}

/// Snapshot of all settings. The keyboard reads one of these each time it appears.
struct KeyboardSettings: Equatable {
    var themeID: String
    var keyBorders: Bool
    var numberRow: Bool
    var symbolHints: Bool
    var keyPopup: Bool
    var sound: Bool
    var haptics: Bool
    var hapticStrength: HapticStrength
    var longPressDelay: Double
    var autoCapitalize: Bool
    var autoCorrect: Bool
    var showSuggestions: Bool
    var nextWord: Bool
    var emojiSuggestions: Bool
    var doubleSpacePeriod: Bool
    var autoSpacePunctuation: Bool
    var glideTyping: Bool
    var glideTrail: Bool
    var deleteGesture: Bool
    var cursorGesture: Bool
    var layout: KeyboardLayoutID
    var heightScale: Double
    var keyTextScale: Double
    var keyWidthScale: Double
    var oneHanded: OneHandedMode
    var learnWords: Bool
    var clipboard: Bool
    var incognito: Bool
    var emojiKey: Bool
    var blockOffensive: Bool
    var languages: [KeyboardLanguage]
    var arabicDigits: Bool
    var numberRowSize: NumberRowSize
    var animations: Bool
    var autofill: Bool
    var selectAllShortcut: Bool

    static let defaultValues: [String: Any] = [
        SettingKey.theme: ThemeID.system.rawValue,
        SettingKey.keyBorders: true,
        SettingKey.numberRow: false,
        SettingKey.symbolHints: true,
        SettingKey.keyPopup: true,
        SettingKey.sound: false,
        SettingKey.haptics: true,
        SettingKey.hapticStrength: HapticStrength.light.rawValue,
        SettingKey.longPressDelay: 0.3,
        SettingKey.autoCapitalize: true,
        SettingKey.autoCorrect: true,
        SettingKey.showSuggestions: true,
        SettingKey.nextWord: true,
        SettingKey.emojiSuggestions: true,
        SettingKey.doubleSpacePeriod: true,
        SettingKey.autoSpacePunctuation: false,
        SettingKey.glideTyping: true,
        SettingKey.glideTrail: true,
        SettingKey.deleteGesture: true,
        SettingKey.cursorGesture: true,
        SettingKey.layout: KeyboardLayoutID.qwerty.rawValue,
        SettingKey.heightScale: 1.0,
        SettingKey.keyTextScale: 1.0,
        SettingKey.keyWidthScale: 1.0,
        SettingKey.oneHanded: OneHandedMode.off.rawValue,
        SettingKey.learnWords: true,
        SettingKey.clipboard: true,
        SettingKey.incognito: false,
        SettingKey.emojiKey: true,
        SettingKey.blockOffensive: true,
        SettingKey.languages: "en,ar",
        SettingKey.arabicDigits: true,
        SettingKey.clipboardRetention: 168,
        SettingKey.numberRowSize: NumberRowSize.compact.rawValue,
        SettingKey.animations: false,
        SettingKey.autofill: true,
        SettingKey.selectAllShortcut: true,
    ]

    static func registerDefaults() {
        AppGroup.defaults.register(defaults: defaultValues)
    }

    static func load() -> KeyboardSettings {
        registerDefaults()
        let d = AppGroup.defaults
        return KeyboardSettings(
            themeID: d.string(forKey: SettingKey.theme) ?? ThemeID.system.rawValue,
            keyBorders: d.bool(forKey: SettingKey.keyBorders),
            numberRow: d.bool(forKey: SettingKey.numberRow),
            symbolHints: d.bool(forKey: SettingKey.symbolHints),
            keyPopup: d.bool(forKey: SettingKey.keyPopup),
            sound: d.bool(forKey: SettingKey.sound),
            haptics: d.bool(forKey: SettingKey.haptics),
            hapticStrength: HapticStrength(rawValue: d.integer(forKey: SettingKey.hapticStrength)) ?? .light,
            longPressDelay: d.double(forKey: SettingKey.longPressDelay),
            autoCapitalize: d.bool(forKey: SettingKey.autoCapitalize),
            autoCorrect: d.bool(forKey: SettingKey.autoCorrect),
            showSuggestions: d.bool(forKey: SettingKey.showSuggestions),
            nextWord: d.bool(forKey: SettingKey.nextWord),
            emojiSuggestions: d.bool(forKey: SettingKey.emojiSuggestions),
            doubleSpacePeriod: d.bool(forKey: SettingKey.doubleSpacePeriod),
            autoSpacePunctuation: d.bool(forKey: SettingKey.autoSpacePunctuation),
            glideTyping: d.bool(forKey: SettingKey.glideTyping),
            glideTrail: d.bool(forKey: SettingKey.glideTrail),
            deleteGesture: d.bool(forKey: SettingKey.deleteGesture),
            cursorGesture: d.bool(forKey: SettingKey.cursorGesture),
            layout: KeyboardLayoutID(rawValue: d.string(forKey: SettingKey.layout) ?? "") ?? .qwerty,
            heightScale: min(max(d.double(forKey: SettingKey.heightScale), KeySize.heightRange.lowerBound),
                             KeySize.heightRange.upperBound),
            keyTextScale: min(max(d.double(forKey: SettingKey.keyTextScale), KeySize.textRange.lowerBound),
                              KeySize.textRange.upperBound),
            keyWidthScale: min(max(d.double(forKey: SettingKey.keyWidthScale), KeySize.widthRange.lowerBound),
                               KeySize.widthRange.upperBound),
            oneHanded: OneHandedMode(rawValue: d.string(forKey: SettingKey.oneHanded) ?? "") ?? .off,
            learnWords: d.bool(forKey: SettingKey.learnWords),
            clipboard: d.bool(forKey: SettingKey.clipboard),
            incognito: d.bool(forKey: SettingKey.incognito),
            emojiKey: d.bool(forKey: SettingKey.emojiKey),
            blockOffensive: d.bool(forKey: SettingKey.blockOffensive),
            languages: Self.parseLanguages(d.string(forKey: SettingKey.languages)),
            arabicDigits: d.bool(forKey: SettingKey.arabicDigits),
            numberRowSize: NumberRowSize(rawValue: d.string(forKey: SettingKey.numberRowSize) ?? "") ?? .compact,
            animations: d.bool(forKey: SettingKey.animations),
            autofill: d.bool(forKey: SettingKey.autofill),
            selectAllShortcut: d.bool(forKey: SettingKey.selectAllShortcut)
        )
    }

    static func parseLanguages(_ raw: String?) -> [KeyboardLanguage] {
        let list = (raw ?? "en").split(separator: ",").compactMap { KeyboardLanguage(rawValue: String($0)) }
        return list.isEmpty ? [.english] : list
    }

    static func set(_ value: Any?, for key: String) {
        AppGroup.defaults.set(value, forKey: key)
        SettingsSync.publish()
    }
}
