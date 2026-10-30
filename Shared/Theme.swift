import UIKit

enum ThemeID: String, CaseIterable, Identifiable {
    case system          // Matches Apple's system keyboard, follows light/dark
    case materialAuto    // Material-style, follows light/dark
    case materialLight
    case materialDark
    case ocean
    case forest
    case rose
    case sand
    case midnight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "iOS Native"
        case .materialAuto: return "Material (Auto)"
        case .materialLight: return "Material Light"
        case .materialDark: return "Material Dark"
        case .ocean: return "Ocean"
        case .forest: return "Forest"
        case .rose: return "Rose"
        case .sand: return "Sand"
        case .midnight: return "Midnight"
        }
    }
}

struct KeyboardTheme {
    var background: UIColor
    var key: UIColor
    var specialKey: UIColor
    var keyText: UIColor
    var specialKeyText: UIColor
    var keyShadow: UIColor
    var accent: UIColor          // Return key / highlights
    var accentText: UIColor
    var hintText: UIColor        // Long-press symbol hints
    var popup: UIColor
    var stripText: UIColor
    var isDark: Bool
    /// When true the keyboard is transparent so the native keyboard backdrop shows through.
    var usesSystemBackdrop: Bool
    /// Native-style keys use a 1pt bottom shadow; Material-style keys are flat.
    var nativeShape: Bool

    static func resolve(_ id: ThemeID, dark: Bool) -> KeyboardTheme {
        switch id {
        case .system: return dark ? nativeDark : nativeLight
        case .materialAuto: return dark ? materialDark : materialLight
        case .materialLight: return materialLight
        case .materialDark: return materialDark
        case .ocean: return tinted(bg: 0xDCEBF0, key: 0xF7FBFC, special: 0xB9D6DF, accent: 0x00677F)
        case .forest: return tinted(bg: 0xDDE7DA, key: 0xF6FAF4, special: 0xBCD0B7, accent: 0x386A20)
        case .rose: return tinted(bg: 0xF6DFE5, key: 0xFFF7F8, special: 0xE8BCC8, accent: 0xA2385B)
        case .sand: return tinted(bg: 0xEDE3D2, key: 0xFBF7EF, special: 0xD8C8AB, accent: 0x7D5800)
        case .midnight:
            return KeyboardTheme(background: .black, key: UIColor(hex: 0x1C1C1E), specialKey: UIColor(hex: 0x2C2C2E),
                                 keyText: .white, specialKeyText: .white, keyShadow: .clear,
                                 accent: UIColor(hex: 0x0A84FF), accentText: .white,
                                 hintText: UIColor(white: 1, alpha: 0.45), popup: UIColor(hex: 0x2C2C2E),
                                 stripText: .white, isDark: true, usesSystemBackdrop: false, nativeShape: false)
        }
    }

    static let nativeLight = KeyboardTheme(
        background: UIColor(hex: 0xD1D4D9), key: .white, specialKey: UIColor(hex: 0xACB1B9),
        keyText: .black, specialKeyText: .black, keyShadow: UIColor(hex: 0x898A8D),
        accent: .systemBlue, accentText: .white, hintText: UIColor(white: 0, alpha: 0.4),
        popup: .white, stripText: .black, isDark: false, usesSystemBackdrop: true, nativeShape: true)

    static let nativeDark = KeyboardTheme(
        background: UIColor(hex: 0x2B2B2D), key: UIColor(white: 1, alpha: 0.30), specialKey: UIColor(white: 1, alpha: 0.13),
        keyText: .white, specialKeyText: .white, keyShadow: UIColor(white: 0, alpha: 0.35),
        accent: .systemBlue, accentText: .white, hintText: UIColor(white: 1, alpha: 0.45),
        popup: UIColor(hex: 0x6B6B6B), stripText: .white, isDark: true, usesSystemBackdrop: true, nativeShape: true)

    static let materialLight = tinted(bg: 0xEEF1F8, key: 0xFFFFFF, special: 0xD9DFEE, accent: 0x3F63C9)

    static let materialDark = KeyboardTheme(
        background: UIColor(hex: 0x1F2024), key: UIColor(hex: 0x3B3D43), specialKey: UIColor(hex: 0x2C2E33),
        keyText: UIColor(hex: 0xE3E3E6), specialKeyText: UIColor(hex: 0xE3E3E6), keyShadow: .clear,
        accent: UIColor(hex: 0xA8C7FA), accentText: UIColor(hex: 0x062E6F), hintText: UIColor(white: 1, alpha: 0.45),
        popup: UIColor(hex: 0x45474D), stripText: UIColor(hex: 0xE3E3E6), isDark: true, usesSystemBackdrop: false, nativeShape: false)

    private static func tinted(bg: UInt32, key: UInt32, special: UInt32, accent: UInt32) -> KeyboardTheme {
        KeyboardTheme(background: UIColor(hex: bg), key: UIColor(hex: key), specialKey: UIColor(hex: special),
                      keyText: UIColor(hex: 0x1B1C1F), specialKeyText: UIColor(hex: 0x1B1C1F), keyShadow: .clear,
                      accent: UIColor(hex: accent), accentText: .white, hintText: UIColor(white: 0, alpha: 0.4),
                      popup: UIColor(hex: key), stripText: UIColor(hex: 0x1B1C1F), isDark: false,
                      usesSystemBackdrop: false, nativeShape: false)
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}
