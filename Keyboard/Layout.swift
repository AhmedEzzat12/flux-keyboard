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
    case page(KeyboardPage)     // 123, ABC, #+=
    case emoji
    case globe                  // System input-mode switcher (home-button iPhones)
    case language               // Switches between Flux's own languages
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
    var isAccent: Bool = false  // Drawn with the accent color (action return key)
    var isDimmed: Bool = false  // Grayed out: return in an empty field that needs text first
    /// Show the alternates popup as soon as the key is touched (tashkeel key).
    var instantAlternates = false
    /// Small caption in the corner of the space bar ("EN", "ع").
    var caption: String? = nil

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
    var language: KeyboardLanguage
    var settings: KeyboardSettings
    var theme: KeyboardTheme
    var keyboardType: UIKeyboardType
    var returnKeyType: UIReturnKeyType
    var needsGlobe: Bool
    var returnDisabled = false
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

    static let arabicAlternates: [String: [String]] = [
        "ا": ["أ", "إ", "آ", "ٱ", "ء"],
        "ي": ["ئ", "ى"],
        "ى": ["ي", "ئ"],
        "و": ["ؤ"],
        "ه": ["ة"],
        "ة": ["ه"],
        "ء": ["أ", "إ", "ؤ", "ئ"],
        "ل": ["لا", "لأ", "لإ", "لآ"],
        "ك": ["گ"],
        "ج": ["چ"],
        "ف": ["ڤ"],
        "ب": ["پ"],
    ]

    /// Harakat offered by the tashkeel key, plus tatweel.
    static let tashkeel = ["\u{064E}", "\u{064B}", "\u{064F}", "\u{064C}", "\u{0650}", "\u{064D}", "\u{0651}", "\u{0652}", "ـ"]

    static let symbolAlternates: [String: [String]] = [
        "1": ["¹", "½", "⅓", "¼", "⅛"], "2": ["²", "⅔"], "3": ["³", "¾", "⅜"], "4": ["⁴"], "5": ["⅝"],
        "7": ["⅞"], "0": ["ⁿ", "∅"],
        "$": ["¢", "£", "€", "¥", "₹", "₩", "₽", "₺", "ج.م"],
        "-": ["–", "—", "_", "·"], "_": ["–", "—"],
        "(": ["<", "[", "{"], ")": [">", "]", "}"],
        "!": ["¡"], "?": ["¿", "‽", "؟"], "؟": ["?"],
        "\"": ["“", "”", "„", "«", "»"], "'": ["‘", "’", "‚", "‹", "›", "`"],
        "%": ["‰", "٪"], "&": ["§"], "*": ["†", "‡", "★"], "+": ["±"],
        "=": ["≠", "≈", "∞"], "/": ["\\", "÷"], "#": ["№"], ".": ["…"],
        "<": ["≤", "«", "‹"], ">": ["≥", "»", "›"], "،": [","], "؛": [";"],
    ]

    static let periodOptions = [",", "?", "!", "'", "\"", ":", ";", "-", "(", ")", "/", "@", "#", "&", "%", "+", "…"]
    static let arabicPeriodOptions = ["،", "؟", "!", "؛", ":", "\"", "-", "(", ")", "…", ",", "?"]

    // Gboard-style long-press symbol hints, by row position.
    static let hintRows: [[String]] = [
        ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"],
        ["@", "#", "$", "_", "&", "-", "+", "(", ")", "/"],
        ["*", "\"", "'", ":", ";", "!", "?", "~", "|"],
    ]

    static let westernDigits = Array("1234567890").map(String.init)
    static let arabicDigits = Array("١٢٣٤٥٦٧٨٩٠").map(String.init)

    static func letterRows(_ layout: KeyboardLayoutID, language: KeyboardLanguage) -> [String] {
        if language == .arabic {
            // Apple's Arabic layout.
            return ["ضصثقفغعهخحج", "شسيبلاتنمكة", "ءظطذدزروى"]
        }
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

    private static func digits(_ ctx: LayoutContext) -> [String] {
        ctx.language == .arabic && ctx.settings.arabicDigits ? arabicDigits : westernDigits
    }

    private static func deleteKey(_ ctx: LayoutContext, width: CGFloat) -> Key {
        Key(kind: .delete, width: width, symbol: ctx.language.isRTL ? "delete.right" : "delete.left", isSpecial: true)
    }

    // MARK: Letters

    private static func letters(_ ctx: LayoutContext) -> [[Key]] {
        var rows: [[Key]] = []
        let arabic = ctx.language == .arabic
        let showHints = ctx.settings.symbolHints
        let letterRows = letterRows(ctx.layout, language: ctx.language)
        let digitList = digits(ctx)

        if ctx.settings.numberRow {
            rows.append(digitList.enumerated().map { i, d in
                Key(kind: .character(d), alternates: [westernDigits[i] == d ? arabicDigits[i] : westernDigits[i]]
                    + (symbolAlternates[westernDigits[i]] ?? []))
            })
        }

        for (r, row) in letterRows.enumerated() {
            var keys: [Key] = row.enumerated().map { (c, ch) in
                let base = String(ch)
                if arabic {
                    var hint: String? = nil
                    if showHints, r == 0, c < 10, !ctx.settings.numberRow { hint = digitList[c] }
                    return Key(kind: .character(base), hint: hint, alternates: arabicAlternates[base] ?? [])
                }
                let output = ctx.shift.isUpper ? base.uppercased() : base
                var hint: String? = nil
                if showHints, r < hintRows.count, c < hintRows[r].count, !(r == 0 && ctx.settings.numberRow) {
                    hint = r == 0 ? digitList[c] : hintRows[r][c]
                }
                let alts = (accents[base] ?? []).map { ctx.shift.isUpper ? $0.uppercased() : $0 }
                return Key(kind: .character(output), hint: hint, alternates: alts)
            }
            if r == letterRows.count - 1 {
                if arabic {
                    // No shift in Arabic: the last row gets a wide delete key, like iOS.
                    keys.append(deleteKey(ctx, width: max(1.5, 11 - CGFloat(keys.count))))
                } else {
                    let symbol: String
                    switch ctx.shift {
                    case .off: symbol = "shift"
                    case .on: symbol = "shift.fill"
                    case .locked: symbol = "capslock.fill"
                    }
                    let sideWidth: CGFloat = max(1.25, (10 - CGFloat(keys.count)) / 2)
                    keys.insert(Key(kind: .shift, width: sideWidth, symbol: symbol, isSpecial: true), at: 0)
                    keys.append(deleteKey(ctx, width: sideWidth))
                }
            }
            rows.append(keys)
        }
        rows.append(bottomRow(ctx, pageKey: Key(kind: .page(.symbols), width: 1.5,
                                                label: numbersLabel(ctx), isSpecial: true)))
        return rows
    }

    private static func numbersLabel(_ ctx: LayoutContext) -> String {
        if ctx.language == .arabic && ctx.settings.arabicDigits { return "١٢٣" }
        return ctx.theme.isNative ? "123" : "?123"
    }

    private static func lettersLabel(_ ctx: LayoutContext) -> String {
        ctx.language == .arabic ? "أبج" : "ABC"
    }

    // MARK: Symbols

    private static func symbols(_ ctx: LayoutContext) -> [[Key]] {
        let r1 = digits(ctx).enumerated().map { i, d in
            Key(kind: .character(d), alternates: [d == westernDigits[i] ? arabicDigits[i] : westernDigits[i]]
                + (symbolAlternates[westernDigits[i]] ?? []))
        }
        let arabic = ctx.language == .arabic
        let r2Chars = arabic ? ["-", "/", ":", "؛", "(", ")", "$", "&", "@", "\""]
                             : ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""]
        let r2 = r2Chars.map { char($0) }
        let r3Chars = arabic ? [".", "،", "؟", "!", "'"] : [".", ",", "?", "!", "'"]
        var r3 = r3Chars.map { char($0) }
        let moreLabel = ctx.theme.isNative ? "#+=" : "=\\<"
        r3.insert(Key(kind: .page(.moreSymbols), width: 1.5, label: moreLabel, isSpecial: true), at: 0)
        r3.append(deleteKey(ctx, width: 1.5))
        // Wider punctuation keys, like iOS.
        for i in 1...5 { r3[i].width = 1.4 }
        return [r1, r2, r3, bottomRow(ctx, pageKey: Key(kind: .page(.letters), width: 1.5,
                                                        label: lettersLabel(ctx), isSpecial: true))]
    }

    private static func moreSymbols(_ ctx: LayoutContext) -> [[Key]] {
        let r1 = ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="].map { char($0) }
        let r2 = ["_", "\\", "|", "~", "<", ">", "€", "£", "¥", "•"].map { char($0) }
        var r3 = [".", ctx.language == .arabic ? "،" : ",", ctx.language == .arabic ? "؟" : "?", "!", "'"].map { char($0) }
        r3.insert(Key(kind: .page(.symbols), width: 1.5, label: numbersLabel(ctx), isSpecial: true), at: 0)
        r3.append(deleteKey(ctx, width: 1.5))
        for i in 1...5 { r3[i].width = 1.4 }
        return [r1, r2, r3, bottomRow(ctx, pageKey: Key(kind: .page(.letters), width: 1.5,
                                                        label: lettersLabel(ctx), isSpecial: true))]
    }

    private static func char(_ s: String) -> Key {
        Key(kind: .character(s), alternates: symbolAlternates[s] ?? [])
    }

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
                  deleteKey(ctx, width: 2.5)]
        let left = Key(kind: .page(.symbols), width: 2.5, label: "!#?", isSpecial: true)
        let decimal = Key(kind: .character(phone ? "*" : "."), width: 2.5, alternates: phone ? ["#", ","] : [","])
        let r4 = [left, Key(kind: .character("0"), width: 2.5, alternates: phone ? ["+"] : []), decimal,
                  returnKey(ctx, width: 2.5)]
        return [r1, r2, r3, r4]
    }

    // MARK: Bottom row

    private static func bottomRow(_ ctx: LayoutContext, pageKey: Key) -> [Key] {
        var row: [Key] = [pageKey]
        var used: CGFloat = pageKey.width
        let multiLanguage = ctx.settings.languages.count > 1
        let arabic = ctx.language == .arabic

        if ctx.needsGlobe {
            row.append(Key(kind: .globe, symbol: "globe", isSpecial: true)); used += 1
        }
        if multiLanguage {
            // Shows the language it switches to; the system globe below the keyboard is a different control.
            let others = ctx.settings.languages.filter { $0 != ctx.language }
            row.append(Key(kind: .language, label: others.first?.shortCode ?? "", isSpecial: true)); used += 1
        }
        // Same keys on every page, so the space bar doesn't jump when switching to symbols.
        if ctx.settings.emojiKey {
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
        } else if ctx.page != .letters {
            // The symbol pages already have period and comma keys in the row above.
        } else if arabic {
            trailing.append(Key(kind: .character("."), alternates: arabicPeriodOptions, isSpecial: true))
            trailing.append(Key(kind: .character("\u{064E}"), label: "◌\u{064E}", alternates: tashkeel,
                                isSpecial: true, instantAlternates: true))
        } else if !ctx.theme.isNative {
            // Gboard places the comma beside the space bar; iOS keeps it on the symbols page.
            row.append(Key(kind: .character(","), isSpecial: true)); used += 1
            trailing.append(Key(kind: .character("."), alternates: periodOptions, isSpecial: true))
        } else {
            trailing.append(Key(kind: .character("."), alternates: periodOptions, isSpecial: true))
        }
        let ret = returnKey(ctx, width: 1.5)
        let trailingWidth = trailing.reduce(0) { $0 + $1.width } + ret.width
        let spaceWidth = max(2.5, 10 - used - trailingWidth)
        var space = Key(kind: .space, width: spaceWidth)
        if ctx.theme.isNative {
            space.caption = multiLanguage ? ctx.language.shortCode : nil
        } else {
            space.label = ctx.language.name
        }
        row.append(space)
        row.append(contentsOf: trailing)
        row.append(ret)
        return row
    }

    static func returnKey(_ ctx: LayoutContext, width: CGFloat) -> Key {
        var key = Key(kind: .returnKey, width: width, isSpecial: true)
        let arabic = ctx.language == .arabic
        switch ctx.returnKeyType {
        case .go: key.label = arabic ? "انتقال" : "go"
        case .google, .search, .yahoo: key.symbol = "magnifyingglass"
        case .send: key.symbol = "arrow.up"
        case .done: key.label = arabic ? "تم" : "done"
        case .next: key.label = arabic ? "التالي" : "next"
        case .join: key.label = arabic ? "انضمام" : "join"
        case .route: key.label = arabic ? "مسار" : "route"
        case .continue: key.label = arabic ? "متابعة" : "continue"
        case .emergencyCall: key.label = "SOS"
        default: key.symbol = arabic ? "return.right" : "return.left"
        }
        // iOS highlights action return keys; Material themes always do.
        key.isAccent = !ctx.returnDisabled && (ctx.returnKeyType != .default || !ctx.theme.isNative)
        key.isDimmed = ctx.returnDisabled
        return key
    }
}
