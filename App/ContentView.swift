import SwiftUI

struct ContentView: View {
    @State private var tryText = ""
    @State private var path = NavigationPath()
    @State private var showFullAccess = false
    @State private var showPastePermission = false
    @AppStorage("fullAccessHintDismissed") private var hintDismissed = false
    @FocusState private var tryFocused: Bool
    @StateObject private var status = SetupStatus()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if !status.keyboardAdded {
                    Section {
                        SetupCard()
                    }
                }

                Section {
                    TextField("Type here to test the keyboard", text: $tryText, axis: .vertical)
                        .lineLimit(3...6)
                        .focused($tryFocused)
                } header: {
                    Text("Try it")
                } footer: {
                    if status.keyboardAdded && !status.fullAccessConfirmed && !hintDismissed {
                        FullAccessHint(onOpen: { showFullAccess = true }, onDismiss: { hintDismissed = true })
                    }
                }

                Section {
                    row(.languages, "Languages", "globe", .blue)
                    row(.preferences, "Preferences", "slider.horizontal.3", .gray)
                    row(.theme, "Theme", "paintpalette.fill", .purple)
                    row(.correction, "Text correction", "textformat.abc.dottedunderline", .orange)
                    row(.glide, "Glide typing", "scribble.variable", .teal)
                }

                Section {
                    row(.autofill, "AutoFill", "person.text.rectangle.fill", .green)
                    row(.dictionary, "Dictionary", "character.book.closed.fill", .brown)
                    row(.clipboard, "Clipboard", "list.clipboard.fill", .indigo)
                    row(.privacy, "Privacy", "hand.raised.fill", .blue)
                }

                Section {
                    row(.about, "About & iOS limits", "info.circle.fill", .gray)
                }
            }
            .navigationTitle("Flux Keyboard")
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .languages: LanguagesView()
                case .preferences: PreferencesView()
                case .theme: ThemeView()
                case .correction: TextCorrectionView()
                case .glide: GlideView()
                case .autofill: AutoFillView()
                case .dictionary: DictionaryView()
                case .clipboard: ClipboardSettingsView()
                case .privacy: PrivacyView()
                case .fullAccess: FullAccessView(status: status)
                case .about: AboutView()
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .sheet(isPresented: $showPastePermission) {
                PastePermissionSheet().presentationDetents([.medium])
            }
            .sheet(isPresented: $showFullAccess) {
                NavigationStack { FullAccessView(status: status) }
                    .presentationDetents([.large])
            }
        }
        .onOpenURL { url in
            switch url.host {
            case "fullaccess": showFullAccess = true
            case "pastepermission": showPastePermission = true
            case "autofill": path = NavigationPath([Route.autofill])
            default: path = NavigationPath([Route.preferences])
            }
        }
        .task {
            // Wait until the app is frontmost; iOS refuses clipboard reads before that.
            try? await Task.sleep(for: .milliseconds(600))
            captureClipboard()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                status.refresh()
                captureClipboard()
            }
        }
    }

    /// Catch anything copied while the keyboard wasn't on screen.
    private func captureClipboard() {
        if AppGroup.defaults.bool(forKey: SettingKey.clipboard) { ClipboardStore.captureIfChanged() }
    }

    /// Settings-style row with a colored rounded-square icon.
    private func row(_ route: Route, _ title: String, _ symbol: String, _ color: Color) -> some View {
        NavigationLink(value: route) {
            Label {
                Text(title)
            } icon: {
                // Wide symbols (Abc) scale down to sit inside the tile like Settings icons.
                Image(systemName: symbol)
                    .resizable()
                    .scaledToFit()
                    .fontWeight(.semibold)
                    .foregroundStyle(.white)
                    .frame(width: 18, height: 18)
                    .frame(width: 29, height: 29)
                    .background(color.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
        }
    }
}

enum Route: Hashable {
    case languages, preferences, theme, correction, glide, autofill, dictionary, clipboard, privacy, fullAccess, about
}

/// What the app can tell about the keyboard's setup.
final class SetupStatus: ObservableObject {
    @Published var keyboardAdded = false
    @Published var fullAccessConfirmed = false

    init() { refresh() }

    func refresh() {
        // iOS lists enabled keyboards (by bundle ID) in the global AppleKeyboards preference.
        let keyboards = UserDefaults.standard.array(forKey: "AppleKeyboards") as? [String] ?? []
        keyboardAdded = keyboards.contains { $0.hasPrefix("com.zod.flux") }
        // The keyboard records this in the shared container, which it can only reach with Full Access.
        fullAccessConfirmed = AppGroup.defaults.double(forKey: SettingKey.fullAccessSeen) > 0
    }

    var isComplete: Bool { keyboardAdded && fullAccessConfirmed }
}

/// Shown only until the keyboard has been added.
struct SetupCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Add Flux").font(.headline)
            Text("Settings › Flux Keyboard › Keyboards › turn on Flux.")
                .font(.subheadline).foregroundStyle(.secondary)
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            } label: {
                Text("Open Settings").frame(maxWidth: .infinity)
            }
            .prominentGlassButton()
            .controlSize(.large)
        }
        .padding(.vertical, 4)
    }
}

