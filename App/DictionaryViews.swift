import SwiftUI

struct DictionaryView: View {
    @State private var entries: [PersonalEntry] = []
    @State private var learned: [(String, Int)] = []
    @State private var editing: PersonalEntry?
    @State private var adding = false
    @State private var search = ""

    var body: some View {
        List {
            Section {
                if entries.isEmpty {
                    ContentUnavailableView("No words yet", systemImage: "character.book.closed",
                                           description: Text("Add names, slang or shortcuts like “omw” → “On my way!”"))
                }
                ForEach(filteredEntries) { entry in
                    Button { editing = entry } label: {
                        LabeledContent(entry.word, value: entry.shortcut)
                            .foregroundStyle(.primary)
                    }
                }
                .onDelete { offsets in
                    let ids = offsets.map { filteredEntries[$0].id }
                    entries.removeAll { ids.contains($0.id) }
                    save()
                }
            } header: {
                Text("Personal dictionary")
            }

            if !learned.isEmpty {
                Section {
                    ForEach(filteredLearned, id: \.0) { item in
                        LabeledContent(item.0) { Text("\(item.1)×").monospacedDigit() }
                    }
                    .onDelete { offsets in
                        let words = offsets.map { filteredLearned[$0].0 }
                        var data = SharedFile.load(LearnedData.self, from: SharedFile.learned) ?? LearnedData()
                        for w in words { data.unigrams[w] = nil; data.blocked.insert(w) }
                        SharedFile.save(data, to: SharedFile.learned)
                        load()
                    }
                } header: {
                    Text("Learned from typing")
                } footer: {
                    Text("Swipe to forget a word.")
                }
            }
        }
        .searchable(text: $search)
        .navigationTitle("Dictionary")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { adding = true } label: { Label("Add word", systemImage: "plus") }
            }
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
        }
        .sheet(isPresented: $adding) {
            EntryEditor(entry: PersonalEntry(word: "")) { new in
                entries.append(new)
                save()
            }
        }
        .sheet(item: $editing) { entry in
            EntryEditor(entry: entry) { updated in
                if let i = entries.firstIndex(where: { $0.id == updated.id }) { entries[i] = updated }
                save()
            }
        }
        .onAppear(perform: load)
        .refreshable { load() }
    }

    private var filteredEntries: [PersonalEntry] {
        search.isEmpty ? entries : entries.filter { $0.word.localizedCaseInsensitiveContains(search) || $0.shortcut.localizedCaseInsensitiveContains(search) }
    }

    private var filteredLearned: [(String, Int)] {
        search.isEmpty ? learned : learned.filter { $0.0.localizedCaseInsensitiveContains(search) }
    }

    private func load() {
        entries = SharedFile.load([PersonalEntry].self, from: SharedFile.personal) ?? []
        let data = SharedFile.load(LearnedData.self, from: SharedFile.learned) ?? LearnedData()
        learned = data.unigrams.sorted { $0.value > $1.value }.prefix(200).map { ($0.key, $0.value) }
    }

    private func save() {
        SharedFile.save(entries.sorted { $0.word.localizedCaseInsensitiveCompare($1.word) == .orderedAscending },
                        to: SharedFile.personal)
        SettingsSync.publish()
        load()
    }
}

