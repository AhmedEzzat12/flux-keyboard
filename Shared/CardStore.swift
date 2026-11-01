import Foundation
import LocalAuthentication
import Security

/// What the keyboard may show without unlocking: never the full number.
struct CardSummary: Codable, Identifiable, Hashable {
    var id = UUID()
    var nickname: String
    var brand: String
    var last4: String
    var holder: String
    var expMonth: Int
    var expYear: Int

    var masked: String { "\(brand) •••• \(last4)" }
    var expiry: String { String(format: "%02d/%02d", expMonth, expYear % 100) }
}

/// Saved payment cards, kept in the iOS Keychain in a group shared by the app and the keyboard.
/// Card numbers live in separate items that only open after Face ID / passcode, stay on this device
/// (no backup, no iCloud), and are never written to files or the sync pasteboard. Security codes are not stored.
enum CardStore {
    enum CardError: LocalizedError {
        case invalidNumber, keychain(OSStatus), notFound, noPasscode
        var errorDescription: String? {
            switch self {
            case .invalidNumber: return "That card number isn't valid."
            case .keychain(let s): return "Couldn't save to the Keychain (\(s))."
            case .notFound: return "That card is no longer saved."
            case .noPasscode: return "Set a passcode on this iPhone to save cards."
            }
        }
    }

    private static let service = "com.ahmedsalama.flux.cards"
    private static let summariesAccount = "summaries"

    /// "TEAMID.com.ahmedsalama.flux.shared", from Info.plist; nil falls back to the app's own keychain.
    static var accessGroup: String? {
        guard let g = Bundle.main.object(forInfoDictionaryKey: "FluxKeychainGroup") as? String, !g.isEmpty,
              !g.hasPrefix("$(") else { return nil }
        return g
    }

    private static func baseQuery(_ account: String) -> [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false,
        ]
        if let accessGroup { q[kSecAttrAccessGroup as String] = accessGroup }
        return q
    }

    // MARK: Summaries (no unlock needed)

    static func summaries() -> [CardSummary] {
        var q = baseQuery(summariesAccount)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return [] }
        return (try? JSONDecoder().decode([CardSummary].self, from: data)) ?? []
    }

    private static func saveSummaries(_ list: [CardSummary]) throws {
        let data = try JSONEncoder().encode(list)
        let q = baseQuery(summariesAccount)
        let status = SecItemUpdate(q as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var add = q
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let s = SecItemAdd(add as CFDictionary, nil)
            if s != errSecSuccess { throw CardError.keychain(s) }
        } else if status != errSecSuccess {
            throw CardError.keychain(status)
        }
    }

    // MARK: Adding and removing

    static func add(number raw: String, holder: String, expMonth: Int, expYear: Int, nickname: String) throws {
        let number = raw.filter(\.isNumber)
        guard isValid(number) else { throw CardError.invalidNumber }
        guard LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { throw CardError.noPasscode }
        let summary = CardSummary(nickname: nickname.trimmingCharacters(in: .whitespaces), brand: brand(of: number),
                                  last4: String(number.suffix(4)), holder: holder.trimmingCharacters(in: .whitespaces),
                                  expMonth: expMonth, expYear: expYear)
        guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
                                                           .userPresence, nil) else { throw CardError.keychain(errSecParam) }
        var add = baseQuery(summary.id.uuidString)
        add[kSecValueData as String] = Data(number.utf8)
        add[kSecAttrAccessControl as String] = access
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { throw CardError.keychain(status) }
        try saveSummaries(summaries() + [summary])
    }

    static func delete(_ id: UUID) {
        SecItemDelete(baseQuery(id.uuidString) as CFDictionary)
        try? saveSummaries(summaries().filter { $0.id != id })
    }

    // MARK: Reading a number (Face ID / passcode)

    /// Asks for Face ID (or the passcode) and returns the card number.
    static func number(for id: UUID, reason: String) async throws -> String {
        let context = LAContext()
        context.localizedFallbackTitle = "Use Passcode"
        try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        var q = baseQuery(id.uuidString)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        q[kSecUseAuthenticationContext as String] = context
        var out: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        guard status == errSecSuccess, let data = out as? Data, let number = String(data: data, encoding: .utf8) else {
            throw status == errSecItemNotFound ? CardError.notFound : CardError.keychain(status)
        }
        return number
    }

    // MARK: Helpers

    /// Luhn checksum, 12–19 digits.
    static func isValid(_ number: String) -> Bool {
        let digits = number.compactMap(\.wholeNumberValue)
        guard (12...19).contains(digits.count) else { return false }
        let sum = digits.reversed().enumerated().reduce(0) { total, item in
            let (i, d) = item
            guard i % 2 == 1 else { return total + d }
            let doubled = d * 2
            return total + (doubled > 9 ? doubled - 9 : doubled)
        }
        return sum % 10 == 0
    }

    static func brand(of number: String) -> String {
        let n = number.filter(\.isNumber)
        func starts(_ prefixes: [String]) -> Bool { prefixes.contains { n.hasPrefix($0) } }
        if starts(["4"]) { return "Visa" }
        if starts(["34", "37"]) { return "Amex" }
        if starts(["507803", "507808", "507809", "507810"]) { return "Meeza" }
        if let p2 = Int(n.prefix(2)), (51...55).contains(p2) { return "Mastercard" }
        if let p4 = Int(n.prefix(4)), (2221...2720).contains(p4) { return "Mastercard" }
        if starts(["6011", "65"]) { return "Discover" }
        return "Card"
    }
}
