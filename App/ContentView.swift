import SwiftUI

struct ContentView: View {
    @State private var tryText = ""
    @State private var path = NavigationPath()
    @FocusState private var tryFocused: Bool

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section("Try it") {
                    TextField("Type here to test the keyboard", text: $tryText, axis: .vertical)
                        .lineLimit(3...6)
                        .focused($tryFocused)
                }

                Section {
                    SetupCard()
                }

                Section {
                    NavigationLink(value: Route.preferences) {
                        Label("Preferences", systemImage: "slider.horizontal.3")
                    }
                    NavigationLink(value: Route.theme) {
                        Label("Theme", systemImage: "paintpalette")
                    }
                    NavigationLink(value: Route.correction) {
                        Label("Text correction", systemImage: "textformat.abc.dottedunderline")
                    }
                    NavigationLink(value: Route.glide) {
                        Label("Glide typing", systemImage: "scribble.variable")
                    }
                    NavigationLink(value: Route.dictionary) {
                        Label("Dictionary", systemImage: "character.book.closed")
                    }
                    NavigationLink(value: Route.clipboard) {
                        Label("Clipboard", systemImage: "list.clipboard")
                    }
                    NavigationLink(value: Route.privacy) {
                        Label("Privacy", systemImage: "hand.raised")
                    }
                }

                Section {
                    NavigationLink(value: Route.about) {
                        Label("About & iOS limits", systemImage: "info.circle")
                    }
                }
            }
            .navigationTitle("Flux Keyboard")
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .preferences: PreferencesView()
                case .theme: ThemeView()
                case .correction: TextCorrectionView()
                case .glide: GlideView()
                case .dictionary: DictionaryView()
                case .clipboard: ClipboardSettingsView()
                case .privacy: PrivacyView()
                case .about: AboutView()
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onOpenURL { url in
            if url.host == "settings" { path = NavigationPath([Route.preferences]) }
        }
    }
}

enum Route: Hashable {
    case preferences, theme, correction, glide, dictionary, clipboard, privacy, about
}

struct SetupCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Set up Flux", systemImage: "keyboard")
                .font(.headline)
            VStack(alignment: .leading, spacing: 8) {
                step(1, "Open Settings › Flux Keyboard › Keyboards")
                step(2, "Turn on **Flux**")
                step(3, "Turn on **Allow Full Access** for haptics, clipboard, and syncing these settings")
                step(4, "In any text field, hold \(Image(systemName: "globe")) and pick Flux")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            } label: {
                Text("Open Settings").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(.vertical, 6)
    }

    private func step(_ n: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)")
                .font(.caption.weight(.bold))
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.accentColor.opacity(0.15)))
                .foregroundStyle(Color.accentColor)
            Text(text)
        }
    }
}

// MARK: - Preferences

struct PreferencesView: View {
    @AppStorage(SettingKey.numberRow, store: AppGroup.defaults) private var numberRow = false
    @AppStorage(SettingKey.emojiKey, store: AppGroup.defaults) private var emojiKey = true
    @AppStorage(SettingKey.symbolHints, store: AppGroup.defaults) private var symbolHints = true
    @AppStorage(SettingKey.keyPopup, store: AppGroup.defaults) private var keyPopup = true
    @AppStorage(SettingKey.sound, store: AppGroup.defaults) private var sound = false
    @AppStorage(SettingKey.haptics, store: AppGroup.defaults) private var haptics = true
    @AppStorage(SettingKey.hapticStrength, store: AppGroup.defaults) private var hapticStrength = 0
    @AppStorage(SettingKey.longPressDelay, store: AppGroup.defaults) private var longPressDelay = 0.3
    @AppStorage(SettingKey.heightScale, store: AppGroup.defaults) private var heightScale = 1.0
    @AppStorage(SettingKey.layout, store: AppGroup.defaults) private var layout = KeyboardLayoutID.qwerty.rawValue
    @AppStorage(SettingKey.oneHanded, store: AppGroup.defaults) private var oneHanded = OneHandedMode.off.rawValue