/// One quiet line under the test field; gone once Full Access is on or dismissed.
struct FullAccessHint: View {
    var onOpen: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "lock")
            Button("Allow Full Access for haptics and clipboard", action: onOpen)
                .buttonStyle(.plain)
                .underline()
            Spacer(minLength: 4)
            Button(action: onDismiss) {
                Image(systemName: "xmark").font(.caption2.weight(.semibold))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .padding(.top, 4)
    }
}

struct FullAccessView: View {
    @ObservedObject var status: SetupStatus
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                VStack(spacing: 12) {
                    Image(systemName: status.fullAccessConfirmed ? "lock.open.fill" : "lock.fill")
                        .font(.system(size: 44, weight: .medium))
                        .foregroundStyle(status.fullAccessConfirmed ? .green : .accentColor)
                        .frame(width: 84, height: 84)
                        .glassBackground(cornerRadius: 42)
                    Text(status.fullAccessConfirmed ? "Full Access is on" : "Allow Full Access")
                        .font(.title2.weight(.bold))
                    Text("iOS asks for this before a keyboard can vibrate, read the clipboard, or share settings with this app.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
            }

            Section("What it turns on") {
                Label("Haptic feedback on every key", systemImage: "iphone.radiowaves.left.and.right")
                Label("Clipboard history and Paste", systemImage: "list.clipboard")
                Label("Settings, themes and dictionary from this app", systemImage: "arrow.triangle.2.circlepath")
            }

            Section {
                Label("Nothing you type leaves your iPhone", systemImage: "checkmark.shield")
                Label("No network requests, no analytics", systemImage: "wifi.slash")
            } header: {
                Text("Privacy")
            } footer: {
                Text("iOS shows the same warning for every third-party keyboard.")
            }

            Section("How to turn it on") {
                Text("1. Tap **Open Settings** below")
                Text("2. Tap **Keyboards**, then **Flux**")
                Text("3. Turn on **Allow Full Access**")
            }

            Section {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                } label: {
                    Text("Open Settings").frame(maxWidth: .infinity)
                }
                .prominentGlassButton()
                .controlSize(.large)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        }
        .navigationTitle("Full Access")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { status.refresh() }
    }
}

/// Explains the one setting that lets Flux read what you copy.
struct PastePermissionSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 36, weight: .medium))
                .foregroundStyle(.tint)
                .frame(width: 72, height: 72)
                .glassBackground(cornerRadius: 36)
            Text("Paste what you copy").font(.title2.weight(.bold))
            Text("iOS hides the clipboard from Flux until you allow it. Then the last thing you copy shows above the keys, ready to paste.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Label("Settings › Flux Keyboard › Paste from Other Apps › **Allow**", systemImage: "gearshape")
                .font(.footnote)
                .padding(12)
                .frame(maxWidth: .infinity)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                dismiss()
            } label: {
                Text("Open Settings").frame(maxWidth: .infinity)
            }
            .prominentGlassButton()
            .controlSize(.large)
        }
        .padding(24)
    }
}

// MARK: - Languages

struct LanguagesView: View {
    @AppStorage(SettingKey.languages, store: AppGroup.defaults) private var languages = "en,ar"
    @AppStorage(SettingKey.arabicDigits, store: AppGroup.defaults) private var arabicDigits = true

    private var enabled: [KeyboardLanguage] { KeyboardSettings.parseLanguages(languages) }

