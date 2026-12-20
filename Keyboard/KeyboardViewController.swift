import AudioToolbox
import UIKit

/// The root input view. It uses the native keyboard backdrop and enables system key clicks.
final class KeyboardInputView: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}

final class KeyboardViewController: UIInputViewController, KeyboardViewDelegate {
    private enum Mode: Equatable { case keys, menu, emoji, emojiSearch, clipboard, textEdit, proofread, composePrompt, compose }

    private var settings = KeyboardSettings.load()
    private var theme = KeyboardTheme.glassLight
    private var lexicon: Lexicon { Lexicon.forLanguage(language) }
    private var language: KeyboardLanguage = .english
    private static let languageKey = "currentLanguage"

    private var root: KeyboardInputView!
    private var strip: SuggestionStrip!
    private var keyboardView: KeyboardView!
    private let popupLayer = UIView()
    private let oneHandedColumn = UIStackView()
    private var panel: UIView?
    private var searchBar: EmojiSearchBar?
    private var heightConstraint: NSLayoutConstraint?

    private var mode: Mode = .keys
    private var page: KeyboardPage = .letters
    private var shift: ShiftState = .off
    private var oneHanded: OneHandedMode = .off

    // Typing state
    private var suggestionSet: SuggestionSet?
    private var lastAutocorrect: (original: String, corrected: String, separator: String)?
    private var lastGlide: (word: String, alternatives: [String], spaceBefore: Bool)?
    private var autoSpaceAfterPick = false      // A suggestion/autocorrect just added a trailing space
    private var lastSpaceTime: TimeInterval = 0
    private var rejectedCorrections = Set<String>()
    private var emojiQuery = ""
    private var haptic: UIImpactFeedbackGenerator?
    private var deletePreviewActive = false

    private var clipboardTimer: Timer?
    private var composeBar: ComposeBar?
    private var autofillProfile = AutoFillProfile()
    private var savedCardsCache: [CardSummary]?
    private var savedCards: [CardSummary] {
        get {
            if let cached = savedCardsCache { return cached }
            let cards = CardStore.summaries()
            savedCardsCache = cards
            return cards
        }
        set { savedCardsCache = newValue }
    }
    private var showCardsOnce = false
    private var composeQuery = ""
    private var composeDraft = ""
    private var composeJob: Task<Void, Never>?
    private var proofreadJob: Task<Void, Never>?
    private var editJob: Task<Void, Never>?
    private var allSelected = false
    private var markedAllText: String?
    private var proofreadResult: ProofreadResult?
    private var proofreadIsSelection = false
    private var proofreadScopeTitle = "all text"
    private var writingTask: WritingTask = .proofread
    private var writingSource: (text: String, complete: Bool)?
    private var writingCache: [WritingTask: ProofreadResult] = [:]
    private var recentClip: (item: ClipboardItem, date: Date)?
    private var clipChipDate: Date?
    /// What the keys were last built from; rebuilding with the same inputs is skipped.
    private var builtLayout: LayoutSignature?
    private var suggestionsPending = false
    /// The user swiped the suggestion bar over to the toolbar; it stays until they type again.
    private var toolbarPinned = false
    /// Whether the current theme was resolved for a dark field; fields can ask for a dark keyboard on their own.
    private var themeIsDark: Bool?
    /// Whether the keys have been shown since the keyboard last appeared. On a first opening iOS draws one
    /// frame at its own default height before applying ours; the keys stay invisible until the height is right.
    private var revealedThisOpening = false

    private struct LayoutSignature: Equatable {
        var page: KeyboardPage
        var shift: ShiftState
        var language: KeyboardLanguage
        var settings: KeyboardSettings
        var dark: Bool
        var keyboardType: Int
        var returnKeyType: Int
        var needsGlobe: Bool
        var returnDisabled: Bool
    }

    // MARK: Lifecycle

    override func loadView() {
        root = KeyboardInputView(frame: CGRect(x: 0, y: 0, width: 390, height: 260), inputViewStyle: .keyboard)
        root.allowsSelfSizing = true
        inputView = root
        view = root
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        theme = resolveTheme()
        strip = SuggestionStrip(theme: theme)
        keyboardView = KeyboardView(theme: theme, settings: settings)
        keyboardView.delegate = self
        root.addSubview(strip)
        root.addSubview(keyboardView)
        oneHandedColumn.axis = .vertical
        oneHandedColumn.distribution = .equalCentering
        oneHandedColumn.alignment = .center
        root.addSubview(oneHandedColumn)
        popupLayer.isUserInteractionEnabled = false
        root.addSubview(popupLayer)
        wireStrip()
        let controlFeedback = ControlFeedbackRecognizer(target: nil, action: nil)
        controlFeedback.onFeedback = { [weak self] in self?.panelFeedback() }
        root.addGestureRecognizer(controlFeedback)

        heightConstraint = root.heightAnchor.constraint(equalToConstant: 260)
        heightConstraint?.priority = UILayoutPriority(999)
        heightConstraint?.isActive = true

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            Lexicon.shared.loadIfNeeded()
            Lexicon.arabic.loadIfNeeded()
            // Suggestions were skipped while this loaded; show them now.
            DispatchQueue.main.async { self?.setNeedsSuggestions() }
            _ = EmojiData.keywordIndex
            _ = EmojiData.searchWords
            Lexicon.shared.warmUpChecker()
            Lexicon.arabic.warmUpChecker()
            Lexicon.shared.loadGlideWords()
        }
        requestSupplementaryLexicon { lex in
            Lexicon.shared.addSupplementary(lex)
            Lexicon.arabic.addSupplementary(lex)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        revealedThisOpening = false
        staleFieldAppearance = nil
        toolbarPinned = false
        // Without an App Group (free developer accounts), pick up changes made in the app.
        if hasFullAccess { SettingsSync.pull() }
        settings = KeyboardSettings.load()
        autofillProfile = AutoFillStore.load()
        savedCardsCache = nil   // Read from the Keychain only when a card field (or the Cards tile) needs them.
        applyLearnedReset()
        ClipboardStore.applyRemoteDeleteIfNeeded()
        for lex in [Lexicon.shared, Lexicon.arabic] {
            lex.blockOffensive = settings.blockOffensive
            lex.reloadUserData()
        }
        let saved = KeyboardLanguage(rawValue: UserDefaults.standard.string(forKey: Self.languageKey) ?? "")
        language = saved.flatMap { settings.languages.contains($0) ? $0 : nil } ?? settings.languages[0]
        if hasFullAccess {
            // Lets the app show that Full Access is on (the shared container needs Full Access).
            if AppGroup.defaults.double(forKey: SettingKey.fullAccessSeen) == 0 {
                AppGroup.defaults.set(Date().timeIntervalSince1970, forKey: SettingKey.fullAccessSeen)
            }
            // Without an App Group, share it (and anything not yet shared); a no-op when nothing differs.
            // Done after the keyboard is on screen: it can involve a slow pasteboard round trip.
            DispatchQueue.main.async { SettingsSync.publish() }
        }
        strip.showsFullAccessChip = !hasFullAccess
        strip.hiddenToolbarActions = settings.selectAllShortcut ? [] : [.selectAll]
        oneHanded = settings.oneHanded
        Motion.update(setting: settings.animations)
        // Close whatever was open when the keyboard was last hidden (a panel, Write, emoji search).
        tearDownPanels()
        mode = .keys
        strip.menuExpanded = false
        page = initialPage()
        lastGlide = nil
        lastAutocorrect = nil
        makeHaptic()
        startClipboardWatcher()
        applyTheme()
        updateShiftForContext()     // Builds the keys if the shift state changed…
        rebuild()                   // …otherwise this does (once).
        updateSuggestions()
        // Set the final height now, before the keyboard appears, instead of on the next layout pass: the
        // height left over from the last opening (taller after Write, Proofread or emoji search) showed briefly.
        heightConstraint?.constant = keyboardHeight
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // iOS only knows for sure whether the globe key is needed once the keyboard is on screen.
        // Skipped when nothing changed.
        if mode == .keys { rebuild() }
        // Safety net: if iOS never gives the keyboard the height it asked for (an iPad floating keyboard,
        // a host that limits it), show the keys anyway instead of leaving them invisible.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.revealKeys() }
    }

    private func revealKeys() {
        guard !revealedThisOpening else { return }
        revealedThisOpening = true
        for v in [strip, keyboardView, oneHandedColumn] as [UIView] { v.alpha = 1 }
        panel?.alpha = 1
    }

    /// Deletes learned words when the app asked for it since the keyboard last checked.
    private func applyLearnedReset() {
        let requested = AppGroup.defaults.double(forKey: SettingKey.learnedResetAt)
        let applied = UserDefaults.standard.double(forKey: "learnedResetApplied")
        guard requested > applied else { return }
        SharedFile.learnedFiles.forEach(SharedFile.delete)
        UserDefaults.standard.set(requested, forKey: "learnedResetApplied")
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        clearMarkedSelection(delete: false)
        // Once the paste chip was shown and the keyboard is closed without using it, don't keep offering it.
        if strip.clipChip != nil, let shownAt = clipChipDate, Date().timeIntervalSince(shownAt) > 0.5 {
            clearClipChip(markUsed: true)
        }
        Lexicon.shared.save()
        Lexicon.arabic.save()
        clipboardTimer?.invalidate()
        clipboardTimer = nil
        proofreadJob?.cancel()
        composeJob?.cancel()
        editJob?.cancel()
        keyboardView.cancelAllTouches()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        // Only a real switch while showing, not the first trait update when the keyboard appears.
        if let previous = previousTraitCollection?.userInterfaceStyle, previous != .unspecified,
           previous != traitCollection.userInterfaceStyle, view.window != nil {
            staleFieldAppearance = textDocumentProxy.keyboardAppearance ?? .default
        }
        refreshThemeIfNeeded(force: true)
        // The field's keyboard appearance can lag the system switch to light/dark; check again once it settles.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.refreshThemeIfNeeded() }
    }

    override func textWillChange(_ textInput: UITextInput?) {}

