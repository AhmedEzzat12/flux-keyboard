import UIKit

/// Chooses which of the user's details to offer, based on the field type the app declares,
/// or on what was just typed ("my email is ", "رقمي ").
enum AutoFillSuggester {
    struct Offer {
        let value: String
        /// Characters before the cursor that the value replaces (what the user already typed of it).
        let replacing: Int
    }

    /// Saved cards for card fields: masked numbers (unlocked with Face ID on tap), expiry and cardholder name.
    enum CardOffer {
        case number(CardSummary)
        case text(String)
    }

    static func cardOffers(cards: [CardSummary], contentType: UITextContentType?, before: String,
                           force: Bool) -> [CardOffer] {
        guard !cards.isEmpty else { return [] }
        let typed = String(before.split(whereSeparator: \.isNewline).last ?? "").trimmingCharacters(in: .whitespaces)
        let unique: ([String]) -> [CardOffer] = { values in
            var seen = Set<String>()
            return values.filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(3).map { .text($0) }
        }
        switch contentType {
        case .creditCardNumber?:
            return typed.isEmpty ? cards.prefix(3).map { .number($0) } : []
        case .creditCardExpiration?:
            return typed.isEmpty ? unique(cards.map(\.expiry)) : []
        case .creditCardExpirationMonth?:
            return typed.isEmpty ? unique(cards.map { String(format: "%02d", $0.expMonth) }) : []
        case .creditCardExpirationYear?:
            return typed.isEmpty ? unique(cards.map { String($0.expYear) }) : []
        case .creditCardName?:
            return typed.isEmpty ? unique(cards.map(\.holder)) : []
        default:
            return force ? cards.prefix(3).map { .number($0) } : []
        }
    }

    /// When Flux recognizes the field but has nothing saved for it, what to invite the user to add
    /// ("Add your email"). Only in an empty field, and never for codes, websites or usernames.
    static func setupPrompt(profile: AutoFillProfile, hasCards: Bool, contentType: UITextContentType?,
                            keyboardType: UIKeyboardType, before: String) -> String? {
        let typed = String(before.split(whereSeparator: \.isNewline).last ?? "").trimmingCharacters(in: .whitespaces)
        guard typed.isEmpty else { return nil }
        if let type = contentType, [.creditCardNumber, .creditCardExpiration, .creditCardExpirationMonth,
                                    .creditCardExpirationYear].contains(type) {
            return hasCards ? nil : "Add a card"
        }
        // Only fields the app labeled, so a To: field in Mail isn't nagged about the user's own email.
        guard contentType != nil, let kind = kind(for: contentType, keyboardType: keyboardType),
              values(kind, profile: profile, clipboardText: nil).isEmpty else { return nil }
        switch kind {
        case .email: return "Add your email"
        case .phone: return "Add your phone number"
        case .name, .givenName, .familyName: return "Add your name"
        case .address, .street, .street2, .city, .state, .cityState, .postalCode, .country: return "Add your address"
        case .company, .jobTitle: return "Add your work details"
        case .website, .username, .code: return nil
        }
    }

    private enum Kind { case email, phone, name, givenName, familyName, address, street, street2, city, state,
                        cityState, postalCode, country, company, jobTitle, website, username, code }

    static func offers(profile: AutoFillProfile, contentType: UITextContentType?, keyboardType: UIKeyboardType,
                       before: String, currentWord: String, clipboardText: String?) -> [Offer] {
        // 1. The app told us what the field is for.
        if let kind = kind(for: contentType, keyboardType: keyboardType) {
            let typed = String(before.split(whereSeparator: \.isNewline).last ?? "")
                .trimmingCharacters(in: .whitespaces)
            var values = self.values(kind, profile: profile, clipboardText: clipboardText)
            if kind == .code { values = typed.isEmpty ? values : [] }
            return matches(values, typed: typed)
        }
        // 2. A trigger phrase right before the cursor.
        if currentWord.isEmpty, let kind = trigger(in: before) {
            return values(kind, profile: profile, clipboardText: nil).prefix(3).map { Offer(value: $0, replacing: 0) }
        }
        // 3. Typing the start of your email or phone number.
        if currentWord.count >= 4 {
            let digits = currentWord.allSatisfy(\.isNumber)
            let pool = digits ? profile.phones.map { $0.filter { $0.isNumber || $0 == "+" } } : profile.emails
            let found = pool.filter { $0.lowercased().hasPrefix(currentWord.lowercased()) && $0.count > currentWord.count }
            return found.prefix(2).map { Offer(value: $0, replacing: currentWord.count) }
        }
        return []
    }

