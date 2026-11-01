import Contacts
import ContactsUI
import SwiftUI

struct AutoFillView: View {
    @AppStorage(SettingKey.autofill, store: AppGroup.defaults) private var enabled = true
    @State private var profile = AutoFillStore.load()
    @State private var picking = false
    @State private var tryEmail = ""
    @State private var tryPhone = ""
    @State private var tryAddress = ""

    var body: some View {
        Form {
            Section {
                Toggle("Suggest my info", isOn: $enabled)
            } footer: {
                Text("In email, phone, name and address fields, or when you type things like “my email is”, Flux offers your details above the keys. Stored only on this iPhone.")
            }

            if enabled {
                Section {
                    Button {
                        picking = true
                    } label: {
                        Label("Fill from a Contact", systemImage: "person.crop.circle.badge.plus")
                    }
                }

                Section("Name") {
                    TextField("First name", text: $profile.givenName)
                        .textContentType(.givenName)
                    TextField("Last name", text: $profile.familyName)
                        .textContentType(.familyName)
                }

                ListEditor(title: "Email", placeholder: "name@example.com", items: $profile.emails,
                           keyboard: .emailAddress, contentType: .emailAddress)
                ListEditor(title: "Phone", placeholder: "+20 100 000 0000", items: $profile.phones,
                           keyboard: .phonePad, contentType: .telephoneNumber)

                Section("Address") {
                    TextField("Street", text: $profile.street).textContentType(.streetAddressLine1)
                    TextField("Apartment, floor (optional)", text: $profile.street2).textContentType(.streetAddressLine2)
                    TextField("City", text: $profile.city).textContentType(.addressCity)
                    TextField("State / Governorate", text: $profile.state).textContentType(.addressState)
                    TextField("Postal code", text: $profile.postalCode).textContentType(.postalCode)
                    TextField("Country", text: $profile.country).textContentType(.countryName)
                }

                Section("Work & online") {
                    TextField("Company", text: $profile.company).textContentType(.organizationName)
                    TextField("Job title", text: $profile.jobTitle).textContentType(.jobTitle)
                    TextField("Website", text: $profile.website)
                        .textContentType(.URL).keyboardType(.URL).textInputAutocapitalization(.never)
                    TextField("Username", text: $profile.username)
                        .textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                }

                Section {
                    Label("Passwords and cards stay in Apple’s Passwords and Wallet", systemImage: "lock.shield")
                    Text("iOS only offers them to Apple’s keyboard. With Flux, tap a card or password field, then tap it again and choose **AutoFill** from the menu.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Passwords & cards")
                }

                if !profile.isEmpty {
                    Section {
                        TextField("Email field", text: $tryEmail)
                            .textContentType(.emailAddress).keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        TextField("Phone field", text: $tryPhone)
                            .textContentType(.telephoneNumber).keyboardType(.phonePad)
                        TextField("Address field", text: $tryAddress)
                            .textContentType(.fullStreetAddress)
                    } header: {
                        Text("Try it")
                    } footer: {
                        Text("Your details appear above Flux’s keys in each field.")
                    }

                    Section {
                        Button("Clear my info", role: .destructive) { profile = AutoFillProfile() }
                    }
                }
            }
        }
        .navigationTitle("AutoFill")
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: profile) { _, new in AutoFillStore.save(new) }
        .sheet(isPresented: $picking) {
            ContactPicker { contact in merge(contact) }
                .ignoresSafeArea()
        }
    }

    /// Fills empty fields and adds new emails/phones from the chosen contact.
    private func merge(_ c: CNContact) {
        var p = profile
        if p.givenName.isEmpty { p.givenName = c.givenName }
        if p.familyName.isEmpty { p.familyName = c.familyName }
        for e in c.emailAddresses.map({ String($0.value) }) where !p.emails.contains(e) { p.emails.append(e) }
        for n in c.phoneNumbers.map({ $0.value.stringValue }) where !p.phones.contains(n) { p.phones.append(n) }
        if let a = c.postalAddresses.first?.value, p.street.isEmpty && p.city.isEmpty {
            let lines = a.street.components(separatedBy: .newlines)
            p.street = lines.first ?? ""
            p.street2 = lines.dropFirst().joined(separator: ", ")
            p.city = a.city
            p.state = a.state
            p.postalCode = a.postalCode
            p.country = a.country
        }
        if p.company.isEmpty { p.company = c.organizationName }
        if p.jobTitle.isEmpty { p.jobTitle = c.jobTitle }
        if p.website.isEmpty, let url = c.urlAddresses.first?.value { p.website = String(url) }
        profile = p
    }
}

/// An editable list of emails or phone numbers.
private struct ListEditor: View {
    let title: String
    let placeholder: String
    @Binding var items: [String]
    let keyboard: UIKeyboardType
    let contentType: UITextContentType

    var body: some View {
        Section(title) {
            ForEach(items.indices, id: \.self) { i in
                TextField(placeholder, text: Binding(
                    get: { items.indices.contains(i) ? items[i] : "" },
                    set: { if items.indices.contains(i) { items[i] = $0 } }))
                    .keyboardType(keyboard)
                    .textContentType(contentType)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .onDelete { items.remove(atOffsets: $0) }
            Button {
                items.append("")
            } label: {
                Label("Add \(title.lowercased())", systemImage: "plus.circle.fill")
            }
        }
    }
}

/// Apple's contact picker: shows the user's contacts without asking for Contacts access.
private struct ContactPicker: UIViewControllerRepresentable {
    let onPick: (CNContact) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: CNContactPickerViewController, context: Context) {}

    final class Coordinator: NSObject, CNContactPickerDelegate {
        let onPick: (CNContact) -> Void
        init(onPick: @escaping (CNContact) -> Void) { self.onPick = onPick }
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) { onPick(contact) }
    }
}