    override func textDidChange(_ textInput: UITextInput?) {
        // The field, cursor or keyboard type may have changed. Rebuilding is skipped when the keys would be the same.
        let newPage = initialPage()
        if (newPage == .numberPad || newPage == .phonePad) != (page == .numberPad || page == .phonePad) { page = newPage }
        refreshThemeIfNeeded()
        if mode == .keys { rebuild() }
        updateShiftForContext()
        setNeedsSuggestions()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutViews()
    }

    // MARK: Layout

    private var isCompactHeight: Bool { traitCollection.verticalSizeClass == .compact }
    private var isPad: Bool { traitCollection.userInterfaceIdiom == .pad }
    private var stripHeight: CGFloat { isCompactHeight ? 38 : 46 }
    private var rowHeight: CGFloat {
        let base: CGFloat = isPad ? 64 : (isCompactHeight ? 40 : 54)
        return (base * settings.heightScale).rounded()
    }

    private var keyboardHeight: CGFloat {
        var rows = CGFloat(max(keyboardView.rows.count, 4))
        if numberRowShown { rows += settings.numberRowSize.scale - 1 }
        var h = stripHeight + rows * rowHeight + 4
        if mode == .emojiSearch { h += 44 }
        // Like iOS, the emoji keyboard grows a little so five rows of emoji fit (not in landscape, where
        // height is scarce and the grid shows fewer rows).
        if mode == .emoji && !isCompactHeight { h += 28 }
        // Writing tools needs room for the header, chips, text and Replace without squeezing.
        if mode == .proofread || mode == .compose { h = max(h, stripHeight + 4 * rowHeight + 4) + 16 }
        return h
    }

    private var numberRowShown: Bool { page == .letters && settings.numberRow && keyboardView.rows.count > 4 }

    private func layoutViews() {
        let b = root.bounds
        let want = keyboardHeight
        heightConstraint?.constant = want
        // On a first opening iOS slides the keyboard up at its own shorter default height before applying ours.
        // Rather than an empty backdrop for those frames, lay the keys out at their final size pinned to the
        // bottom (the toolbar row is still off the top) so the height change only uncovers the toolbar.
        let early = !revealedThisOpening && b.height > 100 && b.height < want - 1
        let L = early ? CGRect(x: 0, y: b.height - want, width: b.width, height: want) : b
        if !revealedThisOpening {
            if abs(b.height - want) < 1 {
                revealKeys()
            } else {
                strip.alpha = 0
                for v in [keyboardView, oneHandedColumn] as [UIView] { v.alpha = early ? 1 : 0 }
            }
        }
        popupLayer.frame = b
        let fullPanel = [.emoji, .clipboard, .textEdit, .proofread, .compose].contains(mode)
        strip.isHidden = fullPanel || mode == .emojiSearch || mode == .composePrompt
        keyboardView.isHidden = fullPanel || mode == .menu

        var top = L.minY
        if mode == .composePrompt, let bar = composeBar {
            bar.frame = CGRect(x: 0, y: L.minY, width: b.width, height: stripHeight)
            top = bar.frame.maxY
        } else if mode == .emojiSearch, let bar = searchBar {
            bar.frame = CGRect(x: 0, y: L.minY, width: b.width, height: stripHeight + 44)
            top = bar.frame.maxY
        } else if !strip.isHidden {
            strip.frame = CGRect(x: 0, y: L.minY, width: b.width, height: stripHeight)
            top = strip.frame.maxY
        }
        let keysFrame = CGRect(x: 0, y: top, width: b.width, height: L.maxY - top - 4)
        if oneHanded != .off && mode != .emojiSearch && !isPad {
            let width = (b.width * 0.82).rounded()
            let side = b.width - width
            let keysX: CGFloat = oneHanded == .left ? 0 : side
            keyboardView.frame = CGRect(x: keysX, y: keysFrame.minY, width: width, height: keysFrame.height)
            oneHandedColumn.frame = CGRect(x: oneHanded == .left ? width : 0, y: keysFrame.minY + 16,
                                           width: side, height: keysFrame.height - 32)
            oneHandedColumn.isHidden = keyboardView.isHidden
        } else {
            keyboardView.frame = keysFrame
            oneHandedColumn.isHidden = true
        }
        if let panel {
            panel.frame = fullPanel ? CGRect(x: 0, y: 0, width: b.width, height: b.height) : keysFrame
        }
        root.bringSubviewToFront(popupLayer)
    }

    // MARK: Theme

    /// The field's keyboard appearance when the system last switched light/dark. Apps often set it from
    /// their color scheme and don't update it until the field is focused again, so until it changes the
    /// system setting wins.
    private var staleFieldAppearance: UIKeyboardAppearance?

    private var isDark: Bool {
        let traitDark = traitCollection.userInterfaceStyle == .dark
        let field = textDocumentProxy.keyboardAppearance ?? .default
        if let stale = staleFieldAppearance, stale == field { return traitDark }
        return field == .dark || traitDark
    }

    private func resolveTheme() -> KeyboardTheme {
        KeyboardTheme.resolve(ThemeID(rawValue: settings.themeID) ?? .system, dark: isDark)
    }

    private func applyTheme() {
        theme = resolveTheme()
        themeIsDark = isDark
        // Native: keep the system glass backdrop, tinted so busy content behind doesn't show through.
        // The iOS glass theme draws no background: the system keyboard glass shows through.
        // Not fully clear, though: iOS doesn't deliver touches on completely transparent parts of a keyboard, so
        // taps between two keys, or just beside a button's icon, were lost. This much can't be seen.
        root.backgroundColor = theme.isNative ? UIColor(white: theme.isDark ? 0 : 1, alpha: 0.01) : theme.background
        strip.semanticContentAttribute = language.isRTL ? .forceRightToLeft : .forceLeftToRight
        strip.apply(theme: theme)
        keyboardView.update(theme: theme)
        buildOneHandedColumn()
        let views: [UIView?] = [strip, keyboardView, oneHandedColumn, popupLayer, panel, searchBar, composeBar]
        views.forEach(matchThemeStyle)
    }

    /// Re-themes the keys and any open panel when the field or system switched between light and dark.
    private func refreshThemeIfNeeded(force: Bool = false) {
        let wasDark = themeIsDark
        guard force || isDark != wasDark else { return }
        applyTheme()
        rebuild()
        if wasDark != themeIsDark { redrawPanelForTheme() }
    }

    /// Panels take their colors when created; rebuild the open one when light/dark changes. Panels holding
    /// results (Writing tools, Write) or a query (emoji search) are left as they are.
    private func redrawPanelForTheme() {
        switch mode {
        case .menu, .emoji, .clipboard, .textEdit: setMode(mode)
        default: break
        }
    }

    /// System controls inside the keyboard (switches, menus, glass buttons, SF Symbols) follow the theme's
    /// light/dark rather than the system's, so a light theme in dark mode doesn't get dark controls.
    /// Set per subview: overriding the root view would change the trait collection `isDark` reads.
    private func matchThemeStyle(_ view: UIView?) {
        view?.overrideUserInterfaceStyle = theme.isDark ? .dark : .light
    }

    // MARK: Building keys

    private func initialPage() -> KeyboardPage {
        switch textDocumentProxy.keyboardType ?? .default {
        case .numberPad, .decimalPad, .asciiCapableNumberPad: return .numberPad
        case .phonePad: return .phonePad
        case .numbersAndPunctuation: return .symbols
        default: return .letters
        }
    }

    /// The app asked for return to stay off until there is text (search and chat fields do).
    /// Needs every signal to say "empty", so a host that reports text late can't lock the key.
    private var returnDisabled: Bool {
        guard activeField == nil, proxy.enablesReturnKeyAutomatically ?? false else { return false }
        return !proxy.hasText && before.isEmpty && (proxy.documentContextAfterInput ?? "").isEmpty
    }

    private func rebuild() {
        let effectiveShift: ShiftState = language == .arabic ? .off : shift
        let keyboardType = textDocumentProxy.keyboardType ?? .default
        let returnKeyType = textDocumentProxy.returnKeyType ?? .default
        let globe = needsInputModeSwitchKey
        let signature = LayoutSignature(page: page, shift: effectiveShift, language: language, settings: settings,
                                        dark: isDark, keyboardType: keyboardType.rawValue,
                                        returnKeyType: returnKeyType.rawValue, needsGlobe: globe,
                                        returnDisabled: returnDisabled)
        guard signature != builtLayout else { return }
        builtLayout = signature
        let ctx = LayoutContext(page: page, shift: effectiveShift, layout: settings.layout,
                                language: language, settings: settings, theme: theme,
                                keyboardType: keyboardType, returnKeyType: returnKeyType, needsGlobe: globe,
                                returnDisabled: returnDisabled)
        let rows = LayoutBuilder.build(ctx)
        let compactFirst = page == .letters && settings.numberRow && rows.count > 4
        keyboardView.setRows(rows, page: page, theme: theme, settings: settings,
                             firstRowScale: compactFirst ? settings.numberRowSize.scale : 1)
        view.setNeedsLayout()
    }

    func configureGlobeControl(_ control: UIControl) {
        control.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
    }

    var popupContainer: UIView { popupLayer }