    private static func matches(_ values: [String], typed: String) -> [Offer] {
        let lower = typed.lowercased()
        return values
            .filter { lower.isEmpty || ($0.lowercased().hasPrefix(lower) && $0.count > typed.count) }
            .prefix(3)
            .map { Offer(value: $0, replacing: typed.count) }
    }

    private static func kind(for type: UITextContentType?, keyboardType: UIKeyboardType) -> Kind? {
        switch type {
        case .emailAddress?: return .email
        case .telephoneNumber?: return .phone
        case .name?, .creditCardName?: return .name
        case .givenName?, .nickname?, .creditCardGivenName?: return .givenName
        case .familyName?, .creditCardFamilyName?: return .familyName
        case .fullStreetAddress?, .location?: return .address
        case .streetAddressLine1?: return .street
        case .streetAddressLine2?: return .street2
        case .addressCity?: return .city
        case .addressState?: return .state
        case .addressCityAndState?: return .cityState
        case .postalCode?: return .postalCode
        case .countryName?: return .country
        case .organizationName?: return .company
        case .jobTitle?: return .jobTitle
        case .URL?: return .website
        case .username?: return .username
        case .oneTimeCode?: return .code
        default: break
        }
        // Unlabeled fields: guess from the keyboard. A bare number pad is most often a verification-code box;
        // a copied code is only offered there when the clipboard holds exactly one 4–8 digit code.
        guard type == nil else { return nil }
        switch keyboardType {
        case .emailAddress: return .email
        case .phonePad: return .phone
        case .numberPad, .asciiCapableNumberPad: return .code
        default: return nil
        }
    }

    private static func values(_ kind: Kind, profile p: AutoFillProfile, clipboardText: String?) -> [String] {
        let list: [String]
        switch kind {
        case .email: list = p.emails
        case .phone: list = p.phones
        case .name: list = [p.fullName]
        case .givenName: list = [p.givenName]
        case .familyName: list = [p.familyName]
        case .address: list = [p.fullAddress]
        case .street: list = [p.street]
        case .street2: list = [p.street2]
        case .city: list = [p.city]
        case .state: list = [p.state]
        case .cityState: list = [[p.city, p.state].filter { !$0.isEmpty }.joined(separator: ", ")]
        case .postalCode: list = [p.postalCode]
        case .country: list = [p.country]
        case .company: list = [p.company]
        case .jobTitle: list = [p.jobTitle]
        case .website: list = [p.website]
        case .username: list = [p.username] + p.emails
        case .code: list = [oneTimeCode(in: clipboardText)].compactMap { $0 }
        }
        var seen = Set<String>()
        return list.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// A 4–8 digit code from a short copied message ("Your code is 482913").
    static func oneTimeCode(in text: String?) -> String? {
        guard let text, text.count <= 200 else { return nil }
        let regex = try! NSRegularExpression(pattern: "(?<!\\d)\\d{4,8}(?!\\d)")
        let ns = text as NSString
        let found = regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
        return found.count == 1 ? found[0] : nil
    }

    private static let triggers: [(String, Kind)] = [
        ("my email is", .email), ("my email address is", .email), ("my email:", .email), ("email:", .email),
        ("e-mail:", .email), ("my number is", .phone), ("my phone number is", .phone), ("my phone is", .phone),
        ("phone:", .phone), ("call me at", .phone), ("my address is", .address), ("address:", .address),
        ("my name is", .name), ("name:", .name), ("my website is", .website),
        ("ايميلي", .email), ("إيميلي", .email), ("بريدي", .email), ("رقمي", .phone), ("رقم تليفوني", .phone),
        ("عنواني", .address), ("اسمي", .name),
    ]

    private static func trigger(in before: String) -> Kind? {
        let tail = before.lowercased().trimmingCharacters(in: .whitespaces)
        guard before.hasSuffix(" ") || before.hasSuffix(":") else { return nil }
        return triggers.first { tail.hasSuffix($0.0) }?.1
    }
}
