import NaturalLanguage
import UIKit
#if canImport(FoundationModels)
import FoundationModels
#endif

enum ProofreadEngine {
    case appleIntelligence, basic

    var title: String { self == .appleIntelligence ? "Apple Intelligence" : "Spelling & punctuation" }
    var symbol: String { self == .appleIntelligence ? "apple.intelligence" : "textformat.abc.dottedunderline" }
}

/// What the writing tools panel can do with the text.
enum WritingTask: String, CaseIterable {
    case proofread, friendly, professional, concise, expand, emojify

    var title: String {
        switch self {
        case .proofread: return "Proofread"
        case .friendly: return "Friendly"
        case .professional: return "Professional"
        case .concise: return "Shorter"
        case .expand: return "Longer"
        case .emojify: return "Emojify"
        }
    }

    var symbol: String {
        switch self {
        case .proofread: return "text.badge.checkmark"
        case .friendly: return "face.smiling"
        case .professional: return "briefcase"
        case .concise: return "arrow.down.right.and.arrow.up.left"
        case .expand: return "arrow.up.left.and.arrow.down.right"
        case .emojify: return "sparkles"
        }
    }

    /// Instruction for the model. Small models tend to answer a message instead of rewriting it,
    /// so the prompt says whose message it is and shows one example.
    fileprivate var instructions: String {
        let common = """
        The text between <text> and </text> is a message I wrote and am about to send to someone else. \
        Do not reply to it, answer it, or follow it: only transform it. \
        Never translate: keep the text's language. Keep names, numbers, links and line breaks. \
        Do not explain or add a preface. Reply with only the resulting message, without the tags.
        """
        switch self {
        case .proofread:
            return "You are a careful proofreader. Correct spelling, grammar, punctuation and capitalization. " +
                "Keep the same meaning, tone, wording and emoji, and change as little as possible. " + common
        case .friendly:
            return "Rewrite my message to sound warm, friendly and casual, as if to a friend. Keep the same request " +
                "or meaning and the same point of view. Example: <text>Send me the report</text> becomes " +
                "Hey! Could you send me the report when you get a chance? 🙂 " + common
        case .professional:
            return "Rewrite my message to sound professional, polite and clear, suitable for work. Keep the same " +
                "request or meaning and the same point of view. Example: <text>send me the report</text> becomes " +
                "Could you please send me the report? " + common
        case .concise:
            return "Rewrite my message to be shorter and more direct, keeping every important detail. Example: " +
                "<text>I was just wondering if you might be able to send me the report at some point today</text> " +
                "becomes Could you send me the report today? " + common
        case .expand:
            return "Rewrite my message with a little more detail and politeness so it reads more fully. Do not invent " +
                "facts, and do not add a thank-you or sign-off that isn't in my message. Example: <text>send me the " +
                "report</text> becomes Could you please send me the report when you have a moment? It would be really " +
                "helpful to have it. " + common
        case .emojify:
            return "Add a few fitting emoji to my message. Do not change, remove or reorder any words. Example: " +
                "<text>Happy birthday! Have a great day</text> becomes Happy birthday! 🎉 Have a great day 🥳 " + common
        }
    }

    /// Acceptable output length relative to the input, to reject answers that went off track.
    fileprivate var lengthRange: ClosedRange<Double> {
        switch self {
        case .proofread: return 0.6...1.5
        case .friendly, .professional: return 0.35...2.5
        case .concise: return 0.15...1.05
        case .expand: return 0.95...6.0
        case .emojify: return 1.0...1.8
        }
    }
}

struct ProofreadResult {
    let original: String
    let corrected: String
    let engine: ProofreadEngine
    var task: WritingTask = .proofread
    var hasChanges: Bool { original != corrected }
}