    var body: some View {
        Form {
            Section {
                ForEach(KeyboardLanguage.allCases) { lang in
                    Toggle(isOn: binding(for: lang)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(lang.name)
                            // Only when the native name differs ("العربية" / Arabic, not "English" twice).
                            if lang.englishName != lang.name {
                                Text(lang.englishName).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .disabled(enabled == [lang])
                }
            } header: {
                Text("Keyboard languages")
            } footer: {
                Text("With more than one language, the key beside 123 switches between them. It shows the language it switches to, like “ع” or “EN”.")
            }

            if enabled.contains(.arabic) {
                Section {
                    Toggle("Arabic-Indic digits (١٢٣)", isOn: $arabicDigits)
                } header: {
                    Text("Arabic")
                } footer: {
                    Text("Used on the Arabic number row and symbols page. Long press any digit for the other form.")
                }
            }
        }
        .navigationTitle("Languages")
    }

    private func binding(for lang: KeyboardLanguage) -> Binding<Bool> {
        Binding {
            enabled.contains(lang)
        } set: { on in
            var list = enabled.filter { $0 != lang }
            if on { list.append(lang) }
            let ordered = KeyboardLanguage.allCases.filter { list.contains($0) }
            languages = ordered.map(\.rawValue).joined(separator: ",")
        }
    }
}

// MARK: - Glass helpers

extension View {
    @ViewBuilder func prominentGlassButton() -> some View {
        if #available(iOS 26.0, *) { buttonStyle(.glassProminent) } else { buttonStyle(.borderedProminent) }
    }

    @ViewBuilder func glassButton() -> some View {
        if #available(iOS 26.0, *) { buttonStyle(.glass) } else { buttonStyle(.bordered) }
    }

    @ViewBuilder func glassBackground(cornerRadius: CGFloat) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }
}

// MARK: - Preferences

struct PreferencesView: View {
    @AppStorage(SettingKey.numberRow, store: AppGroup.defaults) private var numberRow = false
    @AppStorage(SettingKey.numberRowSize, store: AppGroup.defaults) private var numberRowSize = NumberRowSize.compact.rawValue
    @AppStorage(SettingKey.emojiKey, store: AppGroup.defaults) private var emojiKey = true
    @AppStorage(SettingKey.symbolHints, store: AppGroup.defaults) private var symbolHints = true
    @AppStorage(SettingKey.keyPopup, store: AppGroup.defaults) private var keyPopup = true
    @AppStorage(SettingKey.selectAllShortcut, store: AppGroup.defaults) private var selectAllShortcut = true
    @AppStorage(SettingKey.sound, store: AppGroup.defaults) private var sound = false
    @AppStorage(SettingKey.animations, store: AppGroup.defaults) private var animations = false
    @AppStorage(SettingKey.haptics, store: AppGroup.defaults) private var haptics = true
    @AppStorage(SettingKey.hapticStrength, store: AppGroup.defaults) private var hapticStrength = 0
    @AppStorage(SettingKey.longPressDelay, store: AppGroup.defaults) private var longPressDelay = 0.3
    @AppStorage(SettingKey.heightScale, store: AppGroup.defaults) private var heightScale = 1.0
    @AppStorage(SettingKey.keyTextScale, store: AppGroup.defaults) private var keyTextScale = 1.0
    @AppStorage(SettingKey.keyWidthScale, store: AppGroup.defaults) private var keyWidthScale = 1.0
    @AppStorage(SettingKey.layout, store: AppGroup.defaults) private var layout = KeyboardLayoutID.qwerty.rawValue
    @AppStorage(SettingKey.oneHanded, store: AppGroup.defaults) private var oneHanded = OneHandedMode.off.rawValue