    private func buildOneHandedColumn() {
        oneHandedColumn.arrangedSubviews.forEach { $0.removeFromSuperview() }
        func button(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> UIButton {
            let b = UIButton(type: .system)
            b.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18)), for: .normal)
            b.tintColor = theme.stripText
            b.accessibilityLabel = label
            b.addAction(UIAction { _ in action() }, for: .touchUpInside)
            // The whole width of the column, not just the icon.
            b.widthAnchor.constraint(equalToConstant: 56).isActive = true
            b.heightAnchor.constraint(equalToConstant: 56).isActive = true
            return b
        }
        oneHandedColumn.addArrangedSubview(button("arrow.up.left.and.arrow.down.right", "Full width") { [weak self] in
            self?.setOneHanded(.off)
        })
        oneHandedColumn.addArrangedSubview(button(oneHanded == .left ? "chevron.right" : "chevron.left", "Switch side") {
            [weak self] in self?.setOneHanded(self?.oneHanded == .left ? .right : .left)
        })
    }

    private func setOneHanded(_ value: OneHandedMode) {
        oneHanded = value
        KeyboardSettings.set(value.rawValue, for: SettingKey.oneHanded)
        buildOneHandedColumn()
        view.setNeedsLayout()
    }

    // MARK: Text helpers

    private var proxy: UITextDocumentProxy { textDocumentProxy }
    private var before: String { proxy.documentContextBeforeInput ?? "" }

    private static func isWordChar(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "'" || c == "’" }

    private var currentWord: String {
        String(before.reversed().prefix(while: Self.isWordChar).reversed())
    }

    private var previousWord: String? {
        var text = before
        text.removeLast(currentWord.count)
        let trimmed = text.reversed().drop(while: { $0 == " " })
        let word = String(trimmed.prefix(while: Self.isWordChar).reversed())
        return word.isEmpty ? nil : word
    }

    private var atSentenceStart: Bool {
        var text = before
        text.removeLast(currentWord.count)
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return true }
        return trimmed.last.map { ".!?\n".contains($0) } ?? true
    }

    private var learningAllowed: Bool {
        settings.learnWords && !settings.incognito && !(proxy.isSecureTextEntry ?? false)
            && proxy.keyboardType != .emailAddress && proxy.keyboardType != .URL
    }

    private var autocorrectAllowed: Bool {
        guard settings.autoCorrect, proxy.autocorrectionType != .no else { return false }
        let t = proxy.keyboardType ?? .default
        return t != .emailAddress && t != .URL && t != .webSearch && t != .twitter && !(proxy.isSecureTextEntry ?? false)
    }

    private func deleteCharacters(_ count: Int) {
        for _ in 0..<count { proxy.deleteBackward() }
    }

    /// Characters to delete for one "delete word": trailing spaces, then a word or punctuation run.
    private func wordDeleteLength(in text: String) -> Int {
        var chars = Array(text)
        var n = 0
        while let last = chars.last, last == " " || last == "\n" { chars.removeLast(); n += 1 }
        if let last = chars.last, Self.isWordChar(last) {
            while let l = chars.last, Self.isWordChar(l) { chars.removeLast(); n += 1 }
        } else if !chars.isEmpty {
            chars.removeLast(); n += 1
        }
        return max(n, text.isEmpty ? 0 : 1)
    }

    // MARK: Key events

    func keyboardView(_ view: KeyboardView, didEmit event: KeyEvent) {
        // Like iOS, the copied-item suggestion is only offered until you start typing.
        if strip.clipChip != nil, mode == .keys {
            switch event {
            case .insert, .space, .delete, .deleteWord, .deleteWords, .returnKey, .glide: clearClipChip(markUsed: true)
            default: break
            }
        }
        // Typing brings the suggestions back after the bar was swiped to the toolbar.
        if toolbarPinned {
            switch event {
            case .insert, .space, .delete, .deleteWord, .deleteWords, .returnKey, .glide: toolbarPinned = false
            default: break
            }
        }
        if markedAllText != nil, mode == .keys {
            switch event {
            case .insert, .space, .returnKey, .glide:
                clearMarkedSelection(delete: true)
            case .delete, .deleteWord, .deleteWords:
                clearMarkedSelection(delete: true)
                updateSuggestions()
                return
            case .cursorBegan:
                clearMarkedSelection(delete: false)
            default: break
            }
        }
        switch event {
        case .keyDown(let key): feedback(for: key)
        case .insert(let text): insert(text)
        case .delete: deleteBackward()
        case .deleteWord: deleteWord()
        case .deleteWords(let n):
            deletePreviewActive = false
            deleteWords(n)
        case .deletePreview(let n): showDeletePreview(n)
        case .space: space()
        case .returnKey: returnKey()
        case .shiftTap:
            shift = shift == .off ? .on : .off
            rebuild()
        case .shiftDoubleTap:
            shift = .locked
            rebuild()
        case .shiftReleasedAfterUse:
            if shift == .on { shift = .off; rebuild() }
        case .page(let p):
            page = p
            rebuild()
            if p == .letters { updateShiftForContext() }
        case .emoji: setMode(.emoji)
        case .switchLanguage: switchLanguage()
        case .cursorBegan: strip.show(.message("◀  Move cursor  ▶"))
        case .cursor(let n) where activeField != nil:
            // Right-to-left text moves the other way, matching the finger.
            let f = activeField!
            let rtl = (f.text ?? "").unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) }
            f.moveCaret(by: rtl ? -n : n)
        case .cursor(let n):
            proxy.adjustTextPosition(byCharacterOffset: n)
            if n != 0 { haptic?.impactOccurred(intensity: 0.4) }
        case .cursorEnded:
            lastGlide = nil
            lastAutocorrect = nil
            setNeedsSuggestions()
            updateShiftForContext()
        case .glideBegan: break
        case .glide(let points): commitGlide(points)
        }
    }

    /// Same haptic and click as a key, for taps in panels (emoji, emoji search).
    private func panelFeedback(delete: Bool = false) {
        haptic?.impactOccurred()
        haptic?.prepare()
        guard settings.sound else { return }
        if hasFullAccess { AudioServicesPlaySystemSound(delete ? 1155 : 1104) } else { UIDevice.current.playInputClick() }
    }

    private func feedback(for key: Key) {
        haptic?.impactOccurred()
        haptic?.prepare()
        guard settings.sound else { return }
        if hasFullAccess {
            switch key.kind {
            case .delete: AudioServicesPlaySystemSound(1155)
            case .space, .returnKey, .shift, .page, .emoji, .globe: AudioServicesPlaySystemSound(1156)
            default: AudioServicesPlaySystemSound(1104)
            }
        } else {
            UIDevice.current.playInputClick()
        }
    }

    private func insert(_ text: String) {
        if let f = activeField {
            f.insertText(text)
            fieldChanged()
            if mode == .composePrompt, shift == .on { shift = .off; rebuild() }
            return
        }
        let isWordInput = text.count == 1 && Self.isWordChar(text.first!)
        let isSeparator = text.count == 1 && ".,!?;:".contains(text)

        if isWordInput {
            if lastGlide != nil, text.first!.isLetter { proxy.insertText(" ") }
            if settings.autoSpacePunctuation, let last = before.last, ".,!?;:".contains(last),
               proxy.keyboardType != .URL, proxy.keyboardType != .emailAddress {
                proxy.insertText(" ")
            }
            proxy.insertText(text)
        } else if isSeparator {
            if autoSpaceAfterPick, before.hasSuffix(" ") {
                // "word |" + "." -> "word. |"
                proxy.deleteBackward()
                proxy.insertText(text + " ")
            } else if !currentWord.isEmpty {
                commitWord(separator: text)
            } else {
                proxy.insertText(text)
            }
        } else {
            proxy.insertText(text)
        }
        lastGlide = nil
        if !isSeparator || !autoSpaceAfterPick { lastAutocorrect = isSeparator ? lastAutocorrect : nil }
        autoSpaceAfterPick = false
        if shift == .on { shift = .off; rebuild() }
        // Typing a symbol then space returns to letters on iOS; mimic after apostrophe like the system keyboard.
        if page == .symbols && text == "'" { page = .letters; rebuild() }
        updateShiftForContext()
        setNeedsSuggestions()
    }

    /// Applies autocorrect (if any) to the word before the cursor and then inserts the separator.
    private func commitWord(separator: String) {
        let word = currentWord
        let previous = previousWord
        if autocorrectAllowed, !word.isEmpty, !Lexicon.isInsideAddress(before), !rejectedCorrections.contains(word.lowercased()) {
            let set = (suggestionSet?.typed == word) ? suggestionSet : lexicon.suggestions(for: word, previous: previous)
            if let correction = set?.autocorrect, correction != word {
                deleteCharacters(word.count)
                proxy.insertText(correction + separator)
                lastAutocorrect = (word, correction, separator)
                if learningAllowed { lexicon.learn(correction, previous: previous) }
                return
            }
        }
        proxy.insertText(separator)
        lastAutocorrect = nil
        if learningAllowed, !word.isEmpty, lexicon.isKnown(word) || rejectedCorrections.contains(word.lowercased()) {
            lexicon.learn(word, previous: previous)
        }
    }

    private func space() {
        if let f = activeField {
            f.insertText(" ")
            fieldChanged()
            return
        }
        let now = Date().timeIntervalSince1970
        let text = before
        if settings.doubleSpacePeriod, now - lastSpaceTime < 1.2, text.hasSuffix(" "),
           let prior = text.dropLast().last, prior.isLetter || prior.isNumber || prior == ")" || prior == "\"" {
            proxy.deleteBackward()
            proxy.insertText(". ")
            lastSpaceTime = 0
            lastAutocorrect = nil
        } else if lastGlide != nil {
            proxy.insertText(" ")
            lastSpaceTime = now
        } else if !currentWord.isEmpty {
            commitWord(separator: " ")
            lastSpaceTime = now
        } else {
            proxy.insertText(" ")
            lastSpaceTime = now
        }
        lastGlide = nil
        autoSpaceAfterPick = false
        if shift == .on { shift = .off; rebuild() }
        updateShiftForContext()
        setNeedsSuggestions()
    }

    private func returnKey() {
        if mode == .emojiSearch { return }
        if mode == .composePrompt { startCompose(); return }
        if returnDisabled { return }
        if !currentWord.isEmpty, proxy.returnKeyType == .default || proxy.returnKeyType == nil {
            commitWord(separator: "\n")
        } else {
            proxy.insertText("\n")
        }
        lastGlide = nil
        autoSpaceAfterPick = false
        updateShiftForContext()
        setNeedsSuggestions()
    }

    private func deleteBackward() {
        if let f = activeField {
            f.deleteBackward()
            fieldChanged()
            return
        }
        let text = before
        if let ac = lastAutocorrect, text.hasSuffix(ac.corrected + ac.separator) {
            // Undo autocorrect: restore what the user actually typed.
            deleteCharacters(ac.corrected.count + ac.separator.count)
            proxy.insertText(ac.original)
            // Learned when the word is finished, like any other: learning it here too would count one
            // undo as two uses and turn this correction off for good.
            rejectedCorrections.insert(ac.original.lowercased())
            if learningAllowed { lexicon.unlearn(ac.corrected, previous: previousWord) }
            lastAutocorrect = nil
        } else if let glide = lastGlide, text.hasSuffix(glide.word) {
            // Gboard deletes a whole glided word at once.
            deleteCharacters(glide.word.count + (glide.spaceBefore ? 1 : 0))
            if learningAllowed { lexicon.unlearn(glide.word, previous: currentWord.isEmpty ? previousWord : currentWord) }
            lastGlide = nil
        } else {
            proxy.deleteBackward()
            lastAutocorrect = nil
            lastGlide = nil
        }
        autoSpaceAfterPick = false
        updateShiftForContext()
        setNeedsSuggestions()
    }

    private func deleteWord() {
        if let f = activeField {
            // A selection goes in one press; otherwise the word before the caret (and the spaces after it).
            let n = f.hasSelection ? 1 : wordDeleteLength(in: f.textBeforeCaret)
            for _ in 0..<max(n, 1) { f.deleteBackward() }
            fieldChanged()
            return
        }
        deleteWords(1)
    }

    /// Deletes `n` words back from the cursor in one go (delete-swipe), measuring them on a copy of the text.
    private func deleteWords(_ n: Int) {
        if mode == .composePrompt || mode == .emojiSearch {
            for _ in 0..<n { deleteWord() }
            return
        }
        var text = before
        var total = 0
        for _ in 0..<n {
            let len = wordDeleteLength(in: text)
            guard len > 0 else { break }
            total += len
            text = String(text.dropLast(len))
        }
        deleteCharacters(total)
        lastAutocorrect = nil
        lastGlide = nil
        updateShiftForContext()
        setNeedsSuggestions()
    }

    private func showDeletePreview(_ n: Int) {
        guard n > 0 else {
            deletePreviewActive = false
            updateSuggestions()
            return
        }
        deletePreviewActive = true
        var text = before
        var removed = ""
        for _ in 0..<n {
            let len = wordDeleteLength(in: text)
            guard len > 0 else { break }
            removed = String(text.suffix(len)) + removed
            text = String(text.dropLast(len))
        }
        let shown = removed.trimmingCharacters(in: .whitespacesAndNewlines)
        strip.show(.message(shown.isEmpty ? "Nothing to delete" : "Delete “\(shown.suffix(28))”"))
    }

    // MARK: Shift / auto-capitalization

    private func switchLanguage(to target: KeyboardLanguage? = nil) {
        let list = settings.languages
        guard list.count > 1 || target != nil else { return }
        let next = target ?? list[((list.firstIndex(of: language) ?? 0) + 1) % list.count]
        language = next
        UserDefaults.standard.set(next.rawValue, forKey: Self.languageKey)
        if page == .moreSymbols { page = .symbols }
        lastGlide = nil
        lastAutocorrect = nil
        suggestionSet = nil
        shift = .off
        applyTheme()
        rebuild()
        updateShiftForContext()
        strip.show(.message(next.name))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in self?.updateSuggestions() }
    }

    private func updateShiftForContext() {
        guard page == .letters, shift != .locked else { return }
        guard language != .arabic else {
            if shift != .off { shift = .off; rebuild() }
            return
        }
        let wanted: Bool
        if !settings.autoCapitalize {
            wanted = false
        } else {
            switch proxy.autocapitalizationType ?? .sentences {
            case .none: wanted = false
            case .allCharacters: wanted = true
            case .words: wanted = before.isEmpty || before.last == " " || before.last == "\n"
            default:
                let text = before
                if text.isEmpty {
                    wanted = true
                } else if text.last == "\n" {
                    wanted = true
                } else if text.last == " " {
                    let trimmed = text.trimmingCharacters(in: .whitespaces)
                    wanted = trimmed.isEmpty || ".!?".contains(trimmed.last!)
                } else {
                    wanted = false
                }
            }
        }
        let newShift: ShiftState = wanted ? .on : .off
        if newShift != shift {
            shift = newShift
            rebuild()
        }
    }

    // MARK: Suggestions

    private static func isCardField(_ type: UITextContentType?) -> Bool {
        guard let type else { return false }
        return [.creditCardNumber, .creditCardExpiration, .creditCardExpirationMonth, .creditCardExpirationYear,
                .creditCardName, .creditCardGivenName, .creditCardFamilyName, .creditCardSecurityCode].contains(type)
    }

    /// Updates the suggestion bar once the current events are handled, so a burst of key presses
    /// (or a key press followed by the host's textDidChange) computes suggestions once.
    private func setNeedsSuggestions() {
        guard !suggestionsPending else { return }
        suggestionsPending = true
        DispatchQueue.main.async { [weak self] in
            guard let self, self.suggestionsPending else { return }
            self.updateSuggestions()
        }
    }

    private func updateSuggestions() {
        suggestionsPending = false
        guard mode == .keys || mode == .menu else { return }
        if deletePreviewActive { return }
        if mode == .menu { strip.show(.message("Tools")); return }
        if toolbarPinned { strip.show(.toolbar); return }
        // Saved cards in card fields (or when picked from the tools menu).
        if settings.autofill, !(proxy.isSecureTextEntry ?? false), showCardsOnce || Self.isCardField(proxy.textContentType) {
            let cardOffers = AutoFillSuggester.cardOffers(cards: savedCards, contentType: proxy.textContentType,
                                                          before: before, force: showCardsOnce)
            if !cardOffers.isEmpty {
                var items: [StripSuggestion] = cardOffers.map {
                    switch $0 {
                    case .number(let card):
                        return StripSuggestion(text: card.nickname.isEmpty ? card.masked : "\(card.nickname) ••\(card.last4)",
                                               autofillReplacing: 0, cardID: card.id)
                    case .text(let value):
                        return StripSuggestion(text: value, autofillReplacing: 0)
                    }
                }
                items[0].isPrimary = true
                strip.show(.suggestions(items))
                return
            }
        }
        // The user's own details first, like iOS AutoFill (also in phone-pad fields).
        if settings.autofill, !(proxy.isSecureTextEntry ?? false) {
            let copiedCode = copiedCodeSource()
            let offers = AutoFillSuggester.offers(
                profile: autofillProfile, contentType: proxy.textContentType, keyboardType: proxy.keyboardType ?? .default,
                before: before, currentWord: currentWord,
                clipboardText: copiedCode)
            if !offers.isEmpty {
                let code = AutoFillSuggester.oneTimeCode(in: copiedCode)
                var items = offers.map {
                    StripSuggestion(text: $0.value, autofillReplacing: $0.replacing, isCopiedCode: $0.value == code)
                }
                items[0].isPrimary = true
                strip.show(.suggestions(items))
                return
            }
            // A field Flux could fill, but nothing is saved for it yet: say so, one tap from setting it up.
            if !AppGroup.defaults.bool(forKey: SettingKey.autofillEditorOpen),
               let prompt = AutoFillSuggester.setupPrompt(
                profile: autofillProfile, hasCards: Self.isCardField(proxy.textContentType) && !savedCards.isEmpty,
                contentType: proxy.textContentType, keyboardType: proxy.keyboardType ?? .default, before: before) {
                strip.show(.suggestions([StripSuggestion(text: prompt + " ›", opensAutoFillSetup: true)]))
                return
            }
        }
        let t = proxy.keyboardType ?? .default
        let numeric = [.numberPad, .decimalPad, .phonePad, .asciiCapableNumberPad].contains(t)
        // Word suggestions are noise in addresses: "name@example.com" isn't made of words.
        let addressField = [.emailAddress, .URL, .webSearch].contains(t)
            || [UITextContentType.emailAddress, .URL, .username].contains(proxy.textContentType ?? UITextContentType(rawValue: ""))
        guard settings.showSuggestions, !numeric, !addressField, !(proxy.isSecureTextEntry ?? false) else {
            suggestionSet = nil
            strip.show(.toolbar)
            return
        }

        if let glide = lastGlide, before.hasSuffix(glide.word) {
            var items = [StripSuggestion(text: glide.word, isPrimary: true)]
            items += glide.alternatives.prefix(2).map { StripSuggestion(text: $0) }
            if items.count == 3 { items.swapAt(0, 1) }
            strip.show(.suggestions(items))
            return
        }

        // Right after the keyboard starts, the word list may still be loading in the background. Don't wait
        // for it here (that blocked the first opening for ~80 ms); suggestions appear once it's ready.
        guard lexicon.isLoaded else {
            suggestionSet = nil
            strip.show(.toolbar)
            return
        }

        let word = currentWord
        // Never echo long numbers (card or account numbers) in the bar.
        if word.count >= 6 && word.allSatisfy(\.isNumber) {
            suggestionSet = nil
            strip.show(.toolbar)
            return
        }
        if !word.isEmpty {
            let set = lexicon.suggestions(for: word, previous: previousWord)
            suggestionSet = set
            var left: StripSuggestion
            var middle: StripSuggestion
            var others = set.candidates
            if let auto = set.autocorrect, autocorrectAllowed, !Lexicon.isInsideAddress(before), !rejectedCorrections.contains(word.lowercased()) {
                left = StripSuggestion(text: word, isVerbatim: true)
                middle = StripSuggestion(text: auto, isPrimary: true)
                others.removeAll { $0 == auto }
            } else if let expansion = lexicon.shortcut(for: word) {
                left = StripSuggestion(text: word, isVerbatim: true)
                middle = StripSuggestion(text: expansion, isPrimary: true)
            } else if set.isKnown && isWholeWord(word) {
                middle = StripSuggestion(text: word, isPrimary: true)
                left = StripSuggestion(text: others.isEmpty ? "" : others.removeFirst())
            } else {
                left = StripSuggestion(text: word, isVerbatim: true)
                middle = StripSuggestion(text: others.isEmpty ? "" : others.removeFirst())
            }
            var right = StripSuggestion(text: others.first ?? "")
            if settings.emojiSuggestions, let emoji = EmojiData.suggestions(for: word).first {
                right = StripSuggestion(text: emoji, isEmoji: true)
            }
            strip.show(.suggestions([left, middle, right].filter { !$0.text.isEmpty }))
            return
        }

        suggestionSet = nil
        if settings.nextWord, !before.isEmpty, before.last == " " {
            let prev = previousWord
            var items = lexicon.predictions(after: prev, sentenceStart: atSentenceStart)
                .map { StripSuggestion(text: shift.isUpper ? $0.prefix(1).uppercased() + $0.dropFirst() : $0) }
            if items.count >= 2 { items[0].isPrimary = true; items.swapAt(0, 1) }   // Best guess in the middle.
            if settings.emojiSuggestions, let prev, let emoji = EmojiData.suggestions(for: prev).first, items.count >= 3 {
                items[2] = StripSuggestion(text: emoji, isEmoji: true)
            }
            if !items.isEmpty { strip.show(.suggestions(Array(items.prefix(3)))); return }
        }
        strip.show(.toolbar)
    }

    /// A single letter is usually the start of a word ("t" → "the"), so it only counts as finished
    /// when it's a real one-letter word.
    private func isWholeWord(_ word: String) -> Bool {
        guard word.count == 1 else { return true }
        let singles: Set<String> = language == .arabic ? ["و", "ب", "ل", "ك", "ف"] : ["a", "i"]
        return singles.contains(word.lowercased())
    }

    private func pick(_ s: StripSuggestion) {
        if s.opensAutoFillSetup {
            openContainerApp(path: "autofill")
            return
        }
        if let id = s.cardID {
            showCardsOnce = false
            Task { @MainActor [weak self] in
                do {
                    let number = try await CardStore.number(for: id, reason: "Fill your card number")
                    self?.proxy.insertText(number)
                    self?.updateSuggestions()
                } catch {
                    self?.strip.show(.message("Card not filled"))
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in self?.updateSuggestions() }
                }
            }
            return
        }
        if let replacing = s.autofillReplacing {
            if s.isCopiedCode { UserDefaults.standard.set(UIPasteboard.general.changeCount, forKey: Self.usedCodeCountKey) }
            deleteCharacters(replacing)
            proxy.insertText(s.text)
            lastGlide = nil
            lastAutocorrect = nil
            autoSpaceAfterPick = false
            updateShiftForContext()
            updateSuggestions()
            return
        }
        if s.isEmoji {
            if !currentWord.isEmpty { proxy.insertText(" ") }
            proxy.insertText(s.text)
            EmojiPanel.recordRecent(s.text)
            lastGlide = nil
            updateSuggestions()
            return
        }
        if let glide = lastGlide, before.hasSuffix(glide.word) {
            deleteCharacters(glide.word.count)
            let replacement = lexicon.matchCase(s.text, to: glide.word)
            proxy.insertText(replacement)
            lastGlide = (replacement, glide.alternatives.filter { $0 != s.text } + [glide.word], glide.spaceBefore)
            if learningAllowed {
                lexicon.unlearn(glide.word, previous: previousWord)
                lexicon.learn(replacement, previous: previousWord)
            }
            updateSuggestions()
            return
        }
        let word = currentWord
        let previous = previousWord
        deleteCharacters(word.count)
        proxy.insertText(s.text + " ")
        autoSpaceAfterPick = true
        lastAutocorrect = nil
        if s.isVerbatim { rejectedCorrections.insert(s.text.lowercased()) }
        if learningAllowed { lexicon.learn(s.text, previous: previous, weight: s.isVerbatim ? 2 : 1) }
        if shift == .on { shift = .off; rebuild() }
        updateShiftForContext()
        setNeedsSuggestions()
    }

    // MARK: Glide

    private func commitGlide(_ points: [CGPoint]) {
        let previous = currentWord.isEmpty ? previousWord : currentWord
        let words = GlideDecoder.decode(points: points, centers: keyboardView.letterCenters,
                                        keyWidth: keyboardView.keyWidth, lexicon: lexicon, previous: previous)
        guard var word = words.first else {
            strip.show(.message("No match — try again"))
            return
        }
        let capitalize = shift.isUpper || (settings.autoCapitalize && atSentenceStart && currentWord.isEmpty
                                           && proxy.autocapitalizationType != UITextAutocapitalizationType.none)
        if shift == .locked {
            word = word.uppercased()
        } else if capitalize {
            word = word.prefix(1).uppercased() + word.dropFirst()
        }
        let last = before.last
        let needsSpace = last != nil && last != " " && last != "\n" && !"([{\"'/@#".contains(last!)
        proxy.insertText((needsSpace ? " " : "") + word)
        let alternatives = words.dropFirst().map { shift == .locked ? $0.uppercased() : (capitalize ? $0.prefix(1).uppercased() + $0.dropFirst() : $0) }
        lastGlide = (word, Array(alternatives), needsSpace)
        lastAutocorrect = nil
        autoSpaceAfterPick = false
        if learningAllowed { lexicon.learn(word, previous: previous) }
        if shift == .on { shift = .off; rebuild() }
        setNeedsSuggestions()
    }

    // MARK: Strip wiring

    private func wireStrip() {
        strip.onSuggestion = { [weak self] s in self?.pick(s) }
        strip.onSuggestionTouchDown = { [weak self] in self?.panelFeedback() }
        strip.onSwipe = { [weak self] direction in
            guard let self, self.mode == .keys else { return }
            if direction == .left, !self.toolbarPinned {
                self.toolbarPinned = true
                self.strip.nextSlide = .fromRight
            } else if direction == .right, self.toolbarPinned {
                self.toolbarPinned = false
                self.strip.nextSlide = .fromLeft
            } else {
                return
            }
            self.panelFeedback()
            self.updateSuggestions()
        }
        strip.onLongPress = { [weak self] s in
            guard let self, !s.isEmoji, !s.isVerbatim, !s.opensAutoFillSetup, s.autofillReplacing == nil else { return }
            self.strip.show(.confirmRemove(s.text))
        }
        strip.onConfirmRemove = { [weak self] confirmed in
            guard let self else { return }
            if confirmed, let word = self.pendingRemoval { self.lexicon.block(word) }
            self.updateSuggestions()
        }
        strip.onMenu = { [weak self] in
            guard let self else { return }
            self.setMode(self.mode == .menu ? .keys : .menu)
        }
        strip.onDismiss = { [weak self] in
            if self?.strip.clipChip != nil { self?.clearClipChip(markUsed: true) }
            // Commit a Select all highlight while the field can still take it (not while closing).
            self?.clearMarkedSelection(delete: false)
            self?.dismissKeyboard()
        }
        strip.onMenuLongPress = { [weak self] in self?.startProofread() }
        strip.onToolbar = { [weak self] action in self?.perform(action) }
        strip.onPasteChip = { [weak self] in
            guard let self, let clip = self.recentClip else { return }
            if clip.item.isImage {
                // It's already on the clipboard, and keyboards can only type text: say how to paste it.
                self.clearClipChip()
                self.flash("Long-press the text field and tap Paste")
                return
            }
            self.useClip(clip.item)
        }
        strip.onClipPermission = { [weak self] in
            // After allowing paste in Settings, try reading this copy again.
            UserDefaults.standard.removeObject(forKey: Self.clipTextCountKey)
            self?.strip.clipChip = nil
            self?.openContainerApp(path: "pastepermission")
        }
        strip.onFullAccessChip = { [weak self] in self?.openContainerApp(path: "fullaccess") }
    }

    private var pendingRemoval: String? {
        // The word shown in the confirm prompt is the last long-pressed suggestion.
        strip.lastConfirmWord
    }

    private func perform(_ action: ToolbarAction) {
        switch action {
        case .selectAll:
            // Selects everything and opens Text editing, where Copy, Cut, Delete and Paste act on it.
            setMode(.textEdit)
            edit(.selectAll)
        case .proofread: startProofread()
        case .write: openCompose()
        case .emoji: setMode(.emoji)
        case .clipboard: setMode(.clipboard)
        case .textEdit: setMode(.textEdit)
        case .oneHanded: setOneHanded(oneHanded == .off ? .right : .off); setMode(.keys)
        case .settings: openContainerApp()
        }
    }

    // MARK: Modes / panels

    /// Removes any panel or bar shown over or instead of the keys.
    private func tearDownPanels(keepingJobFor newMode: Mode? = nil) {
        if newMode != .proofread { proofreadJob?.cancel() }
        if newMode != .compose { composeJob?.cancel() }
        if newMode != .textEdit {
            editJob?.cancel()
            if newMode != .keys && newMode != .emoji && newMode != .emojiSearch && newMode != .clipboard {
                clearMarkedSelection(delete: false)
            }
        }
        panel?.removeFromSuperview()
        panel = nil
        searchBar?.removeFromSuperview()
        searchBar = nil
        composeBar?.removeFromSuperview()
        composeBar = nil
    }

    private func setMode(_ newMode: Mode) {
        let previousMode = mode
        tearDownPanels(keepingJobFor: newMode)
        mode = newMode
        strip.menuExpanded = newMode == .menu

        switch newMode {
        case .keys:
            if page != .letters && page != .numberPad && page != .phonePad { page = .letters }
            rebuild()
        case .menu:
            let p = MenuPanel(theme: theme, settings: settings, language: language, hasFullAccess: hasFullAccess,
                              animateIn: previousMode != .menu)
            p.onFullAccess = { [weak self] in self?.openContainerApp(path: "fullaccess") }
            p.onTile = { [weak self] tile in self?.handleMenu(tile) }
            panel = p
        case .emoji:
            let p = EmojiPanel(theme: theme, lettersLabel: language == .arabic ? "أبج" : "ABC")
            p.onEmoji = { [weak self] e in self?.insertFromPanel(e, emoji: true) }
            p.onTouchFeedback = { [weak self] in self?.panelFeedback() }
            p.onDelete = { [weak self] in
                self?.panelFeedback(delete: true)
                self?.proxy.deleteBackward()
            }
            p.onABC = { [weak self] in self?.setMode(.keys) }
            p.onSearch = { [weak self] in self?.setMode(.emojiSearch) }
            panel = p
        case .emojiSearch:
            emojiQuery = ""
            page = .letters
            shift = .off
            let bar = EmojiSearchBar(theme: theme)
            bar.onCancel = { [weak self] in self?.setMode(.emoji) }
            bar.onEmoji = { [weak self] e in self?.insertFromPanel(e, emoji: true) }
            bar.onTouchFeedback = { [weak self] in self?.panelFeedback() }
            bar.onChange = { [weak self] in self?.fieldChanged() }
            matchThemeStyle(bar)
            root.addSubview(bar)
            searchBar = bar
            rebuild()
            refreshEmojiSearch()
            bar.focus()
        case .clipboard:
            if settings.clipboard && hasFullAccess { ClipboardStore.captureIfChanged() }
            let p = ClipboardPanel(theme: theme, hasFullAccess: hasFullAccess, enabled: settings.clipboard)
            p.onBack = { [weak self] in self?.setMode(.keys) }
            p.onPaste = { [weak self] item in self?.useClip(item) }
            panel = p
        case .textEdit:
            let p = TextEditPanel(theme: theme)
            if allSelected { p.setAllSelected(true) }
            p.onBack = { [weak self] in self?.setMode(.keys) }
            p.onAction = { [weak self] a in self?.edit(a) }
            p.onFeedback = { [weak self] a in self?.panelFeedback(delete: a == .delete || a == .deleteWord || a == .cut) }
            panel = p
        case .composePrompt:
            page = .letters
            if language != .arabic && composeQuery.isEmpty { shift = .on }
            let bar = ComposeBar(theme: theme)
            bar.onClose = { [weak self] in self?.setMode(.keys) }
            bar.onWrite = { [weak self] in self?.startCompose() }
            bar.onChange = { [weak self] in self?.fieldChanged() }
            bar.update(query: composeQuery)
            matchThemeStyle(bar)
            root.addSubview(bar)
            composeBar = bar
            rebuild()
            bar.focus()
        case .compose:
            let p = ComposePanel(theme: theme, prompt: composeQuery)
            p.onEditPrompt = { [weak self] in self?.setMode(.composePrompt) }
            p.onRetry = { [weak self] in self?.startCompose() }
            p.onInsert = { [weak self] in self?.insertComposeDraft() }
            panel = p
        case .proofread:
            let p = ProofreadPanel(theme: theme, scope: proofreadScopeTitle, task: writingTask)
            p.onBack = { [weak self] in self?.setMode(.keys) }
            p.onReplace = { [weak self] in self?.applyProofread() }
            panel = p
        }
        if let panel {
            panel.backgroundColor = .clear
            matchThemeStyle(panel)
            root.addSubview(panel)
        }
        // Re-showing the same panel (e.g. after toggling a tile) updates it in place, without animating.
        // Like iOS, switching between the keys and emoji is a cut: fading the incoming view in from
        // invisible showed an empty keyboard for a frame and made emoji feel slow.
        let emojiSwitch = newMode == .emoji || previousMode == .emoji
        if previousMode != newMode && !emojiSwitch { animateModeChange(to: newMode) }
        if newMode == .keys || newMode == .menu { updateSuggestions() }
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

    // MARK: Write (compose)

    private func openCompose() {
        guard Composer.isAvailable else {
            flash("Write needs Apple Intelligence")
            return
        }
        composeQuery = ""
        setMode(.composePrompt)
    }

    /// The real text field Flux's keys type into right now (Write prompt or emoji search), if any.
    private var activeField: KeyboardTextField? {
        switch mode {
        case .composePrompt: return composeBar?.field
        case .emojiSearch: return searchBar?.field
        default: return nil
        }
    }

    /// Reads the active field back after any edit, from a key or from the field's own edit menu.
    private func fieldChanged() {
        switch mode {
        case .composePrompt:
            composeQuery = composeBar?.field.text ?? ""
            composeBar?.update(query: composeQuery)
        case .emojiSearch:
            emojiQuery = (searchBar?.field.text ?? "").lowercased()
            refreshEmojiSearch()
        default: break
        }
    }

    private func startCompose() {
        let request = composeQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !request.isEmpty else { return }
        composeDraft = ""
        if mode == .compose, let p = panel as? ComposePanel { p.showWriting() } else { setMode(.compose) }
        guard let p = panel as? ComposePanel else { return }
        let context = (proxy.documentContextBeforeInput ?? "") + (proxy.documentContextAfterInput ?? "")
        composeJob?.cancel()
        composeJob = Task { @MainActor [weak self, weak p] in
            do {
                let text = try await Composer.write(request: request, context: context) { partial in
                    p?.showDraft(partial, done: false)
                }
                guard !Task.isCancelled else { return }
                self?.composeDraft = text
                p?.showDraft(text, done: true)
            } catch is CancellationError {
            } catch {
                p?.showError((error as? LocalizedError)?.errorDescription ?? "Couldn't write that. Tap ↻ to try again.")
            }
        }
    }

    private func insertComposeDraft() {
        guard !composeDraft.isEmpty else { return }
        var text = composeDraft
        if let last = before.last, !last.isWhitespace { text = (composeDraft.contains("\n") ? "\n" : " ") + text }
        insertFromPanel(text, emoji: false)
        composeQuery = ""
        setMode(.keys)
        strip.show(.message("Inserted"))
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.updateSuggestions() }
    }

    // MARK: Proofread

    /// Opens Writing tools on the selection if there is one, otherwise the whole field.
    private func startProofread() { startWriting(.proofread) }

    private func startWriting(_ task: WritingTask) {
        let selected = proxy.selectedText ?? ""
        let isSelection = !selected.isEmpty
        proofreadScopeTitle = isSelection ? "selection" : "all text"
        proofreadResult = nil
        writingSource = nil
        writingCache = [:]
        proofreadIsSelection = isSelection
        writingTask = task
        setMode(.proofread)
        guard let panel = panel as? ProofreadPanel else { return }
        panel.onSelectTask = { [weak self] t in self?.runWriting(t) }
        panel.showLoading(isSelection ? "Working…" : "Reading your text…", engine: Proofreader.engine(for: language))
        proofreadJob?.cancel()
        proofreadJob = Task { @MainActor [weak self] in
            guard let self else { return }
            var text = selected
            var complete = true
            if !isSelection {
                let snapshot = await DocumentText.readAll(self.proxy)
                text = snapshot.text
                complete = snapshot.complete
            }
            guard !Task.isCancelled, self.mode == .proofread else { return }
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                panel.showMessage("There's no text to work on yet.")
                return
            }
            self.writingSource = (text, complete)
            self.runWriting(task)
        }
    }

    /// Runs a writing task on the text already read; results are cached per task.
    private func runWriting(_ task: WritingTask) {
        writingTask = task
        guard let panel = panel as? ProofreadPanel, let source = writingSource else { return }
        if let cached = writingCache[task] {
            proofreadResult = cached
            panel.show(cached, rtl: language.isRTL, partial: !source.complete)
            return
        }
        let engine = Proofreader.engine(for: language)
        if engine == .basic && !Proofreader.hasFallback(task) {
            proofreadResult = nil
            panel.showMessage("\(task.title) needs Apple Intelligence. Turn it on in Settings › Apple Intelligence & Siri.")
            return
        }
        panel.showLoading(task == .proofread ? "Checking…" : "Rewriting…", engine: engine)
        proofreadJob?.cancel()
        proofreadJob = Task { @MainActor [weak self] in
            guard let self else { return }
            let result = await Proofreader.run(task, on: source.text, language: self.language, lexicon: self.lexicon)
            guard !Task.isCancelled, self.mode == .proofread, self.writingTask == task else { return }
            guard let result, result.hasChanges || task == .proofread else {
                self.proofreadResult = nil
                panel.showMessage("Couldn't make a good \(task.title.lowercased()) version. Tap \(task.title) to try again.")
                return
            }
            self.writingCache[task] = result
            self.proofreadResult = result
            panel.show(result, rtl: self.language.isRTL, partial: !source.complete)
        }
    }

    private func applyProofread() {
        guard let result = proofreadResult, result.hasChanges else { setMode(.keys); return }
        let isSelection = proofreadIsSelection
        Task { @MainActor [weak self] in
            guard let self else { return }
            if isSelection {
                // Inserting while text is selected replaces the selection.
                self.proxy.insertText(result.corrected)
            } else {
                await DocumentText.replaceAll(self.proxy, original: result.original, corrected: result.corrected)
            }
            self.lastGlide = nil
            self.lastAutocorrect = nil
            self.setMode(.keys)
            self.strip.show(.message(result.task == .proofread ? "Fixes applied" : "\(result.task.title) version applied"))
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in self?.updateSuggestions() }
        }
    }

    /// Panels slide up and fade in; returning to the keys fades them back in.
    private func animateModeChange(to newMode: Mode) {
        guard Motion.enabled else { return }
        let incoming: [UIView]
        switch newMode {
        case .keys: incoming = [keyboardView, strip]
        case .emojiSearch: incoming = [searchBar, keyboardView].compactMap { $0 }
        case .composePrompt: incoming = [composeBar].compactMap { $0 }
        default: incoming = [panel].compactMap { $0 }
        }
        for view in incoming {
            view.alpha = 0
            view.transform = CGAffineTransform(translationX: 0, y: newMode == .keys ? 6 : 14)
            Motion.spring(0.34, damping: 0.86) {
                view.alpha = 1
                view.transform = .identity
            }
        }
    }

    /// Text inserted from a panel ends any glide / auto-space state from the keys.
    private func insertFromPanel(_ text: String, emoji: Bool) {
        if markedAllText != nil { clearMarkedSelection(delete: true) }
        proxy.insertText(text)
        if emoji { EmojiPanel.recordRecent(text) }
        lastGlide = nil
        lastAutocorrect = nil
        autoSpaceAfterPick = false
    }

    private func handleMenu(_ tile: MenuTile) {
        switch tile {
        case .proofread: startProofread()
        case .rewrite: startWriting(.friendly)
        case .cards:
            if savedCards.isEmpty {
                setMode(.keys)
                flash("Add cards in the Flux app › AutoFill")
            } else {
                showCardsOnce = true
                setMode(.keys)
            }
        case .write: openCompose()
        case .emoji: setMode(.emoji)
        case .clipboard: setMode(.clipboard)
        case .selectAll:
            setMode(.textEdit)
            edit(.selectAll)
        case .textEdit: setMode(.textEdit)
        case .settings: openContainerApp()
        case .oneHanded:
            setOneHanded(oneHanded == .off ? .right : .off)
            setMode(.keys)
        case .numberRow:
            // Cycles off → compact → medium → full → off.
            if !settings.numberRow {
                settings.numberRow = true
                settings.numberRowSize = .compact
            } else if let next = NumberRowSize.allCases.drop(while: { $0 != settings.numberRowSize }).dropFirst().first {
                settings.numberRowSize = next
            } else {
                settings.numberRow = false
            }
            KeyboardSettings.set(settings.numberRow, for: SettingKey.numberRow)
            KeyboardSettings.set(settings.numberRowSize.rawValue, for: SettingKey.numberRowSize)
            rebuild()
            setMode(.menu)
        case .glide:
            settings.glideTyping.toggle()
            KeyboardSettings.set(settings.glideTyping, for: SettingKey.glideTyping)
            setMode(.menu)
        case .autocorrect:
            settings.autoCorrect.toggle()
            KeyboardSettings.set(settings.autoCorrect, for: SettingKey.autoCorrect)
            setMode(.menu)
        case .language:
            switchLanguage(to: language == .english ? .arabic : .english)
            setMode(.keys)
        case .incognito:
            settings.incognito.toggle()
            KeyboardSettings.set(settings.incognito, for: SettingKey.incognito)
            setMode(.menu)
        }
    }

    private func refreshEmojiSearch() {
        searchBar?.update(query: emojiQuery, results: emojiQuery.trimmingCharacters(in: .whitespaces).isEmpty
                            ? EmojiPanel.recentOrDefault
                            : EmojiData.search(emojiQuery.trimmingCharacters(in: .whitespaces)))
    }

    // MARK: Text editing

    private func setAllSelected(_ selected: Bool) {
        allSelected = selected
        (panel as? TextEditPanel)?.setAllSelected(selected)
    }

    private func clearMarkedSelection(delete: Bool) {
        guard let text = markedAllText else {
            if allSelected { setAllSelected(false) }
            return
        }
        markedAllText = nil
        setAllSelected(false)
        if delete {
            proxy.setMarkedText("", selectedRange: NSRange(location: 0, length: 0))
        } else {
            // Collapse the highlight to a cursor at the end first: some text views keep text marked
            // (underlined, cursor at the start) when it's committed while a range inside it is selected.
            proxy.setMarkedText(text, selectedRange: NSRange(location: DocumentText.offset(of: text), length: 0))
        }
        proxy.unmarkText()
    }

    private func edit(_ action: EditAction) {
        switch action {
        case .selectAll:
            if allSelected {
                clearMarkedSelection(delete: false)
                return
            }
            let hasText = !before.isEmpty || !(proxy.documentContextAfterInput ?? "").isEmpty || !(proxy.selectedText ?? "").isEmpty
            guard hasText else { flash("Nothing to select"); return }
            editJob?.cancel()
            editJob = Task { @MainActor [weak self] in
                guard let self else { return }
                let text = await DocumentText.selectAll(self.proxy)
                guard !Task.isCancelled, !text.isEmpty else {
                    self.flash("Nothing to select")
                    return
                }
                self.markedAllText = text
                self.setAllSelected(true)
            }
        case .left:
            if let text = markedAllText {
                clearMarkedSelection(delete: false)
                proxy.adjustTextPosition(byCharacterOffset: -DocumentText.offset(of: text))
                return
            }
            proxy.adjustTextPosition(byCharacterOffset: -1)
        case .right:
            if markedAllText != nil {
                clearMarkedSelection(delete: false)
                return
            }
            proxy.adjustTextPosition(byCharacterOffset: 1)
        case .wordLeft:
            clearMarkedSelection(delete: false)
            proxy.adjustTextPosition(byCharacterOffset: -wordDeleteLength(in: before))
        case .wordRight:
            clearMarkedSelection(delete: false)
            let after = proxy.documentContextAfterInput ?? ""
            proxy.adjustTextPosition(byCharacterOffset: wordDeleteLength(in: String(after.reversed())))
        case .lineStart:
            if let text = markedAllText {
                clearMarkedSelection(delete: false)
                proxy.adjustTextPosition(byCharacterOffset: -DocumentText.offset(of: text))
                return
            }
            let line = before.split(separator: "\n", omittingEmptySubsequences: false).last ?? ""
            proxy.adjustTextPosition(byCharacterOffset: -line.count)
        case .lineEnd:
            if markedAllText != nil {
                clearMarkedSelection(delete: false)
                return
            }
            let after = proxy.documentContextAfterInput ?? ""
            let line = after.split(separator: "\n", omittingEmptySubsequences: false).first ?? ""
            proxy.adjustTextPosition(byCharacterOffset: line.count)
        case .copy, .cut:
            if let text = markedAllText {
                guard hasFullAccess else { flash("Copy needs Full Access"); return }
                copyToSystem(text)
                clearMarkedSelection(delete: action == .cut)
                flash(action == .cut ? "Cut all text" : "Copied all text")
                updateSuggestions()
                return
            }
            guard let selected = proxy.selectedText, !selected.isEmpty else {
                flash("Tap Select all, or select text in the app"); return
            }
            guard hasFullAccess else { flash("Copy needs Full Access"); return }
            copyToSystem(selected)
            if action == .cut { proxy.deleteBackward() }
        case .paste:
            if markedAllText != nil {
                guard hasFullAccess else { flash("Paste needs Full Access"); return }
                let board = UIPasteboard.general
                let count = board.changeCount
                guard let text = clipText(board, count: count) ?? ClipboardStore.readText(board) else { return }
                rememberClipText(text, count: board.changeCount)
                markedAllText = nil
                setAllSelected(false)
                proxy.setMarkedText(text, selectedRange: NSRange(location: DocumentText.offset(of: text), length: 0))
                proxy.unmarkText()
                if settings.clipboard { ClipboardStore.captureIfChanged() }
                clearClipChip()
                updateSuggestions()
                return
            }
            pasteFromSystem()
        case .delete, .deleteWord:
            if markedAllText != nil {
                clearMarkedSelection(delete: true)
                flash("Deleted all text")
                updateSuggestions()
                return
            }
            if action == .delete {
                proxy.deleteBackward()
            } else {
                deleteWords(1)
            }
        }
    }

    private func copyToSystem(_ text: String) {
        UIPasteboard.general.string = text
        let count = UIPasteboard.general.changeCount
        if settings.clipboard {
            ClipboardStore.add(text)
            ClipboardStore.markCurrentPasteboardSeen()
        }
        UserDefaults.standard.set(count, forKey: Self.seenCountKey)
        UserDefaults.standard.set(count, forKey: Self.usedCountKey)
        rememberClipText(nil, count: count)
    }

    private func flash(_ text: String) {
        if let editPanel = panel as? TextEditPanel {
            editPanel.flash(text)
        } else {
            strip.show(.message(text))
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in self?.updateSuggestions() }
        }
    }

    // MARK: Clipboard

    private static let seenCountKey = "clipSeenChangeCount"

    /// Watches the clipboard while the keyboard is on screen. The change counter never shows a
    /// paste prompt; reading the content can be refused by iOS, in which case Apple's Paste button is shown.
    private func startClipboardWatcher() {
        clipboardTimer?.invalidate()
        guard hasFullAccess else { return }
        checkClipboard()
        clipboardTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.checkClipboard()
        }
        clipboardTimer?.tolerance = 0.3
    }

    private static let noticedAtKey = "clipNoticedAt"
    private static let usedCountKey = "clipUsedChangeCount"
    private static let chipLifetime: TimeInterval = 180

    /// Builds the key-press haptic. It is attached to the keyboard view: a generator without a view
    /// can go silent after the keyboard's window changes (e.g. when its height changes).
    private func makeHaptic() {
        guard settings.haptics && hasFullAccess else { haptic = nil; return }
        let style: UIImpactFeedbackGenerator.FeedbackStyle = [.light, .medium, .rigid][settings.hapticStrength.rawValue]
        haptic = UIImpactFeedbackGenerator(style: style, view: keyboardView)
        haptic?.prepare()
    }

    /// Picks up settings changed in the app while the keyboard is open (e.g. key size sliders),
    /// so changes show without closing the keyboard.
    private func refreshSettingsIfChanged() {
        if !SettingsSync.appGroupWorks, !SettingsSync.pull() { return }
        let fresh = KeyboardSettings.load()
        guard fresh != settings else { return }
        settings = fresh
        strip.hiddenToolbarActions = settings.selectAllShortcut ? [] : [.selectAll]
        if mode == .keys { updateSuggestions() }
        Motion.update(setting: settings.animations)
        makeHaptic()
        applyTheme()
        rebuild()
        view.setNeedsLayout()
    }

    private func checkClipboard() {
        refreshSettingsIfChanged()
        let board = UIPasteboard.general
        let defaults = UserDefaults.standard
        var count = board.changeCount
        let now = Date().timeIntervalSince1970
        if count != defaults.integer(forKey: Self.seenCountKey) {
            // New copy since the keyboard last looked (here or in another app).
            defaults.set(now, forKey: Self.noticedAtKey)
            let captured = settings.clipboard ? ClipboardStore.captureIfChanged(board) : nil
            // Reading a Universal Clipboard item from Mac can bump changeCount when iOS materializes it.
            count = board.changeCount
            defaults.set(count, forKey: Self.seenCountKey)
            if let captured, !captured.isImage {
                // Saving it already read the text; keep that so the suggestion doesn't read it again.
                rememberClipText(captured.text, count: count)
            }
            if let captured, captured.isImage {
                // This copy's picture, so the chip never shows an older saved image.
                defaults.set(count, forKey: Self.clipImageCountKey)
                defaults.set(captured.id.uuidString, forKey: Self.clipImageIDKey)
            }
            (panel as? ClipboardPanel)?.reload(enabled: settings.clipboard, hasFullAccess: hasFullAccess)
            strip.clipChip = nil
            strip.clipThumbnail = nil
        }
        let fresh = now - defaults.double(forKey: Self.noticedAtKey) < Self.chipLifetime
        let unused = count != defaults.integer(forKey: Self.usedCountKey)
        let hasContent = (board.hasStrings || board.hasURLs || board.hasImages) && !ClipboardStore.isConcealed(board)
        if fresh && unused && hasContent {
            // Like iOS, the last copied item stays offered until used or dismissed.
            guard strip.clipChip == nil else { return }
            if let text = clipText(board, count: count) {
                count = board.changeCount
                defaults.set(count, forKey: Self.seenCountKey)
                recentClip = (ClipboardItem(text: text), Date())
                strip.clipThumbnail = nil
                strip.clipChip = .preview(text, isImage: false)
            } else if board.hasImages, settings.clipboard, defaults.integer(forKey: Self.clipImageCountKey) == count,
                      let id = defaults.string(forKey: Self.clipImageIDKey),
                      let saved = ClipboardStore.load().first(where: { $0.id.uuidString == id }) {
                recentClip = (saved, Date())
                // Show the picture itself, like the iOS keyboard (the saved copy, so no extra clipboard read).
                strip.clipThumbnail = ClipboardStore.cachedThumbnail(for: saved)
                strip.clipChip = .preview("", isImage: true)
                if strip.clipThumbnail == nil {
                    ClipboardStore.loadThumbnail(for: saved, maxSide: 120) { [weak self] image in
                        guard let self, self.recentClip?.item.id == saved.id, let image else { return }
                        self.strip.clipThumbnail = image
                        if self.mode == .keys { self.updateSuggestions() }
                    }
                }
            } else {
                recentClip = nil
                strip.clipChip = .secure(board.hasURLs ? "Copied link" : board.hasImages ? "Copied image" : "Copied text")
            }
            clipChipDate = Date()
            if mode == .keys { updateSuggestions() }
        } else if strip.clipChip != nil {
            clearClipChip(markUsed: false)
        } else if !fresh || !unused {
            forgetClipText()
        }
    }

    // iOS shows its "pasted from…" notice every time the clipboard is read, so each copy is read at most
    // once: the text is kept (in the keyboard's own storage) until the next copy, or until it's used or expires.
    private static let clipImageCountKey = "clipImageChangeCount"
    private static let clipImageIDKey = "clipImageID"
    private static let clipTextCountKey = "clipTextChangeCount"
    private static let clipTextKey = "clipText"

    private static let usedCodeCountKey = "usedCodeChangeCount"

    /// A verification code from the clipboard: only in code fields (labeled one-time-code, or a bare number pad),
    /// with Full Access, and not after that same copy was already used. iOS itself refuses keyboards' reads of
    /// older copies, so a code copied long ago doesn't come back.
    private func copiedCodeSource() -> String? {
        guard hasFullAccess, settings.autofill, !(proxy.isSecureTextEntry ?? false) else { return nil }
        let type = proxy.textContentType
        let kb = proxy.keyboardType ?? .default
        let codeField = type == .oneTimeCode || (type == nil && [.numberPad, .asciiCapableNumberPad].contains(kb))
        guard codeField else { return nil }
        let board = UIPasteboard.general
        let d = UserDefaults.standard
        if d.object(forKey: Self.usedCodeCountKey) != nil, d.integer(forKey: Self.usedCodeCountKey) == board.changeCount { return nil }
        // Passwords and PINs that password managers mark as concealed are never read or shown.
        guard board.hasStrings, !ClipboardStore.isConcealed(board) else { return nil }
        // Keep only the extracted code, in memory, per clipboard change (not the clipboard text, not on disk).
        if let cached = copiedCodeCache, cached.count == board.changeCount { return cached.code }
        let code = AutoFillSuggester.oneTimeCode(in: ClipboardStore.readText(board))
        copiedCodeCache = (board.changeCount, code)
        return code
    }
    private var copiedCodeCache: (count: Int, code: String?)?

    private func clipText(_ board: UIPasteboard, count: Int) -> String? {
        let d = UserDefaults.standard
        if d.object(forKey: Self.clipTextCountKey) != nil, d.integer(forKey: Self.clipTextCountKey) == count {
            return d.string(forKey: Self.clipTextKey)   // nil when iOS refused the earlier read
        }
        let text = ClipboardStore.readText(board)
        rememberClipText(text, count: board.changeCount)
        return text
    }

    private func rememberClipText(_ text: String?, count: Int) {
        UserDefaults.standard.set(count, forKey: Self.clipTextCountKey)
        UserDefaults.standard.set(text, forKey: Self.clipTextKey)
    }

    /// Drops the kept text (it was used or is too old); the change count stays so it isn't read again.
    private func forgetClipText() {
        guard UserDefaults.standard.string(forKey: Self.clipTextKey) != nil else { return }
        UserDefaults.standard.removeObject(forKey: Self.clipTextKey)
    }

    private func clearClipChip(markUsed: Bool = true) {
        if markUsed { UserDefaults.standard.set(UIPasteboard.general.changeCount, forKey: Self.usedCountKey) }
        recentClip = nil
        clipChipDate = nil
        strip.clipChip = nil
        strip.clipThumbnail = nil
        if markUsed { forgetClipText() }
        if mode == .keys { updateSuggestions() }
    }

    private func useClip(_ item: ClipboardItem) {
        if item.isImage {
            // Keyboards can only type text, so put the image back on the clipboard for the app to paste.
            guard let image = ClipboardStore.image(for: item) else { return }
            UIPasteboard.general.image = image
            ClipboardStore.markCurrentPasteboardSeen()
            UserDefaults.standard.set(UIPasteboard.general.changeCount, forKey: Self.seenCountKey)
            flash("Image copied. Paste it in the app.")
        } else {
            insertFromPanel(item.text, emoji: false)
        }
        clearClipChip()
    }

    private func pasteFromSystem() {
        guard hasFullAccess else { flash("Paste needs Full Access"); return }
        let board = UIPasteboard.general
        let count = board.changeCount
        guard let text = clipText(board, count: count) ?? ClipboardStore.readText(board) else { return }
        rememberClipText(text, count: board.changeCount)
        proxy.insertText(text)
        if settings.clipboard { ClipboardStore.captureIfChanged() }
        clearClipChip()
    }

    // MARK: Opening the app

    private func openContainerApp(path: String = "settings") {
        guard let url = URL(string: "fluxkeyboard://\(path)") else { return }
        // Keyboards have no public API to open URLs; walk the responder chain to the host application.
        var responder: UIResponder? = self
        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        while let r = responder {
            if r.responds(to: selector), NSStringFromClass(type(of: r)).contains("UIApplication") {
                typealias OpenURL = @convention(c) (AnyObject, Selector, URL, [AnyHashable: Any], ((Bool) -> Void)?) -> Void
                let imp = r.method(for: selector)
                let fn = unsafeBitCast(imp, to: OpenURL.self)
                fn(r, selector, url, [:], nil)
                return
            }
            responder = r.next
        }
        strip.show(.message("Open the Flux Keyboard app for settings"))
    }
}

