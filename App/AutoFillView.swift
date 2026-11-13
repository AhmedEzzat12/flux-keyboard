import UniformTypeIdentifiers
import Contacts
import ContactsUI
import SwiftUI

struct AutoFillView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingKey.autofill, store: AppGroup.defaults) private var enabled = true
    @State private var profile = AutoFillStore.load().withoutBlankRows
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
                        Label("Fill from a Contact", systemImage: "person.crop.circle")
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

                CardsSection()

                Section {
                    Label("Passwords stay in Apple’s Passwords app", systemImage: "key")
                } header: {
                    Text("Passwords")
                } footer: {
                    Text("iOS always switches to its own keyboard in password fields, where your saved passwords appear.")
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
        .onAppear { AppGroup.defaults.set(true, forKey: SettingKey.autofillEditorOpen) }
        .onChange(of: scenePhase) { _, phase in
            AppGroup.defaults.set(phase == .active, forKey: SettingKey.autofillEditorOpen)
        }
        // Rows added with "Add email/phone" and left blank don't stay around.
        .onDisappear {
            AppGroup.defaults.set(false, forKey: SettingKey.autofillEditorOpen)
            let cleaned = profile.withoutBlankRows
            if cleaned != profile { AutoFillStore.save(cleaned) }
        }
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
                // One blank row at a time.
                if items.last.map({ !$0.trimmingCharacters(in: .whitespaces).isEmpty }) ?? true { items.append("") }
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


// MARK: - Cards

/// Saved cards: masked here, unlocked with Face ID in the keyboard.
private struct CardsSection: View {
    @State private var cards = CardStore.summaries()
    @State private var adding = false
    @State private var tryCard = ""
    @State private var tryExpiry = ""
    @State private var copied: UUID?

    var body: some View {
        Section {
            ForEach(cards) { card in
                HStack(spacing: 12) {
                    Image(systemName: "creditcard.fill")
                        .foregroundStyle(.tint)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(card.nickname.isEmpty ? card.masked : card.nickname)
                        Text(card.nickname.isEmpty ? "Expires \(card.expiry)" : "\(card.masked) · \(card.expiry)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        copyNumber(card)
                    } label: {
                        Label("Copy", systemImage: copied == card.id ? "checkmark" : "doc.on.doc")
                            .labelStyle(.iconOnly)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Copy card number")
                }
            }
            .onDelete { offsets in
                for i in offsets { CardStore.delete(cards[i].id) }
                cards = CardStore.summaries()
            }
            Button {
                adding = true
            } label: {
                Label("Add card", systemImage: "plus.circle.fill")
            }
            if !cards.isEmpty {
                TextField("Card number field (try it)", text: $tryCard)
                    .textContentType(.creditCardNumber)
                TextField("Expiry field (try it)", text: $tryExpiry)
                    .textContentType(.creditCardExpiration)
            }
        } header: {
            Text("Cards")
        } footer: {
            if cards.isEmpty {
                Text("Numbers stay encrypted in this iPhone’s Keychain, open only with Face ID, and aren’t backed up. Security codes are never saved.")
            } else {
                Text("Most card-number fields show Apple’s number pad instead of Flux: tap \(Image(systemName: "doc.on.doc")) to copy the number after Face ID (cleared in 60 seconds), then paste. Where Flux is showing, use **Cards** in its tools menu. Expiry and name fill directly. Numbers stay encrypted in this iPhone’s Keychain, aren’t backed up, and security codes are never saved.")
            }
        }
        .sheet(isPresented: $adding, onDismiss: { cards = CardStore.summaries() }) {
            AddCardSheet()
        }
    }

    /// For number-pad card fields (where iOS shows its own keypad instead of Flux): copy the number
    /// after Face ID, kept on this device only and cleared from the clipboard after 60 seconds.
    private func copyNumber(_ card: CardSummary) {
        Task { @MainActor in
            guard let number = try? await CardStore.number(for: card.id, reason: "Copy your card number") else { return }
            UIPasteboard.general.setItems([[UTType.plainText.identifier: number, ClipboardStore.concealedType: Data()]],
                                          options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(60)])
            ClipboardStore.markCurrentPasteboardSeen()
            copied = card.id
            try? await Task.sleep(for: .seconds(2))
            copied = nil
        }
    }
}

private struct AddCardSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var number = ""
    @State private var holder = ""
    @State private var nickname = ""
    @State private var month = Calendar.current.component(.month, from: .now)
    @State private var year = Calendar.current.component(.year, from: .now) + 2
    @State private var error: String?

    private var digits: String { number.filter(\.isNumber) }
    private var valid: Bool { CardStore.isValid(digits) }
    private let thisYear = Calendar.current.component(.year, from: .now)

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Card number", text: $number)
                        .keyboardType(.numberPad)
                        .font(.body.monospacedDigit())
                        .onChange(of: number) { _, new in
                            let d = String(new.filter(\.isNumber).prefix(19))
                            let grouped = stride(from: 0, to: d.count, by: 4).map { i -> String in
                                let start = d.index(d.startIndex, offsetBy: i)
                                return String(d[start..<d.index(start, offsetBy: min(4, d.count - i))])
                            }.joined(separator: " ")
                            if grouped != new { number = grouped }
                        }
                    if !digits.isEmpty {
                        LabeledContent("Type", value: valid ? CardStore.brand(of: digits) : "Check the number")
                            .foregroundStyle(valid ? Color.secondary : Color.red)
                    }
                    TextField("Name on card", text: $holder)
                        .textInputAutocapitalization(.words)
                    Picker("Expires", selection: $month) {
                        ForEach(1...12, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                    }
                    Picker("Year", selection: $year) {
                        ForEach(thisYear...(thisYear + 15), id: \.self) { Text(String($0)).tag($0) }
                    }
                    TextField("Nickname (optional)", text: $nickname)
                } footer: {
                    Text("Flux never saves the security code.")
                }
                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Add Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do {
                            try CardStore.add(number: digits, holder: holder, expMonth: month, expYear: year, nickname: nickname)
                            dismiss()
                        } catch {
                            self.error = error.localizedDescription
                        }
                    }
                    .disabled(!valid)
                }
            }
        }
    }
}

private extension AutoFillProfile {
    /// Without emails/phones that were added but never filled in.
    var withoutBlankRows: AutoFillProfile {
        var p = self
        p.emails.removeAll { $0.trimmingCharacters(in: .whitespaces).isEmpty }
        p.phones.removeAll { $0.trimmingCharacters(in: .whitespaces).isEmpty }
        return p
    }
}