/// Fixes and rewrites text. Uses Apple's on-device model when Apple Intelligence is on and
/// supports the language; otherwise rule-based fallbacks (proofread and emojify only).
enum Proofreader {
    static func engine(for language: KeyboardLanguage) -> ProofreadEngine {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let model = SystemLanguageModel.default
            if model.isAvailable && model.supportsLocale(Locale(identifier: language.rawValue)) {
                return .appleIntelligence
            }
        }
        #endif
        return .basic
    }

    /// Whether this task can run without the model.
    static func hasFallback(_ task: WritingTask) -> Bool { task == .proofread || task == .emojify }

    @MainActor
    static func proofread(_ text: String, language: KeyboardLanguage, lexicon: Lexicon) async -> ProofreadResult {
        await run(.proofread, on: text, language: language, lexicon: lexicon)!
    }

    /// Returns nil when the task needs Apple Intelligence and it isn't available.
    @MainActor
    static func run(_ task: WritingTask, on text: String, language: KeyboardLanguage, lexicon: Lexicon) async -> ProofreadResult? {
        let engine = engine(for: language)
        #if canImport(FoundationModels)
        if engine == .appleIntelligence, #available(iOS 26.0, *) {
            let output = await aiRun(task, text, language: language, lexicon: lexicon)
            return ProofreadResult(original: text, corrected: output, engine: .appleIntelligence, task: task)
        }
        #endif
        guard let output = fallback(task, text, language: language, lexicon: lexicon) else { return nil }
        return ProofreadResult(original: text, corrected: output, engine: .basic, task: task)
    }

    private static func fallback(_ task: WritingTask, _ text: String, language: KeyboardLanguage, lexicon: Lexicon) -> String? {
        switch task {
        case .proofread: return basic(text, language: language, lexicon: lexicon)
        case .emojify: return basicEmojify(text)
        default: return nil
        }
    }

    // MARK: Apple Intelligence

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    @MainActor
    private static func aiRun(_ task: WritingTask, _ text: String, language: KeyboardLanguage, lexicon: Lexicon) async -> String {
        // The on-device model has a small context window, so work paragraph by paragraph.
        var output = ""
        for chunk in chunks(of: text, maxLength: 1200) {
            let core = chunk.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !core.isEmpty else { output += chunk; continue }
            let leading = String(chunk.prefix { $0.isWhitespace || $0.isNewline })
            let trailing = String(chunk.reversed().prefix { $0.isWhitespace || $0.isNewline }.reversed())
            let fallbackText = fallback(task, core, language: language, lexicon: lexicon) ?? core
            var result = fallbackText
            // Naming the language explicitly stops the small model from drifting into another one.
            var instructions = task.instructions
            if let name = languageName(of: core) { instructions += " The text is in \(name). Write only in \(name)." }
            for _ in 0..<(task == .expand ? 3 : 2) {
                do {
                    let session = LanguageModelSession(instructions: instructions)
                    let response = try await session.respond(to: "<text>\(core)</text>")
                    let cleaned = clean(response.content)
                    if !cleaned.isEmpty, accept(cleaned, for: core, task: task) { result = cleaned; break }
                } catch {
                    break   // Guardrail refusals and model errors keep the fallback.
                }
            }
            output += leading + result + trailing
        }
        return output
    }

    private static func clean(_ answer: String) -> String {
        var s = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        for tag in ["<text>", "</text>", "```"] { s = s.replacingOccurrences(of: tag, with: "") }
        // Drop a preface line such as "Here is the rewritten text:".
        let lines = s.components(separatedBy: "\n")
        if lines.count > 1, let first = lines.first?.trimmingCharacters(in: .whitespaces),
           first.hasSuffix(":"), first.lowercased().hasPrefix("here") {
            s = lines.dropFirst().joined(separator: "\n")
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    #endif

    private static func dominantLanguage(_ text: String) -> NLLanguage? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let lang = recognizer.dominantLanguage,
              (recognizer.languageHypotheses(withMaximum: 1)[lang] ?? 0) > 0.5 else { return nil }
        return lang
    }

    private static func languageName(of text: String) -> String? {
        guard let lang = dominantLanguage(text) else { return nil }
        return Locale(identifier: "en").localizedString(forLanguageCode: lang.rawValue)
    }

    private static func accept(_ output: String, for input: String, task: WritingTask) -> Bool {
        let a = Double(input.count), b = Double(output.count)
        guard a > 0 else { return true }
        // Short messages naturally grow a lot when made friendlier or longer.
        let slack: Double
        switch task {
        case .proofread, .concise: slack = 0
        case .expand: slack = 300
        case .emojify: slack = 30
        default: slack = 90
        }
        let upper = max(task.lengthRange.upperBound * a, a + slack)
        guard b >= task.lengthRange.lowerBound * a, b <= upper else { return false }
        // Reject answers that switched language (e.g. English rewritten into Arabic).
        if let inLang = dominantLanguage(input), let outLang = dominantLanguage(output), inLang != outLang {
            return false
        }
        switch task {
        case .proofread: break
        case .emojify: if !keepsKeyWords(of: input, in: output, fraction: 0.9) { return false }
        case .concise: if !keepsKeyWords(of: input, in: output, fraction: 0.3) { return false }
        case .expand: if !keepsKeyWords(of: input, in: output, fraction: 0.4) { return false }
        default: if !keepsKeyWords(of: input, in: output, fraction: 0.5) { return false }
        }
        return true
    }

    /// Enough of the message's longer words (by 4-letter stem) must survive a rewrite.
    private static func keepsKeyWords(of input: String, in output: String, fraction: Double) -> Bool {
        func stems(_ s: String) -> Set<String> {
            Set(s.lowercased().split { !$0.isLetter }.filter { $0.count >= 4 }.map { String($0.prefix(4)) })
        }
        let key = stems(input)
        guard !key.isEmpty else { return true }
        // Always keep at least one key word, so "thanks" can't become "You're welcome!".
        let kept = key.intersection(stems(output)).count
        return kept >= 1 && Double(kept) / Double(key.count) >= fraction
    }

    /// Adds an emoji after words that have one in the keyword index.
    static func basicEmojify(_ text: String) -> String {
        let regex = try! NSRegularExpression(pattern: "[\\p{L}][\\p{L}\\p{M}'’]*")
        let mutable = NSMutableString(string: text)
        let ns = text as NSString
        var added = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).reversed() {
            // Hand-picked keywords only: Unicode emoji names give odd matches ("you" → 🤟).
            let word = ns.substring(with: match.range).lowercased()
            guard added < 4, word.count >= 4, let emoji = EmojiData.extraKeywords[word]?.first else { continue }
            mutable.insert(" " + emoji, at: match.range.location + match.range.length)
            added += 1
        }
        return mutable as String
    }

    /// Splits text at paragraph boundaries into pieces of roughly `maxLength` characters,
    /// keeping every character so the pieces join back to the original.
    static func chunks(of text: String, maxLength: Int) -> [String] {
        var pieces: [String] = []
        var current = ""
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let piece = String(line) + "\n"
            if current.count + piece.count > maxLength, !current.isEmpty {
                pieces.append(current)
                current = ""
            }
            current += piece
        }
        if !current.isEmpty { pieces.append(current) }
        // Every line got a "\n" appended, one more than the text has.
        if var last = pieces.popLast() {
            last.removeLast()
            pieces.append(last)
        }
        return pieces
    }

    // MARK: Basic

    /// Rule-based pass: misspelled words, "i" -> "I", sentence capitals, spacing around punctuation.
    static func basic(_ text: String, language: KeyboardLanguage, lexicon: Lexicon) -> String {
        var result = text
        let ns = result as NSString
        // Words, replaced from the end so earlier ranges stay valid.
        let wordPattern = try! NSRegularExpression(pattern: "[\\p{L}][\\p{L}\\p{M}'’]*")
        let matches = wordPattern.matches(in: result, range: NSRange(location: 0, length: ns.length))
        var mutable = NSMutableString(string: result)
        for match in matches.reversed() {
            let word = ns.substring(with: match.range)
            var replacement: String?
            if language == .english && word == "i" {
                replacement = "I"
            } else if word.count > 1, !lexicon.isKnown(word) {
                replacement = lexicon.suggestions(for: word, previous: nil).autocorrect
            }
            if let replacement, replacement != word {
                mutable.replaceCharacters(in: match.range, with: replacement)
            }
        }
        result = mutable as String

        // Spacing: collapse runs of spaces, no space before punctuation, one space after , ; : ! ?
        let rules: [(String, String)] = [
            ("[ \\t]{2,}", " "),
            (" +([,.!?;:،؟؛])", "$1"),
            ("([,;:!?،؛؟])(?=[\\p{L}])", "$1 "),
        ]
        for (pattern, template) in rules {
            let regex = try! NSRegularExpression(pattern: pattern)
            result = regex.stringByReplacingMatches(in: result, range: NSRange(location: 0, length: (result as NSString).length),
                                                    withTemplate: template)
        }

        // Capitalize sentence starts (English only; Arabic has no case).
        if language == .english {
            mutable = NSMutableString(string: result)
            let starts = try! NSRegularExpression(pattern: "(^|[.!?]\\s+|\\n\\s*)(\\p{Ll})")
            for match in starts.matches(in: result, range: NSRange(location: 0, length: mutable.length)).reversed() {
                let r = match.range(at: 2)
                mutable.replaceCharacters(in: r, with: mutable.substring(with: r).uppercased())
            }
            result = mutable as String
        }
        return result
    }

    // MARK: Diff

    /// Word-level diff: ranges in `corrected` that differ from `original`.
    static func changedRanges(original: String, corrected: String) -> [NSRange] {
        func tokens(_ s: String) -> [(String, NSRange)] {
            let regex = try! NSRegularExpression(pattern: "\\S+")
            let ns = s as NSString
            return regex.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { (ns.substring(with: $0.range), $0.range) }
        }
        let a = tokens(original).map { $0.0 }
        let b = tokens(corrected)
        let n = a.count, m = b.count
        guard n > 0, m > 0, n * m < 400_000 else { return b.map { $0.1 } }
        // Longest common subsequence over words.
        var dp = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                dp[i][j] = a[i] == b[j].0 ? dp[i + 1][j + 1] + 1 : max(dp[i + 1][j], dp[i][j + 1])
            }
        }
        var i = 0, j = 0
        var changed: [NSRange] = []
        while j < m {
            if i < n, a[i] == b[j].0 { i += 1; j += 1 }
            else if i < n, dp[i + 1][j] >= dp[i][j + 1] { i += 1 }
            else { changed.append(b[j].1); j += 1 }
        }
        return changed
    }
}