    var body: some View {
        Form {
            Section("Keys") {
                Picker("Layout", selection: $layout) {
                    ForEach(KeyboardLayoutID.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Toggle("Number row", isOn: $numberRow)
                Toggle("Show emoji switch key", isOn: $emojiKey)
                Toggle("Long press for symbols", isOn: $symbolHints)
                Toggle("Popup on key press", isOn: $keyPopup)
            }

            Section {
                LabeledContent("Keyboard height") {
                    Text(heightScale, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                }
                Slider(value: $heightScale, in: 0.8...1.25, step: 0.05) {
                    Text("Keyboard height")
                } minimumValueLabel: {
                    Image(systemName: "rectangle.compress.vertical")
                } maximumValueLabel: {
                    Image(systemName: "rectangle.expand.vertical")
                }
                Picker("One-handed mode", selection: $oneHanded) {
                    Text("Off").tag(OneHandedMode.off.rawValue)
                    Text("Left").tag(OneHandedMode.left.rawValue)
                    Text("Right").tag(OneHandedMode.right.rawValue)
                }
            } header: {
                Text("Size")
            }

            Section {
                Toggle("Sound on keypress", isOn: $sound)
                Toggle("Haptic feedback on keypress", isOn: $haptics)
                if haptics {
                    Picker("Vibration strength", selection: $hapticStrength) {
                        ForEach(HapticStrength.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                }
            } header: {
                Text("Feedback")
            } footer: {
                Text("iOS only allows haptics from keyboards that have Full Access.")
            }

            Section {
                LabeledContent("Long press delay") {
                    Text("\(Int(longPressDelay * 1000)) ms").monospacedDigit()
                }
                Slider(value: $longPressDelay, in: 0.15...0.8, step: 0.05)
            }
        }
        .navigationTitle("Preferences")
    }
}

// MARK: - Theme

struct ThemeView: View {
    @AppStorage(SettingKey.theme, store: AppGroup.defaults) private var themeID = ThemeID.system.rawValue
    @AppStorage(SettingKey.keyBorders, store: AppGroup.defaults) private var keyBorders = true
    @Environment(\.colorScheme) private var scheme

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 16)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                GroupBox {
                    Toggle("Key borders", isOn: $keyBorders)
                }
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(ThemeID.allCases) { id in
                        ThemeCard(id: id, selected: themeID == id.rawValue, dark: scheme == .dark, borders: keyBorders) {
                            themeID = id.rawValue
                        }
                    }
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Theme")
    }
}

struct ThemeCard: View {
    let id: ThemeID
    let selected: Bool
    let dark: Bool
    let borders: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ThemePreview(theme: KeyboardTheme.resolve(id, dark: dark), borders: borders)
                    .overlay { border }
                Text(id.title)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var border: some View {
        let color: Color = selected ? .accentColor : Color(uiColor: .separator)
        let width: CGFloat = selected ? 3 : 0.5
        return RoundedRectangle(cornerRadius: 14).strokeBorder(color, lineWidth: width)
    }
}

struct ThemePreview: View {
    let theme: KeyboardTheme
    let borders: Bool

    var body: some View {
        let rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
        VStack(spacing: 4) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 3) {
                    ForEach(Array(row), id: \.self) { ch in
                        Text(String(ch))
                            .font(.system(size: 9))
                            .frame(maxWidth: .infinity, minHeight: 18)
                            .foregroundStyle(Color(theme.keyText))
                            .background(RoundedRectangle(cornerRadius: 3)
                                .fill(borders ? Color(theme.key) : .clear))
                    }
                }
            }
            HStack(spacing: 3) {
                RoundedRectangle(cornerRadius: 3).fill(Color(theme.specialKey)).frame(width: 22, height: 18)
                RoundedRectangle(cornerRadius: 3).fill(borders ? Color(theme.key) : .clear).frame(height: 18)
                RoundedRectangle(cornerRadius: 3).fill(Color(theme.accent)).frame(width: 22, height: 18)
            }
        }
        .padding(8)
        .background(Color(theme.background), in: RoundedRectangle(cornerRadius: 14))
    }
}

// MARK: - Text correction

struct TextCorrectionView: View {
    @AppStorage(SettingKey.showSuggestions, store: AppGroup.defaults) private var showSuggestions = true
    @AppStorage(SettingKey.nextWord, store: AppGroup.defaults) private var nextWord = true
    @AppStorage(SettingKey.emojiSuggestions, store: AppGroup.defaults) private var emojiSuggestions = true
    @AppStorage(SettingKey.blockOffensive, store: AppGroup.defaults) private var blockOffensive = true
    @AppStorage(SettingKey.autoCorrect, store: AppGroup.defaults) private var autoCorrect = true
    @AppStorage(SettingKey.autoCapitalize, store: AppGroup.defaults) private var autoCapitalize = true
    @AppStorage(SettingKey.doubleSpacePeriod, store: AppGroup.defaults) private var doubleSpace = true
    @AppStorage(SettingKey.autoSpacePunctuation, store: AppGroup.defaults) private var autoSpace = false

