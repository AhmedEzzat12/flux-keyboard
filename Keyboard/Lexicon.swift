import UIKit

struct SuggestionSet {
    var typed: String
    var candidates: [String]      // Best first, already cased like the typed word
    var autocorrect: String?      // Applied on the next space/punctuation
    var emoji: String?
    var isKnown = false           // The typed word is a real word
}

/// Word knowledge for corrections, completions, predictions and glide typing.
final class Lexicon {
    static let shared = Lexicon(language: .english)
    static let arabic = Lexicon(language: .arabic)

    static func forLanguage(_ language: KeyboardLanguage) -> Lexicon {
        language == .arabic ? arabic : shared
    }

    let language: KeyboardLanguage
    let proximity: Proximity
    private let learnedFile: String
    private let checkerAvailable: Bool

    init(language: KeyboardLanguage) {
        self.language = language
        proximity = Proximity(rows: LayoutBuilder.letterRows(.qwerty, language: language))
        learnedFile = language == .english ? SharedFile.learned : "learned-words-\(language.rawValue).json"
        checkerAvailable = UITextChecker.availableLanguages.contains { $0.hasPrefix(language.rawValue) }
    }

    private(set) var ranked: [String] = []
    private var rank: [String: Int] = [:]
    /// Apostrophe-free key -> preferred spelling ("dont" -> "don't").
    private var contractionKeys: [String: String] = [:]
    /// Dictionary words by first letter, with their lowercased and apostrophe-free forms precomputed.
    private struct Entry {
        let word: String
        let lower: String
        let key: String
        let length: Int
    }
    private var byFirst: [Character: [Entry]] = [:]
    private(set) var learned = LearnedData()
    private var personal: [PersonalEntry] = []
    private var systemShortcuts: [String: String] = [:]
    private var supplementaryWords: Set<String> = []
    private let checker = UITextChecker()
    private var unsavedChanges = 0
    private var loaded = false
    /// Loading starts on a background queue at launch; the first lookup waits for it instead of racing it.
    private let loadLock = NSLock()
    /// Spell checker answers per word. They don't depend on what the user has learned, so they never go stale.
    private var knownCache: [String: Bool] = [:]
    private var guessCache: [String: [String]] = [:]
    private var completionCache: [String: [String]] = [:]
    var blockOffensive = true

    static let offensive: Set<String> = ["fuck", "fucking", "fucked", "shit", "bitch", "cunt", "asshole",
                                         "bastard", "dick", "pussy", "slut", "whore", "motherfucker"]

    // Typed without the apostrophe, these are always corrected.
    private static let forcedContractions = [
        "dont", "cant", "wont", "im", "ive", "youre", "theyre", "isnt", "doesnt", "didnt", "wasnt", "werent",
        "couldnt", "wouldnt", "shouldnt", "hasnt", "havent", "hadnt", "thats", "whats", "theres", "heres",
        "youve", "youll", "itll", "wouldve", "couldve", "shouldve", "arent", "aint", "hes", "shes", "weve",
        "theyve", "theyll", "youd", "wheres", "whos", "hows", "yall", "lets",
    ]

    /// Words "lets" follows when it means "let's" ("so lets go"). Elsewhere it's the verb ("he lets me").
    private static let beforeLets: Set<String> = ["so", "now", "ok", "okay", "then", "and", "but", "please", "yes", "yeah",
                                                  "hey", "hi", "guys", "well", "cool", "great", "alright"]

    private func isForcedContraction(_ lower: String, previous: String?) -> Bool {
        guard language == .english, Self.forcedContractions.contains(lower) else { return false }
        guard lower == "lets", let previous else { return true }
        return Self.beforeLets.contains(previous.lowercased())
    }

    /// Everyday online words the system dictionary doesn't have.
    private static let casual: Set<String> = ["ngl", "gg", "fyi", "irl", "tldr", "fomo", "imo", "imho", "ikr"]