// MARK: - Emoji search bar

/// Shown above the letter keys while searching emoji; the keys type into the query.
final class EmojiSearchBar: UIView {
    var onCancel: (() -> Void)?
    var onEmoji: ((String) -> Void)?
    var onTouchFeedback: (() -> Void)?
    var onChange: (() -> Void)?
    /// A real text field, like the Write prompt; Flux's keys type into it.
    let field: KeyboardTextField
    private let results = UIStackView()
    private let scroll = PanelScrollView()
    private let theme: KeyboardTheme

    init(theme: KeyboardTheme) {
        self.theme = theme
        field = KeyboardTextField(theme: theme, placeholder: "Search emoji")
        super.init(frame: .zero)
        let pill = UIView()
        pill.backgroundColor = theme.key
        pill.layer.cornerRadius = 17
        let icon = UIImageView(image: UIImage(systemName: "magnifyingglass"))
        icon.tintColor = theme.keyText.withAlphaComponent(0.6)
        let cancel = UIButton(type: .system)
        cancel.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        cancel.tintColor = theme.keyText.withAlphaComponent(0.5)
        cancel.accessibilityLabel = "Close search"
        cancel.addAction(UIAction { [weak self] _ in self?.onCancel?() }, for: .touchUpInside)
        // The query fills the pill so the clear button sits at its end.
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        icon.setContentHuggingPriority(.required, for: .horizontal)
        cancel.setContentHuggingPriority(.required, for: .horizontal)
        cancel.setContentCompressionResistancePriority(.required, for: .horizontal)
        field.onChange = { [weak self] in self?.onChange?() }
        let row = UIStackView(arrangedSubviews: [icon, field, cancel])
        row.spacing = 8
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        pill.addSubview(row)
        pill.translatesAutoresizingMaskIntoConstraints = false
        addSubview(pill)

        scroll.showsHorizontalScrollIndicator = false
        scroll.prepareForKeyboard()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        results.spacing = 2
        results.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(results)
        addSubview(scroll)
        NSLayoutConstraint.activate([
            pill.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            pill.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            pill.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            pill.heightAnchor.constraint(equalToConstant: 34),
            row.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -8),
            row.topAnchor.constraint(equalTo: pill.topAnchor),
            row.bottomAnchor.constraint(equalTo: pill.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            scroll.topAnchor.constraint(equalTo: pill.bottomAnchor, constant: 4),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            results.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            results.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            results.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            results.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            results.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func focus() { field.becomeFirstResponder() }

    func update(query: String, results emoji: [String]) {
        if field.text != query { field.text = query }
        results.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if emoji.isEmpty, !query.isEmpty {
            let l = UILabel()
            l.text = "  No emoji found"
            l.textColor = theme.stripText.withAlphaComponent(0.6)
            l.font = .systemFont(ofSize: 14)
            results.addArrangedSubview(l)
        }
        for e in emoji.prefix(40) {
            let b = UIButton(type: .system)
            b.setTitle(e, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 28)
            b.widthAnchor.constraint(equalToConstant: 44).isActive = true
            b.ownsTouchFeedback = true
            // Feedback on the pick, not on touch down: dragging the row to scroll mustn't vibrate.
            b.addAction(UIAction { [weak self] _ in
                self?.onTouchFeedback?()
                self?.onEmoji?(e)
            }, for: .touchUpInside)
            results.addArrangedSubview(b)
        }
    }
}
