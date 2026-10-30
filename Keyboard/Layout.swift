import UIKit

enum KeyboardPage: Equatable {
    case letters, symbols, moreSymbols, numberPad, phonePad
}

enum ShiftState {
    case off, on, locked
    var isUpper: Bool { self != .off }
}

enum KeyKind: Equatable {
    case character(String)      // Letters, digits, punctuation
    case text(String)           // Multi-character output such as ".com"
    case shift
    case delete
    case space
    case returnKey
    case page(KeyboardPage)     // ?123, ABC, =\<
    case emoji
    case globe
}

struct Key {
    var kind: KeyKind
    /// Width in key units: a standard letter key is 1.
    var width: CGFloat = 1
    var label: String? = nil
    var symbol: String? = nil   // SF Symbol name
    var hint: String? = nil     // Small symbol shown top-right; first long-press option
    var alternates: [String] = []
    var isSpecial: Bool = false
    var isAccent: Bool = false  // Drawn with the accent color (return key)

    var isLetter: Bool {
        if case .character(let c) = kind, c.count == 1, c.first!.isLetter { return true }
        return false
    }

    var character: String? {
        if case .character(let c) = kind { return c }
        return nil
    }

    /// Long-press options: the symbol hint first (Gboard behaviour), then accents.
    var longPressOptions: [String] {
        var options = alternates
        if let hint, !options.contains(hint) { options.insert(hint, at: 0) }
        return options
    }
}

/// Everything the layout builder needs to know about the current text field.
struct LayoutContext {
    var page: KeyboardPage
    var shift: ShiftState
    var layout: KeyboardLayoutID
    var settings: KeyboardSettings
    var keyboardType: UIKeyboardType
    var returnKeyType: UIReturnKeyType
    var needsGlobe: Bool
    var hasText: Bool
}

enum LayoutBuilder {
    static let accents: [String: [String]] = [
        "a": ["à", "á", "â", "ä", "æ", "ã", "å", "ā"],
        "c": ["ç", "ć", "č"],
        "e": ["è", "é", "ê", "ë", "ē", "ė", "ę"],
        "i": ["î", "ï", "í", "ī", "į", "ì"],
        "l": ["ł"],
        "n": ["ñ", "ń"],
        "o": ["ô", "ö", "ò", "ó", "œ", "ø", "ō", "õ"],
        "s": ["ß", "ś", "š"],
        "u": ["û", "ü", "ù", "ú", "ū"],
        "y": ["ÿ"],
        "z": ["ž", "ź", "ż"],
        "d": ["ð"],
        "t": ["þ"],
        "g": ["ğ"],
    ]

    static let symbolAlternates: [String: [String]] = [
        "1": ["¹", "½", "⅓", "¼", "⅛"], "2": ["²", "⅔"], "3": ["³", "¾", "⅜"], "4": ["⁴"], "5": ["⅝"],
        "7": ["⅞"], "0": ["ⁿ", "∅"],
        "$": ["¢", "£", "€", "¥", "₹", "₩", "₽", "₺"],
        "-": ["–", "—", "_", "·"], "_": ["–", "—"],
        "(": ["<", "[", "{"], ")": [">", "]", "}"],
        "!": ["¡"], "?": ["¿", "‽"],
        "\"": ["“", "”", "„", "«", "»"], "'": ["‘", "’", "‚", "‹", "›", "`"],
        "%": ["‰", "℅"], "&": ["§"], "*": ["†", "‡", "★"], "+": ["±"],
        "=": ["≠", "≈", "∞"], "/": ["\\", "÷"], "#": ["№"], "@": [], ".": ["…"],
        "<": ["≤", "«", "‹"], ">": ["≥", "»", "›"],
    ]

    static let periodOptions = [",", "?", "!", "'", "\"", ":", ";", "-", "(", ")", "/", "@", "#", "&", "%", "+", "…"]

    // Gboard-style long-press symbol hints, by row position.
    static let hintRows: [[String]] = [
        ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"],
        ["@", "#", "$", "_", "&", "-", "+", "(", ")", "/"],
        ["*", "\"", "'", ":", ";", "!", "?", "~", "|"],
    ]

