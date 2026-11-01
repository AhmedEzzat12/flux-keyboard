import Foundation

/// The user's own contact details, offered by the keyboard in matching fields.
/// Stored on this device only (and mirrored to the keyboard by `SettingsSync` without an App Group).
/// Deliberately has no passwords or card numbers.
struct AutoFillProfile: Codable, Equatable {
    var givenName = ""
    var familyName = ""
    var emails: [String] = []
    var phones: [String] = []
    var street = ""
    var street2 = ""
    var city = ""
    var state = ""
    var postalCode = ""
    var country = ""
    var company = ""
    var jobTitle = ""
    var website = ""
    var username = ""

    var fullName: String { [givenName, familyName].filter { !$0.isEmpty }.joined(separator: " ") }

    /// One-line address, e.g. "12 Nile St, Apt 4, Cairo 11511, Egypt".
    var fullAddress: String {
        let cityLine = [city, state, postalCode].filter { !$0.isEmpty }.joined(separator: " ")
        return [street, street2, cityLine, country].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    var isEmpty: Bool { self == AutoFillProfile() }
}

enum AutoFillStore {
    static let file = "autofill-profile.json"

    static func load() -> AutoFillProfile {
        SharedFile.load(AutoFillProfile.self, from: file) ?? AutoFillProfile()
    }

    static func save(_ profile: AutoFillProfile) {
        SharedFile.save(profile, to: file)
        SettingsSync.publish()
    }
}
