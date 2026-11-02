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
        .modifier(SearchWhenNeeded(enabled: hasWords, text: $search))
        .navigationTitle("Dictionary")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { adding = true } label: { Label("Add word", systemImage: "plus") }
            }
            // Edit and search only appear once there's something to edit or search.
            if hasWords {
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
            }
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

    private var hasWords: Bool { !entries.isEmpty || !learned.isEmpty }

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
    @State private var confirmDelete = false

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
                } footer: {
                    Text("Saves what's on the clipboard now. Dimmed when there's nothing to paste.")
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                }

                Section {
                    Label("While the keyboard is open", systemImage: "keyboard")
                    Label("Whenever you open this app", systemImage: "arrow.up.forward.app")
                    Button {
                        showAutomationHelp = true
                    } label: {
                        Label("Anywhere else: double-tap the back of your iPhone", systemImage: "hand.tap")
                    }
                } header: {
                    Text("When copies are saved")
                } footer: {
                    Text("iOS only lets keyboards run while they're on screen. Back Tap saves a copy from any app in one gesture.")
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
                            if item.isImage {
                                ClipThumbnail(item: item)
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
                        Button("Delete All…", role: .destructive) { confirmDelete = true }
                    } footer: {
                        Text("Also clears the keyboard's clipboard the next time it opens.")
                    }
                }
            }
        }
        .navigationTitle("Clipboard")
        .confirmationDialog("Delete clipboard items?", isPresented: $confirmDelete, titleVisibility: .visible) {
            if items.contains(where: \.pinned) {
                Button("Delete Unpinned", role: .destructive) { deleteAll(keepPinned: true) }
                Button("Delete All, Including Pinned", role: .destructive) { deleteAll(keepPinned: false) }
            } else {
                Button("Delete All", role: .destructive) { deleteAll(keepPinned: false) }
            }
        }
        .onAppear {
            ClipboardStore.applyRemoteDeleteIfNeeded()
            items = ClipboardStore.load()
        }
        .refreshable { items = ClipboardStore.load() }
        .sheet(isPresented: $showAutomationHelp) {
            NavigationStack { ClipboardAutomationHelp() }
        }
    }

    private func deleteAll(keepPinned: Bool) {
        ClipboardStore.deleteAllEverywhere(keepPinned: keepPinned)
        items = ClipboardStore.load()
    }

    private func update(_ change: (inout [ClipboardItem]) -> Void) {
        var all = ClipboardStore.load()
        change(&all)
        ClipboardStore.save(all)
        items = ClipboardStore.load()
    }
}

/// One-time setup so a double-tap on the back of the iPhone saves the clipboard from any app.
struct ClipboardAutomationHelp: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Copy anything, then double-tap the back of your iPhone.", systemImage: "hand.tap.fill")
                        .font(.headline)
                    Text("Works in every app and needs no list of apps. Set it up once.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
            Section("1 · Make the shortcut") {
                step(1, "Open **Shortcuts** and tap **+**")
                step(2, "Add **Get Clipboard**")
                step(3, "Add **Save to Flux Clipboard**, and set Content to **Clipboard**")
                step(4, "Name it **Save Clipboard** and tap Done")
            }
            Section("2 · Put it on Back Tap") {
                step(1, "Settings › Accessibility › Touch › **Back Tap**")
                step(2, "Choose **Double Tap**, then **Save Clipboard** under Shortcuts")
            }
            Section {
                Label("Action button: Settings › Action Button › Shortcut › Save Clipboard", systemImage: "button.vertical.right.press")
                Label("Siri: “Save clipboard to Flux Keyboard”", systemImage: "mic")
            } header: {
                Text("Other ways to run it")
            } footer: {
                Text("If iOS asks to allow pasting each time, go to Settings › Apps › Shortcuts › Paste from Other Apps › Allow.")
            }
            Section {
                Button {
                    if let url = URL(string: "shortcuts://create-shortcut") { UIApplication.shared.open(url) }
                } label: {
                    Text("Open Shortcuts").frame(maxWidth: .infinity)
                }
                .prominentGlassButton()
                .controlSize(.large)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        }
        .navigationTitle("Save from Any App")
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


/// A search field only when there's a list worth searching.
private struct SearchWhenNeeded: ViewModifier {
    let enabled: Bool
    @Binding var text: String

    func body(content: Content) -> some View {
        if enabled { content.searchable(text: $text) } else { content }
    }
}

/// A clipboard image as a small thumbnail, read off the main thread (full images are up to 1200 px).
private struct ClipThumbnail: View {
    let item: ClipboardItem
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Color.secondary.opacity(0.15)
            }
        }
        .frame(width: 56, height: 56)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .task(id: item.id) {
            image = ClipboardStore.cachedThumbnail(for: item)
            guard image == nil else { return }
            ClipboardStore.loadThumbnail(for: item, maxSide: 168) { image = $0 }
        }
    }
}