    private static let brands = ["github": "GitHub", "chatgpt": "ChatGPT", "youtube": "YouTube", "whatsapp": "WhatsApp",
                                 "tiktok": "TikTok", "linkedin": "LinkedIn", "paypal": "PayPal", "iphone": "iPhone",
                                 "ipad": "iPad", "macbook": "MacBook", "airpods": "AirPods", "facetime": "FaceTime"]

    /// The capitalised form of a name typed in lowercase ("cairo" -> "Cairo"): the dictionary only knows it
    /// with a capital. Ignores learning, which stores words in lowercase.
    private func properName(for typed: String) -> String? {
        guard language == .english, checkerAvailable, typed.count >= 3, rank[typed] == nil, !Self.casual.contains(typed),
              typed.allSatisfy({ $0.isLetter && $0.isLowercase }), !Self.forcedContractions.contains(typed) else { return nil }
        let name = typed.prefix(1).uppercased() + typed.dropFirst()
        return !dictionaryKnows(typed) && dictionaryKnows(name) ? name : nil
    }

    /// Codes, acronyms and names aren't misspellings: "h2o", "NASA", "iPhone", "McDonald".
    static func looksDeliberate(_ word: String) -> Bool {
        word.contains(where: \.isNumber) || word.dropFirst().contains(where: \.isUppercase)
    }

    /// True when the word ending `before` is part of a handle, tag, link, path or address
    /// ("@sara", "#tbt", "example.co", "me@site"), which must be left exactly as typed.
    static func isInsideAddress(_ before: String) -> Bool {
        guard let token = before.split(whereSeparator: \.isWhitespace).last, before.last?.isWhitespace == false else { return false }
        if token.contains(where: { "@#/\\_~".contains($0) }) || token.lowercased().hasPrefix("www.") { return true }
        // A dot straight after a letter or digit and before this word: "example.co", but not "...so" or "end. So".
        var afterDot = false
        for c in token.reversed() {
            if afterDot { return c.isLetter || c.isNumber }
            if c == "." { afterDot = true } else if !(c.isLetter || c.isNumber || c == "'" || c == "’") { return false }
        }
        return false
    }