struct EntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var entry: PersonalEntry
    let onSave: (PersonalEntry) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Word or phrase", text: $entry.word)
                        .textInputAutocapitalization(.never)
                    TextField("Shortcut (optional)", text: $entry.shortcut)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } footer: {
                    Text("Type the shortcut and the phrase appears as a suggestion.")
                }
            }
            .navigationTitle(entry.word.isEmpty ? "Add word" : "Edit word")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        entry.word = entry.word.trimmingCharacters(in: .whitespaces)
                        entry.shortcut = entry.shortcut.trimmingCharacters(in: .whitespaces)
                        onSave(entry)
                        dismiss()
                    }
                    .disabled(entry.word.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct ClipboardSettingsView: View {
    @AppStorage(SettingKey.clipboard, store: AppGroup.defaults) private var enabled = true
    @AppStorage(SettingKey.clipboardRetention, store: AppGroup.defaults) private var retention = 168
    @State private var items: [ClipboardItem] = []
    @State private var showAutomationHelp = false

    var body: some View {
        List {
            Section {
                Toggle("Save everything I copy", isOn: $enabled)
                if enabled {
                    Picker("Keep unpinned items", selection: $retention) {
                        Text("1 hour").tag(1)
                        Text("1 day").tag(24)
                        Text("7 days").tag(168)
                        Text("30 days").tag(720)
                        Text("Forever").tag(0)
                    }
                }
            } footer: {
                Text("Up to 100 unpinned items. Pinned items are kept until you delete them.")
            }

            if enabled {
                Section {
                    // Apple's paste control reads the clipboard without the "Allow Paste" prompt.
                    PasteButton(payloadType: String.self) { strings in
                        Task { @MainActor in
                            for text in strings { ClipboardStore.add(text) }
                            ClipboardStore.markCurrentPasteboardSeen()
                            items = ClipboardStore.load()
                        }
                    }
                    .labelStyle(.titleAndIcon)
                    .buttonBorderShape(.capsule)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    Label("While the keyboard is open", systemImage: "keyboard")
                    Label("Whenever you open this app", systemImage: "arrow.up.forward.app")
                    Button {
                        showAutomationHelp = true
                    } label: {
                        Label("Everywhere else, with a Shortcuts automation", systemImage: "square.2.layers.3d")
                    }
                } header: {
                    Text("When copies are saved")
                } footer: {
                    Text("iOS only lets keyboards run while they're on screen. The automation catches the rest.")
                }

                Section {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        LabeledContent("Paste from Other Apps", value: "Set to Allow")
                    }
                } footer: {
                    Text("Without this, iOS blocks Flux from reading the clipboard on its own when you open the app.")
                }

                Section("Items") {
                    if items.isEmpty {
                        Text("Nothing saved yet").foregroundStyle(.secondary)
                    }
                    ForEach(items) { item in
                        HStack(spacing: 12) {
                            if item.isImage, let image = ClipboardStore.image(for: item) {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 56, height: 56)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            } else {
                                Text(item.text).lineLimit(2)
                            }
                            Spacer()
                            if item.pinned { Image(systemName: "pin.fill").foregroundStyle(.tint) }
                        }
                        .contextMenu {
                            if !item.isImage {
                                Button("Copy", systemImage: "doc.on.doc") {
                                    UIPasteboard.general.string = item.text
                                    ClipboardStore.markCurrentPasteboardSeen()
                                }
                            }
                        }
                        .swipeActions(edge: .leading) {
                            Button(item.pinned ? "Unpin" : "Pin", systemImage: item.pinned ? "pin.slash" : "pin") {
                                update { all in
                                    if let i = all.firstIndex(where: { $0.id == item.id }) { all[i].pinned.toggle() }
                                }
                            }
                            .tint(.orange)
                        }
                    }
                    .onDelete { offsets in
                        let ids = offsets.map { items[$0].id }
                        update { $0.removeAll { ids.contains($0.id) } }
                    }
                }
                if !items.isEmpty {
                    Section {
                        Button("Clear unpinned", role: .destructive) { update { $0.removeAll { !$0.pinned } } }
                    }
                }
            }
        }
        .navigationTitle("Clipboard")
        .onAppear { items = ClipboardStore.load() }
        .refreshable { items = ClipboardStore.load() }
        .sheet(isPresented: $showAutomationHelp) {
            NavigationStack { ClipboardAutomationHelp() }
        }
    }

    private func update(_ change: (inout [ClipboardItem]) -> Void) {
        var all = ClipboardStore.load()
        change(&all)
        ClipboardStore.save(all)
        items = ClipboardStore.load()
    }
}

/// Steps for a personal automation that saves the clipboard whenever you leave an app.
struct ClipboardAutomationHelp: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                Text("This saves what you copied each time you leave an app, without opening Flux.")
                    .foregroundStyle(.secondary)
            }
            Section("Set it up once") {
                step(1, "Open **Shortcuts** and go to **Automation**")
                step(2, "Tap **+** › **App**, choose the apps you copy from (or all), and select **Is Closed**")
                step(3, "Choose **Run Immediately**")
                step(4, "Add **Get Clipboard**, then **Save to Flux Clipboard** and set Content to **Clipboard**")
            }
            Section {
                Text("You can also run **Save Clipboard** from Siri, Spotlight, Back Tap or the Action button.")
            } footer: {
                Text("To avoid the “Allow Paste” prompt, go to Settings › Flux Keyboard › Paste from Other Apps › Allow.")
            }
            Section {
                Button {
                    if let url = URL(string: "shortcuts://") { UIApplication.shared.open(url) }
                } label: {
                    Text("Open Shortcuts").frame(maxWidth: .infinity)
                }
                .prominentGlassButton()
                .controlSize(.large)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        }
        .navigationTitle("Save Everywhere")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
        }
    }

    private func step(_ n: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(n)")
                .font(.footnote.weight(.bold))
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.accentColor.opacity(0.15)))
                .foregroundStyle(Color.accentColor)
            Text(text)
        }
    }
}