    var body: some View {
        Form {
            Section("Keys") {
                Picker("Layout", selection: $layout) {
                    ForEach(KeyboardLayoutID.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Toggle("Number row", isOn: $numberRow)
                if numberRow {
                    Picker("Number row size", selection: $numberRowSize) {
                        ForEach(NumberRowSize.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                }
                Toggle("Show emoji switch key", isOn: $emojiKey)
                Toggle("Long press for symbols", isOn: $symbolHints)
                Toggle("Popup on key press", isOn: $keyPopup)
                Picker("One-handed mode", selection: $oneHanded) {
                    Text("Off").tag(OneHandedMode.off.rawValue)
                    Text("Left").tag(OneHandedMode.left.rawValue)
                    Text("Right").tag(OneHandedMode.right.rawValue)
                }
            }

            Section {
                Toggle(isOn: $selectAllShortcut) {
                    Label("Select all button", systemImage: "selection.pin.in.out")
                }
            } header: {
                Text("Toolbar")
            } footer: {
                Text("Adds Select all to the toolbar above the keys and to the Tools menu. It selects all the text in the field and opens Text editing, for Copy, Cut, Delete or Paste.")
            }

            Section {
                KeySizePreview(heightScale: heightScale, widthScale: keyWidthScale, textScale: keyTextScale,
                               numberRow: numberRow ? NumberRowSize(rawValue: numberRowSize) ?? .compact : nil)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                LabeledContent("Key height") {
                    Text(heightScale, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                }
                Slider(value: $heightScale, in: KeySize.heightRange, step: 0.05) {
                    Text("Key height")
                } minimumValueLabel: {
                    Image(systemName: "rectangle.compress.vertical")
                } maximumValueLabel: {
                    Image(systemName: "rectangle.expand.vertical")
                }
                LabeledContent("Key width") {
                    Text(keyWidthScale, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                }
                Slider(value: $keyWidthScale, in: KeySize.widthRange, step: 0.05) {
                    Text("Key width")
                } minimumValueLabel: {
                    Image(systemName: "rectangle.compress.vertical").rotationEffect(.degrees(90))
                } maximumValueLabel: {
                    Image(systemName: "rectangle.expand.vertical").rotationEffect(.degrees(90))
                }
                LabeledContent("Key text size") {
                    Text(keyTextScale, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                }
                Slider(value: $keyTextScale, in: KeySize.textRange, step: 0.05) {
                    Text("Key text size")
                } minimumValueLabel: {
                    Image(systemName: "textformat.size.smaller")
                } maximumValueLabel: {
                    Image(systemName: "textformat.size.larger")
                }
                Button("Reset to Default Size", systemImage: "arrow.counterclockwise") {
                    withAnimation {
                        heightScale = 1.0
                        keyWidthScale = 1.0
                        keyTextScale = 1.0
                    }
                }
                .disabled([heightScale, keyWidthScale, keyTextScale].allSatisfy { abs($0 - 1) < 0.001 })
            } header: {
                Text("Key size")
            } footer: {
                Text("The preview follows the sliders. If the keyboard is open, it updates within a second.")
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
                Toggle("Animations", isOn: $animations)
            } footer: {
                Text("Key presses, popups and panels animate. Always off when Reduce Motion is on.")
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

/// The keyboard drawn at the chosen size (same row height, key gaps and text sizes as the real one),
/// so the sliders show their effect while dragging.
private struct KeySizePreview: View {
    let heightScale: Double
    let widthScale: Double
    let textScale: Double
    /// The number row's size when it's turned on, like on the real keyboard.
    var numberRow: NumberRowSize? = nil
    @Environment(\.colorScheme) private var scheme

    private var rowHeight: CGFloat { (54 * heightScale).rounded() }
    private let stripHeight: CGFloat = 46
    private var numberRowHeight: CGFloat { numberRow.map { (rowHeight * $0.scale).rounded() } ?? 0 }
    private var totalHeight: CGFloat { stripHeight + numberRowHeight + rowHeight * 4 + 4 }

    private struct PKey: Identifiable {
        let id = UUID()
        var label: String = ""
        var symbol: String? = nil
        var width: CGFloat = 1
        var special = false
        var accent = false
    }

    private var rows: [[PKey]] {
        let letters = ["qwertyuiop", "asdfghjkl", "zxcvbnm"].map { $0.map { PKey(label: String($0)) } }
        let digits = numberRow == nil ? [] : [Array("1234567890").map { PKey(label: String($0)) }]
        return digits + [
            letters[0],
            letters[1],
            [PKey(symbol: "shift", width: 1.5, special: true)] + letters[2] + [PKey(symbol: "delete.left", width: 1.5, special: true)],
            [PKey(label: "123", width: 1.5, special: true), PKey(label: "ع", special: true),
             PKey(symbol: "face.smiling", special: true), PKey(label: "space", width: 4, special: false),
             PKey(label: ".", special: true), PKey(symbol: "return.left", width: 1.5, special: true, accent: true)],
        ]
    }

    var body: some View {
        GeometryReader { geo in
            let area = geo.size.width - 6.5
            VStack(spacing: 0) {
                HStack(spacing: 22) {
                    ForEach(["square.grid.2x2", "square.and.pencil", "text.badge.checkmark", "face.smiling", "list.clipboard"], id: \.self) {
                        Image(systemName: $0)
                    }
                    Spacer()
                    Image(systemName: "keyboard.chevron.compact.down")
                }
                .font(.system(size: 17))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .frame(height: stripHeight)
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    let units = max(row.reduce(0) { $0 + $1.width }, 10)
                    let height = numberRow != nil && index == 0 ? numberRowHeight : rowHeight
                    HStack(spacing: 0) {
                        ForEach(row) { key in keyView(key, width: area / units * key.width, rowHeight: height) }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 3.25)
        }
        .frame(height: totalHeight)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityHidden(true)
        .animation(.snappy(duration: 0.18), value: heightScale)
        .animation(.snappy(duration: 0.18), value: textScale)
        .animation(.snappy(duration: 0.18), value: widthScale)
        .animation(.snappy(duration: 0.18), value: numberRow)
    }

    private func keyView(_ key: PKey, width: CGFloat, rowHeight: CGFloat) -> some View {
        let v: CGFloat = rowHeight > 48 ? 5.5 : 4
        let capHeight = rowHeight - v * 2
        let fill: Color = key.accent ? .accentColor
            : key.special ? Color(.systemGray3) : (scheme == .dark ? Color(white: 0.42) : .white)
        let isLetter = key.symbol == nil && key.label.count == 1 && key.label != "."
        let base: CGFloat = key.symbol != nil ? 19 : (isLetter ? 25.5 : 16.5)
        var size = min(base * textScale, capHeight * 0.82)
        // Short (compact) number row: smaller digits, like the keyboard.
        if capHeight < 36, isLetter { size = min(size, 20 * textScale) }
        if isLetter {
            let capWidth = width - KeySize.horizontalInset(slotWidth: width, widthScale: widthScale) * 2
            size = min(size, (capWidth - 4) / 0.95)
        }
        return ZStack {
            RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                .fill(fill)
                .shadow(color: .black.opacity(key.special ? 0 : 0.15), radius: 0, x: 0, y: 1)
            Group {
                if let symbol = key.symbol {
                    Image(systemName: symbol).font(.system(size: size))
                } else {
                    Text(key.label).font(.system(size: size))
                        .lineLimit(1)
                        .minimumScaleFactor(isLetter ? 1 : 0.5)
                        .padding(.horizontal, 2)
                }
            }
            .foregroundStyle(key.accent ? Color.white : Color.primary)
        }
        .padding(.horizontal, KeySize.horizontalInset(slotWidth: width, widthScale: widthScale))
        .padding(.vertical, v)
        .frame(width: width, height: rowHeight)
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
        .background(theme.isNative ? Color(uiColor: theme.isDark ? UIColor(white: 0.17, alpha: 1) : UIColor(red: 0.86, green: 0.87, blue: 0.9, alpha: 1)) : Color(theme.background),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
            Button("Delete learned words", role: .destructive) {
                SharedFile.learnedFiles.forEach(SharedFile.delete)
                // The keyboard keeps its own copy without an App Group; this tells it to clear that too.
                AppGroup.defaults.set(Date().timeIntervalSince1970, forKey: SettingKey.learnedResetAt)
            }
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
        "English and Arabic, with Arabic-Indic digits", "Glide typing with gesture trail", "Autocorrect with undo",
        "Suggestions and next-word prediction", "Learns your words, removable suggestions",
        "Personal dictionary with shortcuts",
        "Write: describe it, get a draft (Apple Intelligence)", "Proofread and rewrite tones (Apple Intelligence)",
        "AutoFill for your details", "Saved cards, unlocked with Face ID",
        "Emoji with search, skin tones and recents", "Emoticons (kaomoji)", "Emoji suggestions while typing",
        "Clipboard history with pinning and last-copied suggestion", "Text editing tools",
        "One-handed mode and height control", "Space bar cursor and swipe-to-delete",
        "Long-press accents and symbols", "Number row in three sizes",
        "QWERTY, QWERTZ, AZERTY, Dvorak, Colemak", "Themes, including iOS glass", "Animations you can turn off",
        "Incognito mode",
    ]

    private let limits: [(String, String)] = [
        ("Voice typing", "Keyboards can't use the microphone. Use the dictation key iOS shows under the keyboard."),
        ("Selecting text", "Keyboards can move the cursor but can't create a selection."),
        ("Floating keyboard", "Keyboards can't leave the bottom of the screen on iPhone."),
        ("Secure fields", "iOS always switches to the system keyboard for passwords."),
        ("Clipboard history in the background", "The keyboard only sees the clipboard while it's open."),
    ]
}