    func loadIfNeeded() {
        loadLock.lock()
        defer { loadLock.unlock() }
        guard !loaded else { return }
        let source = language == .arabic ? ArabicData.ranked : WordList.ranked
        ranked = source.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init)
        for (i, w) in ranked.enumerated() {
            let lower = w.lowercased()
            guard rank[lower] == nil else { continue }
            rank[lower] = i
            let key = lower.replacingOccurrences(of: "'", with: "")
            if key != lower { contractionKeys[key] = w }
            if let f = lower.first { byFirst[f, default: []].append(Entry(word: w, lower: lower, key: key, length: w.count)) }
        }
        readUserData()
        loaded = true
    }

    /// Apple's spell checker loads its dictionaries on first use (200 ms+), so touch every call we make
    /// once in the background. Uses its own checker instance; the system shares the loaded data.
    func warmUpChecker() {
        guard checkerAvailable else { return }
        let warm = UITextChecker()
        let lang = language.checkerLanguage
        let sample = language == .arabic ? "مرحب" : "thi"
        let range = NSRange(location: 0, length: (sample as NSString).length)
        _ = warm.rangeOfMisspelledWord(in: sample, range: range, startingAt: 0, wrap: false, language: lang)
        _ = warm.completions(forPartialWordRange: range, in: sample, language: lang)
        _ = warm.guesses(forWordRange: range, in: sample, language: lang)
    }

    /// True once the word list is ready. Checking never waits for the background load.
    var isLoaded: Bool {
        guard loadLock.try() else { return false }   // Still loading on the background queue.
        defer { loadLock.unlock() }
        return loaded
    }

    /// Re-reads learned words and the personal dictionary, but only files that changed since the last read
    /// (the keyboard process usually survives between openings, so this is normally free).
    func reloadUserData() {
        loadLock.lock()
        defer { loadLock.unlock() }
        readUserData()
    }

    private var readStamps: [String: Date] = [:]

    private func changedSinceLastRead(_ name: String) -> Bool {
        let stamp = (try? FileManager.default.attributesOfItem(atPath: SharedFile.url(name).path))?[.modificationDate] as? Date
            ?? .distantPast
        defer { readStamps[name] = stamp }
        return readStamps[name] != stamp
    }

    private func readUserData() {
        // Unsaved learning lives only in memory; never replace it with an older file.
        if unsavedChanges == 0, changedSinceLastRead(learnedFile) {
            learned = SharedFile.load(LearnedData.self, from: learnedFile) ?? LearnedData()
        }
        if changedSinceLastRead(SharedFile.personal) {
            personal = SharedFile.load([PersonalEntry].self, from: SharedFile.personal) ?? []
        }
    }

    func addSupplementary(_ lexicon: UILexicon) {
        for entry in lexicon.entries {
            let input = entry.userInput, doc = entry.documentText
            if input.lowercased() != doc.lowercased() {
                systemShortcuts[input.lowercased()] = doc
            } else {
                supplementaryWords.insert(doc.lowercased())
            }
        }
    }

    // MARK: Scoring

    /// Log-probability-like score; higher is more likely.
    func score(_ word: String, previous: String? = nil) -> Double {
        let lower = word.lowercased()
        var s: Double
        if let r = rank[lower] {
            s = -log(Double(r) + 60)
        } else if personal.contains(where: { $0.word.lowercased() == lower }) || supplementaryWords.contains(lower) {
            s = -log(400)
        } else {
            s = -log(30000)
        }
        if let c = learned.unigrams[lower] { s += log(1 + Double(c)) * 0.9 }
        if let prev = previous?.lowercased() {
            if let c = learned.bigrams[prev]?[lower] { s += log(1 + Double(c)) * 1.6 }
            if let list = bigramTable[prev], let i = list.firstIndex(of: lower) { s += 2.2 - Double(i) * 0.25 }
        }
        return s
    }

    private var bigramTable: [String: [String]] { language == .arabic ? ArabicData.bigrams : Bigrams.table }

    func isBlocked(_ word: String) -> Bool {
        let lower = word.lowercased()
        return learned.blocked.contains(lower) || (blockOffensive && Self.offensive.contains(lower))
    }

    func isKnown(_ word: String) -> Bool {
        loadIfNeeded()
        let lower = word.lowercased()
        if rank[lower] != nil || supplementaryWords.contains(lower) || Self.casual.contains(lower) { return true }
        if (learned.unigrams[lower] ?? 0) >= 2 { return true }
        if personal.contains(where: { $0.word.lowercased() == lower }) { return true }
        if language == .english && lower != "lets" && Self.forcedContractions.contains(lower) { return false }
        // Without a system dictionary we can't tell; treat unknown words as fine so we don't over-correct.
        guard checkerAvailable else { return true }
        return dictionaryKnows(word)
    }

    /// Apple's spell checker alone, ignoring anything learned.
    private func dictionaryKnows(_ word: String) -> Bool {
        if let cached = knownCache[word] { return cached }
        let range = NSRange(location: 0, length: (word as NSString).length)
        let miss = checker.rangeOfMisspelledWord(in: word, range: range, startingAt: 0, wrap: false,
                                                 language: language.checkerLanguage)
        let known = miss.location == NSNotFound
        Self.remember(known, for: word, in: &knownCache)
        return known
    }

    /// Small bounded caches: cleared when full, which is rare and cheap compared with the checker calls they save.
    private static func remember<V>(_ value: V, for key: String, in cache: inout [String: V]) {
        if cache.count > 400 { cache.removeAll(keepingCapacity: true) }
        cache[key] = value
    }

    private func checkerCompletions(_ lower: String) -> [String] {
        if let cached = completionCache[lower] { return cached }
        let range = NSRange(location: 0, length: (lower as NSString).length)
        let list = Array((checker.completions(forPartialWordRange: range, in: lower, language: language.checkerLanguage) ?? []).prefix(5))
        Self.remember(list, for: lower, in: &completionCache)
        return list
    }

    private func checkerGuesses(_ lower: String) -> [String] {
        if let cached = guessCache[lower] { return cached }
        let range = NSRange(location: 0, length: (lower as NSString).length)
        let list = (checker.guesses(forWordRange: range, in: lower, language: language.checkerLanguage) ?? [])
            .filter { $0.allSatisfy { $0.isLetter || $0 == "'" } && !$0.hasSuffix("'s") }.prefix(4)
        Self.remember(Array(list), for: lower, in: &guessCache)
        return Array(list)
    }

    // MARK: Suggestions

    func shortcut(for typed: String) -> String? {
        let lower = typed.lowercased()
        if let p = personal.first(where: { !$0.shortcut.isEmpty && $0.shortcut.lowercased() == lower }) { return p.word }
        return systemShortcuts[lower]
    }

    func suggestions(for typed: String, previous: String?) -> SuggestionSet {
        loadIfNeeded()
        let lower = typed.lowercased()
        var scored: [String: Double] = [:]
        func offer(_ w: String, _ s: Double) {
            let k = w.lowercased()
            guard k != lower, !isBlocked(k) else { return }
            if s > (scored[k] ?? -.infinity) { scored[k] = s }
        }

        let length = lower.count

        // Completions
        if let first = lower.first {
            var found = 0
            for e in byFirst[first] ?? [] where e.length > length && e.lower.hasPrefix(lower) {
                offer(e.word, score(e.word, previous: previous) - 0.15 * Double(e.length - length))
                found += 1
                if found > 40 { break }
            }
        }
        for (w, c) in learned.unigrams where c >= 2 && w.count > length && w.hasPrefix(lower) {
            offer(w, score(w, previous: previous))
        }
        for p in personal where p.word.lowercased().hasPrefix(lower) && p.word.count > length {
            offer(p.word, score(p.word, previous: previous) + 0.5)
        }
        // Apple's dictionary fills in completions our word list doesn't cover.
        if scored.count < 3, length >= 2 {
            for (i, w) in checkerCompletions(lower).enumerated() { offer(w, -log(8000) - Double(i) * 0.1) }
        }

        // Corrections
        let known = isKnown(typed)
        var corrections: [(String, Double, Double)] = []
        if length >= 2 {
            let maxCost: Double = length <= 3 ? 1.0 : (length <= 6 ? 1.6 : 2.2)
            let typedKey = Array(lower.replacingOccurrences(of: "'", with: ""))
            var pool = byFirst[lower.first!] ?? []
            for n in proximity.neighbors(of: lower.first!) { pool += byFirst[n] ?? [] }
            for e in pool where abs(e.length - length) <= 2 {
                let cost = proximity.editCost(typedKey, Array(e.key), limit: maxCost)
                if cost <= maxCost {
                    corrections.append((e.word, score(e.word, previous: previous) - cost * 2.6, cost))
                }
            }
            // Apple's guesses are the slowest step; only ask when our own list has no close match.
            if !known, !corrections.contains(where: { $0.2 <= 1.0 }) {
                for g in checkerGuesses(lower) {
                    let cost = proximity.editCost(lower, g.lowercased(), limit: 3)
                    corrections.append((g, score(g, previous: previous) - cost * 2.6, cost))
                }
            }
            for (w, s, _) in corrections { offer(w, s + 0.3) }
        }
        if let fixed = contractionKeys[lower] { offer(fixed, 5) }
        if language == .english && lower == "i" { offer("I", 5) }

        var ranking = scored.sorted { $0.value > $1.value }.map { $0.key }
        // Prefer the stored casing ("I'm", proper nouns) where we have one.
        ranking = ranking.map { k in ranked[safe: rank[k] ?? -1] ?? personal.first { $0.word.lowercased() == k }?.word ?? k }

        var autocorrect: String?
        if let fixed = contractionKeys[lower], isForcedContraction(lower, previous: previous) {
            autocorrect = matchCase(fixed, to: typed)
        } else if language == .english && lower == "i" {
            autocorrect = "I"
        } else if language == .english, let brand = Self.brands[lower], !Self.looksDeliberate(typed) {
            autocorrect = brand
        } else if let name = properName(for: typed), !corrections.contains(where: { $0.2 <= 0.6 && rank[$0.0.lowercased()] != nil }) {
            autocorrect = name
        } else if !known, lower.count >= 2, !Self.looksDeliberate(typed) {
            // The best candidate that is close enough wins, whether it is a spelling fix or a completion.
            let best = ranking.prefix(4).first { candidate in
                let word = candidate.lowercased()
                if word.hasPrefix(lower) {
                    // Finishing a word on space is a bigger guess than fixing one, most of all for short words.
                    return lower.count >= 5 ? word.count - lower.count <= 3 : word.count - lower.count <= 2 && rank[word] != nil
                }
                // Short words are one edit from many others, and people rarely miss the first letter:
                // without a close match, keep what was typed ("omar", not "okay").
                let limit = word.first != lower.first ? 0.6 : (lower.count <= 5 ? 1.0 : (lower.count <= 8 ? 1.6 : 2.0))
                return (corrections.first { $0.0.lowercased() == word }?.2 ?? 9) <= limit
            }
            if let best { autocorrect = matchCase(best, to: typed) }
        }

        // Learned names are stored in lowercase; show them with their capital.
        var candidates = ranking.prefix(6).map { matchCase(properName(for: $0) ?? $0, to: typed) }
        if let auto = autocorrect {
            candidates.removeAll { $0 == auto }
            candidates.insert(auto, at: 0)
        }
        return SuggestionSet(typed: typed, candidates: Array(candidates), autocorrect: autocorrect,
                             emoji: nil, isKnown: known)
    }

    func predictions(after previous: String?, sentenceStart: Bool) -> [String] {
        loadIfNeeded()
        if sentenceStart || previous == nil {
            return language == .arabic ? ["أنا", "السلام", "شكرا", "صباح", "ممكن", "إن"]
                                       : ["I", "The", "Thanks", "Hi", "OK", "Yes"]
        }
        let prev = previous!.lowercased()
        var scored: [String: Double] = [:]
        for (w, c) in learned.bigrams[prev] ?? [:] { scored[w] = log(1 + Double(c)) * 1.6 + 1 }
        for (i, w) in (bigramTable[prev] ?? []).enumerated() {
            scored[w] = max(scored[w] ?? -.infinity, 2.2 - Double(i) * 0.25)
        }
        if scored.count < 3 {
            let fillers = language == .arabic ? ["في", "من", "على", "و", "أن", "ما", "مع", "هذا", "كل", "لا"]
                                              : ["the", "to", "and", "a", "of", "in", "is", "it", "you", "that"]
            for w in fillers where scored[w] == nil {
                scored[w] = -Double(scored.count)
            }
        }
        let top: [String] = scored.filter { !isBlocked($0.key) }
            .sorted { $0.value > $1.value }
            .prefix(3).map { $0.key }
        return top.map { (k: String) -> String in
            if language == .english && k == "i" { return "I" }
            if let r = rank[k], let stored = ranked[safe: r] { return stored }
            return k
        }
    }

    // MARK: Glide candidates

    /// Extra English words by first then last letter. Only glide typing needs them: for tapped words
    /// Apple's spell checker already covers the rest of the dictionary.
    private var glideWords: [Character: [Character: [String]]] = [:]
    private let glideLock = NSLock()

    /// Call on a background queue.
    func loadGlideWords() {
        guard language == .english else { return }
        glideLock.lock()
        defer { glideLock.unlock() }
        guard glideWords.isEmpty else { return }
        for w in GlideWords.list.utf8.split(whereSeparator: { $0 == 32 || $0 == 10 }) {
            guard let f = w.first, let l = w.last, let word = String(w) else { continue }
            glideWords[Character(UnicodeScalar(f)), default: [:]][Character(UnicodeScalar(l)), default: []].append(word)
        }
    }

    func glideCandidates(first: Set<Character>, last: Set<Character>) -> [String] {
        loadIfNeeded()
        var out: [String] = []
        for f in first {
            for e in byFirst[f] ?? [] {
                let letters = e.lower.filter { $0.isLetter }
                if letters.count >= 2, let l = letters.last, last.contains(l) { out.append(e.word) }
            }
        }
        if glideLock.try() {   // Never waits: without the extra words, the ranked list still works.
            for f in first { for l in last { out += glideWords[f]?[l] ?? [] } }
            glideLock.unlock()
        }
        for (w, c) in learned.unigrams where c >= 2 && rank[w] == nil {
            let letters = w.filter { $0.isLetter }
            if let f = letters.first, let l = letters.last, first.contains(f), last.contains(l) { out.append(w) }
        }
        for p in personal {
            let letters = p.word.lowercased().filter { $0.isLetter }
            if let f = letters.first, let l = letters.last, first.contains(f), last.contains(l) { out.append(p.word) }
        }
        return out.filter { !isBlocked($0) }
    }

    // MARK: Learning

    func learn(_ word: String, previous: String?, weight: Int = 1) {
        loadIfNeeded()
        let lower = word.lowercased()
        guard lower.count > 1 || lower == "a" || lower == "i", lower.contains(where: { $0.isLetter }) else { return }
        learned.unigrams[lower, default: 0] += weight
        if let prev = previous?.lowercased() {
            learned.bigrams[prev, default: [:]][lower, default: 0] += weight
        }
        learned.blocked.remove(lower)
        unsavedChanges += 1
        if unsavedChanges >= 15 { save() }
    }

    /// Takes back one `learn`, for a word Flux guessed wrong and the user removed.
    func unlearn(_ word: String, previous: String?) {
        loadIfNeeded()
        let lower = word.lowercased()
        func lowered(_ count: Int?) -> Int? { count.flatMap { $0 > 1 ? $0 - 1 : nil } }
        learned.unigrams[lower] = lowered(learned.unigrams[lower])
        if let prev = previous?.lowercased(), var next = learned.bigrams[prev] {
            next[lower] = lowered(next[lower])
            learned.bigrams[prev] = next.isEmpty ? nil : next
        }
        unsavedChanges += 1
    }

    func block(_ word: String) {
        loadIfNeeded()
        learned.blocked.insert(word.lowercased())
        learned.unigrams[word.lowercased()] = nil
        unsavedChanges += 1
        save()
    }

    func save() {
        guard loaded, unsavedChanges > 0 else { return }
        unsavedChanges = 0
        prune()
        SharedFile.save(learned, to: learnedFile)
        _ = changedSinceLastRead(learnedFile)   // Our own write; no need to read it back.
    }

    /// Keeps learned data bounded so loading it on every keyboard open stays fast: the least used
    /// words and word pairs go first.
    private func prune() {
        let maxWords = 5000, maxPairs = 2500, maxFollowers = 24
        if learned.unigrams.count > maxWords {
            let keep = learned.unigrams.sorted { $0.value > $1.value }.prefix(maxWords * 4 / 5)
            learned.unigrams = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        for (prev, next) in learned.bigrams where next.count > maxFollowers {
            let keep = next.sorted { $0.value > $1.value }.prefix(maxFollowers)
            learned.bigrams[prev] = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        if learned.bigrams.count > maxPairs {
            let keep = learned.bigrams.sorted { $0.value.values.reduce(0, +) > $1.value.values.reduce(0, +) }
                .prefix(maxPairs * 4 / 5)
            learned.bigrams = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
    }

    // MARK: Helpers

    func matchCase(_ word: String, to typed: String) -> String {
        guard language == .english, let f = typed.first else { return word }
        if typed.count > 1 && typed == typed.uppercased() && typed != typed.lowercased() { return word.uppercased() }
        if f.isUppercase { return word.prefix(1).uppercased() + word.dropFirst() }
        return word
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

/// Key adjacency for typo-aware edit distance, built from the language's letter rows.
struct Proximity {
    /// A skipped letter: the most common slip in fast typing after hitting a neighbouring key.
    private let missingCost = 0.7
    private let positions: [Character: CGPoint]
    /// Bit mask of the lookalike groups each letter belongs to.
    private let lookalikeMask: [Character: Int]

    /// Letters that are commonly confused in Arabic spelling (hamza forms, taa marbuta, alef maqsura).
    private static let lookalikes: [Set<Character>] = [
        ["ا", "أ", "إ", "آ", "ٱ"], ["ه", "ة"], ["ي", "ى", "ئ"], ["و", "ؤ"], ["ء", "أ", "إ", "ؤ", "ئ"],
    ]

    init(rows: [String]) {
        var map: [Character: CGPoint] = [:]
        for (r, row) in rows.enumerated() {
            let offset = (CGFloat(rows.first?.count ?? row.count) - CGFloat(row.count)) / 2
            for (c, ch) in row.enumerated() { map[ch] = CGPoint(x: CGFloat(c) + offset, y: CGFloat(r)) }
        }
        positions = map
        var masks: [Character: Int] = [:]
        for (i, group) in Self.lookalikes.enumerated() {
            for c in group { masks[c, default: 0] |= 1 << i }
        }
        lookalikeMask = masks
    }

    func neighbors(of c: Character) -> [Character] {
        var result = Self.lookalikes.filter { $0.contains(c) }.flatMap { $0 }.filter { $0 != c }
        if let p = positions[c] {
            result += positions.filter { $0.key != c && hypot($0.value.x - p.x, $0.value.y - p.y) < 1.3 }.map { $0.key }
        }
        return result
    }

    func substitutionCost(_ a: Character, _ b: Character) -> Double {
        if a == b { return 0 }
        if let ma = lookalikeMask[a], let mb = lookalikeMask[b], ma & mb != 0 { return 0.25 }
        guard let pa = positions[a], let pb = positions[b] else { return 1 }
        let d = hypot(pa.x - pb.x, pa.y - pb.y)
        return d < 1.3 ? 0.45 : 1.0
    }

    /// Damerau-Levenshtein distance with cheaper substitutions for neighbouring keys.
    func editCost(_ a: String, _ b: String, limit: Double) -> Double {
        editCost(Array(a), Array(b), limit: limit)
    }

    func editCost(_ s: [Character], _ t: [Character], limit: Double) -> Double {
        if s.isEmpty { return Double(t.count) }
        if t.isEmpty { return Double(s.count) }
        var prev2 = [Double](repeating: 0, count: t.count + 1)
        var prev = (0...t.count).map(Double.init)
        var cur = [Double](repeating: 0, count: t.count + 1)
        for i in 1...s.count {
            cur[0] = Double(i)
            var rowMin = cur[0]
            for j in 1...t.count {
                // A letter doubled by mistake, or a double typed once, is a smaller slip than a wrong letter.
                let extra = i > 1 && s[i - 1] == s[i - 2] ? 0.45 : 1
                let missing = j > 1 && t[j - 1] == t[j - 2] ? 0.45 : (j > 1 ? missingCost : 1)
                var v = min(prev[j] + extra, cur[j - 1] + missing, prev[j - 1] + substitutionCost(s[i - 1], t[j - 1]))
                if i > 1, j > 1, s[i - 1] == t[j - 2], s[i - 2] == t[j - 1] { v = min(v, prev2[j - 2] + 0.6) }
                cur[j] = v
                rowMin = min(rowMin, v)
            }
            if rowMin > limit { return rowMin }
            prev2 = prev; prev = cur
        }
        return prev[t.count]
    }
}