    static func letterRows(_ layout: KeyboardLayoutID) -> [String] {
        switch layout {
        case .qwerty: return ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
        case .qwertz: return ["qwertzuiop", "asdfghjkl", "yxcvbnm"]
        case .azerty: return ["azertyuiop", "qsdfghjklm", "wxcvbn'"]
        case .dvorak: return ["pyfgcrl", "aoeuidhtns", "qjkxbmwvz"]
        case .colemak: return ["qwfpgjluy", "arstdhneio", "zxcvbkm"]
        }
    }

    static func build(_ ctx: LayoutContext) -> [[Key]] {
        switch ctx.page {
        case .letters: return letters(ctx)
        case .symbols: return symbols(ctx)
        case .moreSymbols: return moreSymbols(ctx)
        case .numberPad: return numberPad(ctx, phone: false)
        case .phonePad: return numberPad(ctx, phone: true)
        }
    }

    // MARK: Letters

    private static func letters(_ ctx: LayoutContext) -> [[Key]] {
        var rows: [[Key]] = []
        let showHints = ctx.settings.symbolHints
        let letterRows = letterRows(ctx.layout)

        if ctx.settings.numberRow {
            rows.append("1234567890".map { ch in
                let s = String(ch)
                return Key(kind: .character(s), alternates: symbolAlternates[s] ?? [])
            })
        }

        for (r, row) in letterRows.enumerated() {
            var keys: [Key] = row.enumerated().map { (c, ch) in
                let base = String(ch)
                let output = ctx.shift.isUpper ? base.uppercased() : base
                var hint: String? = nil
                if showHints, r < hintRows.count, c < hintRows[r].count {
                    // With the number row visible the digit hints are redundant.
                    if !(r == 0 && ctx.settings.numberRow) { hint = hintRows[r][c] }
                }
                let alts = (accents[base] ?? []).map { ctx.shift.isUpper ? $0.uppercased() : $0 }
                return Key(kind: .character(output), hint: hint, alternates: alts)
            }
            if r == letterRows.count - 1 {
                let symbol: String
                switch ctx.shift {
                case .off: symbol = "shift"
                case .on: symbol = "shift.fill"
                case .locked: symbol = "capslock.fill"
                }
                let sideWidth: CGFloat = max(1.25, (10 - CGFloat(keys.count)) / 2)
                keys.insert(Key(kind: .shift, width: sideWidth, symbol: symbol, isSpecial: true), at: 0)
                keys.append(Key(kind: .delete, width: sideWidth, symbol: "delete.left", isSpecial: true))
            }
            rows.append(keys)
        }
        rows.append(bottomRow(ctx, pageKey: Key(kind: .page(.symbols), width: 1.5, label: "?123", isSpecial: true)))
        return rows
    }

    // MARK: Symbols

    private static func symbols(_ ctx: LayoutContext) -> [[Key]] {
        let r1 = "1234567890".map { char($0) }
        let r2 = ["@", "#", "$", "_", "&", "-", "+", "(", ")", "/"].map { char($0) }
        var r3 = ["*", "\"", "'", ":", ";", "!", "?"].map { char($0) }
        r3.insert(Key(kind: .page(.moreSymbols), width: 1.5, label: "=\\<", isSpecial: true), at: 0)
        r3.append(Key(kind: .delete, width: 1.5, symbol: "delete.left", isSpecial: true))
        return [r1, r2, r3, bottomRow(ctx, pageKey: Key(kind: .page(.letters), width: 1.5, label: "ABC", isSpecial: true))]
    }

    private static func moreSymbols(_ ctx: LayoutContext) -> [[Key]] {
        let r1 = ["~", "`", "|", "•", "√", "π", "÷", "×", "¶", "∆"].map { char($0) }
        let r2 = ["£", "¢", "€", "¥", "^", "°", "=", "{", "}", "\\"].map { char($0) }
        var r3 = ["%", "©", "®", "™", "✓", "[", "]"].map { char($0) }
        r3.insert(Key(kind: .page(.symbols), width: 1.5, label: "?123", isSpecial: true), at: 0)
        r3.append(Key(kind: .delete, width: 1.5, symbol: "delete.left", isSpecial: true))
        return [r1, r2, r3, bottomRow(ctx, pageKey: Key(kind: .page(.letters), width: 1.5, label: "ABC", isSpecial: true))]
    }

    private static func char(_ s: String) -> Key {
        Key(kind: .character(s), alternates: symbolAlternates[s] ?? [])
    }

    private static func char(_ c: Character) -> Key { char(String(c)) }

    // MARK: Number pads

