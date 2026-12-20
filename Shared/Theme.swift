import UIKit

enum ThemeID: String, CaseIterable, Identifiable {
    case system          // Matches Apple's glass keyboard, follows light/dark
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
        case .system: return "iOS Glass"
        case .materialAuto: return "Material"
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
    var keyPressed: UIColor
    var specialKeyPressed: UIColor
    var keyText: UIColor
    var specialKeyText: UIColor
    var accent: UIColor          // Action return key, selections, toggles
    var accentText: UIColor
    var hintText: UIColor        // Long-press symbol hints
    var popup: UIColor
    var stripText: UIColor
    var isDark: Bool
    /// The iOS glass style: no background of our own, so the system glass shows through,
    /// iOS key labels ("123", "#+=") and a blank space bar.
    var isNative: Bool
    var cornerRadius: CGFloat

    static func resolve(_ id: ThemeID, dark: Bool) -> KeyboardTheme {
        switch id {
        case .system: return dark ? glassDark : glassLight
        case .materialAuto: return dark ? materialDark : materialLight
        case .materialLight: return materialLight
        case .materialDark: return materialDark
        case .ocean: return tinted(bg: 0xDCEBF0, key: 0xF7FBFC, special: 0xC3DCE4, accent: 0x00677F)
        case .forest: return tinted(bg: 0xDDE7DA, key: 0xF6FAF4, special: 0xC6D7C1, accent: 0x386A20)
        case .rose: return tinted(bg: 0xF6DFE5, key: 0xFFF7F8, special: 0xEDC7D1, accent: 0xA2385B)
        case .sand: return tinted(bg: 0xEDE3D2, key: 0xFBF7EF, special: 0xDDD0B6, accent: 0x7D5800)
        case .midnight:
            return KeyboardTheme(background: .black, key: UIColor(hex: 0x1C1C1E), specialKey: UIColor(hex: 0x2C2C2E),
                                 keyPressed: UIColor(hex: 0x3A3A3C), specialKeyPressed: UIColor(hex: 0x48484A),
                                 keyText: .white, specialKeyText: .white,
                                 accent: UIColor(hex: 0x0A84FF), accentText: .white,
                                 hintText: UIColor(white: 1, alpha: 0.4), popup: UIColor(hex: 0x2C2C2E),
                                 stripText: .white, isDark: true, isNative: false, cornerRadius: 10)
        }
    }

    /// The same theme with colors that follow the light/dark style of the view they're used in, so an open
    /// panel recolors itself (keeping its results, scroll position…) when that changes.
    static func adaptive(_ id: ThemeID, dark: Bool) -> KeyboardTheme {
        let light = resolve(id, dark: false), night = resolve(id, dark: true)
        guard light.isDark != night.isDark else { return light }
        var theme = dark ? night : light
        let colors: [WritableKeyPath<KeyboardTheme, UIColor>] = [
            \.background, \.key, \.specialKey, \.keyPressed, \.specialKeyPressed, \.keyText, \.specialKeyText,
            \.accent, \.accentText, \.hintText, \.popup, \.stripText,
        ]
        for color in colors {
            theme[keyPath: color] = UIColor { $0.userInterfaceStyle == .dark ? night[keyPath: color] : light[keyPath: color] }
        }
        return theme
    }

    // Measured from the iOS 26+ system keyboard: every key is the same color, no shadow.
    static let glassLight = KeyboardTheme(
        background: .clear, key: .white, specialKey: .white,
        keyPressed: UIColor(hex: 0xC9CCD3), specialKeyPressed: UIColor(hex: 0xC9CCD3),
        keyText: .black, specialKeyText: .black,
        accent: .systemBlue, accentText: .white, hintText: UIColor(white: 0, alpha: 0.32),
        popup: .white, stripText: UIColor(white: 0.1, alpha: 1), isDark: false, isNative: true, cornerRadius: 8.5)

    static let glassDark = KeyboardTheme(
        background: .clear, key: UIColor(hex: 0x464646), specialKey: UIColor(hex: 0x464646),
        keyPressed: UIColor(hex: 0x6E6E6E), specialKeyPressed: UIColor(hex: 0x6E6E6E),
        keyText: .white, specialKeyText: .white,
        accent: .systemBlue, accentText: .white, hintText: UIColor(white: 1, alpha: 0.38),
        popup: UIColor(hex: 0x5C5C5C), stripText: UIColor(white: 0.95, alpha: 1), isDark: true, isNative: true,
        cornerRadius: 8.5)

    static let materialLight = tinted(bg: 0xEEF1F8, key: 0xFFFFFF, special: 0xDCE2F0, accent: 0x3F63C9)

    static let materialDark = KeyboardTheme(
        background: UIColor(hex: 0x1F2024), key: UIColor(hex: 0x3B3D43), specialKey: UIColor(hex: 0x2C2E33),
        keyPressed: UIColor(hex: 0x55575E), specialKeyPressed: UIColor(hex: 0x45474D),
        keyText: UIColor(hex: 0xE3E3E6), specialKeyText: UIColor(hex: 0xE3E3E6),
        accent: UIColor(hex: 0xA8C7FA), accentText: UIColor(hex: 0x062E6F), hintText: UIColor(white: 1, alpha: 0.4),
        popup: UIColor(hex: 0x45474D), stripText: UIColor(hex: 0xE3E3E6), isDark: true, isNative: false, cornerRadius: 10)

    private static func tinted(bg: UInt32, key: UInt32, special: UInt32, accent: UInt32) -> KeyboardTheme {
        KeyboardTheme(background: UIColor(hex: bg), key: UIColor(hex: key), specialKey: UIColor(hex: special),
                      keyPressed: UIColor(hex: special), specialKeyPressed: UIColor(hex: special).adjustedBrightness(0.9),
                      keyText: UIColor(hex: 0x1B1C1F), specialKeyText: UIColor(hex: 0x1B1C1F),
                      accent: UIColor(hex: accent), accentText: .white, hintText: UIColor(white: 0, alpha: 0.38),
                      popup: UIColor(hex: key), stripText: UIColor(hex: 0x1B1C1F), isDark: false,
                      isNative: false, cornerRadius: 10)
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    func adjustedBrightness(_ factor: CGFloat) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        if getHue(&h, saturation: &s, brightness: &b, alpha: &a) {
            return UIColor(hue: h, saturation: s, brightness: min(max(b * factor, 0), 1), alpha: a)
        }
        var w: CGFloat = 0
        getWhite(&w, alpha: &a)
        return UIColor(white: min(max(w * factor, 0), 1), alpha: a)
    }
}
