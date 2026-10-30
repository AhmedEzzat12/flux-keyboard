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
    @State private var items: [ClipboardItem] = []

    var body: some View {
        List {
            Section {
                Toggle("Clipboard", isOn: $enabled)
            } footer: {
                Text("Saves text you copy while the keyboard is open. Unpinned items are removed after an hour.")
            }
            if enabled {
                Section("Items") {
                    if items.isEmpty {
                        Text("Nothing saved yet").foregroundStyle(.secondary)
                    }
                    ForEach(items) { item in
                        HStack {
                            Text(item.text).lineLimit(2)
                            Spacer()
                            if item.pinned { Image(systemName: "pin.fill").foregroundStyle(.tint) }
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
    }

    private func update(_ change: (inout [ClipboardItem]) -> Void) {
        var all = ClipboardStore.load()
        change(&all)
        ClipboardStore.save(all)
        items = ClipboardStore.load()
    }
}