    private static func numberPad(_ ctx: LayoutContext, phone: Bool) -> [[Key]] {
        func digit(_ d: String, _ sub: String = "") -> Key {
            Key(kind: .character(d), width: 2.5, hint: sub.isEmpty ? nil : sub)
        }
        let side: Key = phone
            ? Key(kind: .character("+"), width: 2.5, alternates: ["*", "#", "(", ")", "-", "/", ",", ";"], isSpecial: true)
            : Key(kind: .character("-"), width: 2.5, alternates: [",", "+", "/", "*", "(", ")"], isSpecial: true)
        let r1 = [digit("1"), digit("2", phone ? "ABC" : ""), digit("3", phone ? "DEF" : ""), side]
        let r2 = [digit("4", phone ? "GHI" : ""), digit("5", phone ? "JKL" : ""), digit("6", phone ? "MNO" : ""),
                  Key(kind: .space, width: 2.5, symbol: "space", isSpecial: true)]
        let r3 = [digit("7", phone ? "PQRS" : ""), digit("8", phone ? "TUV" : ""), digit("9", phone ? "WXYZ" : ""),
                  Key(kind: .delete, width: 2.5, symbol: "delete.left", isSpecial: true)]
        let left = Key(kind: .page(.symbols), width: 2.5, label: "!?#", isSpecial: true)
        let decimal = Key(kind: .character(phone ? "*" : "."), width: 2.5, alternates: phone ? ["#", ","] : [","])
        let r4 = [left, Key(kind: .character("0"), width: 2.5, alternates: phone ? ["+"] : []), decimal, returnKey(ctx, width: 2.5)]
        return [r1, r2, r3, r4]
    }

    // MARK: Bottom row

    private static func bottomRow(_ ctx: LayoutContext, pageKey: Key) -> [Key] {
        var row: [Key] = [pageKey]
        var used: CGFloat = pageKey.width

        if ctx.needsGlobe {
            row.append(Key(kind: .globe, symbol: "globe", isSpecial: true)); used += 1
        }
        if ctx.settings.emojiKey && ctx.page == .letters {
            row.append(Key(kind: .emoji, symbol: "face.smiling", isSpecial: true)); used += 1
        }

        let isEmail = ctx.keyboardType == .emailAddress
        let isURL = ctx.keyboardType == .URL
        var trailing: [Key] = []
        if isEmail {
            row.append(Key(kind: .character("@"), isSpecial: true)); used += 1
            trailing.append(Key(kind: .character("."), alternates: [".com", ".net", ".org", "-", "_"], isSpecial: true))
        } else if isURL {
            row.append(Key(kind: .character("/"), isSpecial: true)); used += 1
            trailing.append(Key(kind: .text(".com"), width: 1.5, label: ".com",
                                alternates: [".org", ".net", ".edu", ".io", ".co", ".app", ".dev"], isSpecial: true))
            trailing.append(Key(kind: .character("."), isSpecial: true))
        } else {
            row.append(Key(kind: .character(","), isSpecial: true)); used += 1
            trailing.append(Key(kind: .character("."), alternates: periodOptions, isSpecial: true))
        }
        let ret = returnKey(ctx, width: 1.5)
        let trailingWidth = trailing.reduce(0) { $0 + $1.width } + ret.width
        let spaceWidth = max(2.5, 10 - used - trailingWidth)
        let spaceLabel = ctx.settings.themeID == ThemeID.system.rawValue ? "space" : "English"
        row.append(Key(kind: .space, width: spaceWidth, label: spaceLabel))
        row.append(contentsOf: trailing)
        row.append(ret)
        return row
    }

    static func returnKey(_ ctx: LayoutContext, width: CGFloat) -> Key {
        var key = Key(kind: .returnKey, width: width, isSpecial: true)
        switch ctx.returnKeyType {
        case .go: key.label = "go"
        case .google, .search, .yahoo: key.symbol = "magnifyingglass"
        case .send: key.symbol = "arrow.up"
        case .done: key.label = "done"
        case .next: key.label = "next"
        case .join: key.label = "join"
        case .route: key.label = "route"
        case .continue: key.label = "continue"
        case .emergencyCall: key.label = "SOS"
        default: key.symbol = "return.left"
        }
        // Native iOS highlights action return keys; Material themes always do.
        let isAction = ctx.returnKeyType != .default
        key.isAccent = isAction || !ctx.settings.themeID.hasPrefix("system")
        return key
    }
}