    var body: some View {
        Form {
            Section("Suggestions") {
                Toggle("Show suggestion strip", isOn: $showSuggestions)
                Toggle("Next-word suggestions", isOn: $nextWord).disabled(!showSuggestions)
                Toggle("Emoji suggestions", isOn: $emojiSuggestions).disabled(!showSuggestions)
                Toggle("Block offensive words", isOn: $blockOffensive)
            }
            Section {
                Toggle("Auto-correction", isOn: $autoCorrect)
                Toggle("Auto-capitalization", isOn: $autoCapitalize)
                Toggle("Double-space period", isOn: $doubleSpace)
                Toggle("Auto-space after punctuation", isOn: $autoSpace)
            } header: {
                Text("Corrections")
            } footer: {
                Text("Tap delete right after a correction to undo it. Long press a suggestion to remove it.")
            }
        }
        .navigationTitle("Text correction")
    }
}

// MARK: - Glide

struct GlideView: View {
    @AppStorage(SettingKey.glideTyping, store: AppGroup.defaults) private var glide = true
    @AppStorage(SettingKey.glideTrail, store: AppGroup.defaults) private var trail = true
    @AppStorage(SettingKey.deleteGesture, store: AppGroup.defaults) private var deleteGesture = true
    @AppStorage(SettingKey.cursorGesture, store: AppGroup.defaults) private var cursorGesture = true

    var body: some View {
        Form {
            Section {
                Toggle("Enable glide typing", isOn: $glide)
                Toggle("Show gesture trail", isOn: $trail).disabled(!glide)
            } footer: {
                Text("Slide your finger across the letters to type a word. Delete removes the whole glided word.")
            }
            Section {
                Toggle("Enable gesture delete", isOn: $deleteGesture)
                Toggle("Enable gesture cursor control", isOn: $cursorGesture)
            } footer: {
                Text("Swipe left from the delete key to remove whole words. Slide along the space bar to move the cursor.")
            }
        }
        .navigationTitle("Glide typing")
    }
}

// MARK: - Privacy

struct PrivacyView: View {
    @AppStorage(SettingKey.learnWords, store: AppGroup.defaults) private var learnWords = true
    @AppStorage(SettingKey.incognito, store: AppGroup.defaults) private var incognito = false
    @State private var confirmClear = false

    var body: some View {
        Form {
            Section {
                Toggle("Learn from your typing", isOn: $learnWords)
                Toggle("Incognito mode", isOn: $incognito)
            } footer: {
                Text("Everything stays on this device. Nothing you type is sent anywhere. Password fields never learn.")
            }
            Section {
                Button("Delete learned words", role: .destructive) { confirmClear = true }
            }
        }
        .navigationTitle("Privacy")
        .confirmationDialog("Delete everything the keyboard has learned?", isPresented: $confirmClear,
                            titleVisibility: .visible) {
            Button("Delete learned words", role: .destructive) { SharedFile.delete(SharedFile.learned) }
        }
    }
}

// MARK: - About

struct AboutView: View {
    var body: some View {
        List {
            Section("What's included") {
                ForEach(features, id: \.self) { Label($0, systemImage: "checkmark.circle").symbolRenderingMode(.multicolor) }
            }
            Section {
                ForEach(limits, id: \.0) { item in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.0).font(.body)
                        Text(item.1).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Not possible on iOS")
            } footer: {
                Text("These are restrictions Apple places on third-party keyboards.")
            }
        }
        .navigationTitle("About")
    }

    private let features = [
        "Glide typing with gesture trail", "Autocorrect with undo", "Suggestions and next-word prediction",
        "Learns your words, removable suggestions", "Personal dictionary with shortcuts",
        "Emoji with search, skin tones and recents", "Emoticons (kaomoji)", "Emoji suggestions while typing",
        "Clipboard with pinning", "Text editing tools", "One-handed mode and height control",
        "Space bar cursor and swipe-to-delete", "Long-press accents and symbols", "Number row",
        "QWERTY, QWERTZ, AZERTY, Dvorak, Colemak", "Themes, including iOS native", "Incognito mode",
    ]

    private let limits: [(String, String)] = [
        ("Voice typing", "Keyboards can't use the microphone. Use the dictation key iOS shows under the keyboard."),
        ("Selecting text", "Keyboards can move the cursor but can't create a selection."),
        ("Floating keyboard", "Keyboards can't leave the bottom of the screen on iPhone."),
        ("Secure fields", "iOS always switches to the system keyboard for passwords."),
        ("Clipboard history in the background", "The keyboard only sees the clipboard while it's open."),
    ]
}
