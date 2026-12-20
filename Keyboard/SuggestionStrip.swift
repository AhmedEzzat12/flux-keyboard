import UIKit

struct StripSuggestion: Equatable {
    var text: String
    var isPrimary = false
    var isEmoji = false
    var isVerbatim = false   // The literal typed word, shown in quotes when unknown
    /// Set for the user's own details: how many typed characters the value replaces.
    var autofillReplacing: Int? = nil
    /// A saved card: the number is only read (with Face ID) when tapped.
    var cardID: UUID? = nil
    /// "Add your email ›": the field wants details Flux doesn't have yet; opens the app's AutoFill screen.
    var opensAutoFillSetup = false
    /// A verification code from the clipboard; once used it isn't offered again.
    var isCopiedCode = false
}

enum ToolbarAction: CaseIterable {
    case write, proofread, emoji, clipboard, selectAll, textEdit, oneHanded, settings
    var symbol: String {
        switch self {
        case .selectAll: return "selection.pin.in.out"
        case .write: return "square.and.pencil"
        case .proofread: return "text.badge.checkmark"
        case .emoji: return "face.smiling"
        case .clipboard: return "list.clipboard"
        case .textEdit: return "character.cursor.ibeam"
        case .oneHanded: return "hand.raised"
        case .settings: return "gearshape"
        }
    }
    var title: String {
        switch self {
        case .write: return "Write"
        case .proofread: return "Proofread"
        case .emoji: return "Emoji"
        case .clipboard: return "Clipboard"
        case .selectAll: return "Select all"
        case .textEdit: return "Text editing"
        case .oneHanded: return "One-handed"
        case .settings: return "Settings"
        }
    }
}

enum StripContent {
    case toolbar
    case suggestions([StripSuggestion])
    case message(String)
    case confirmRemove(String)
}

final class SuggestionStrip: UIView {
    var onSuggestion: ((StripSuggestion) -> Void)?
    var onLongPress: ((StripSuggestion) -> Void)?
    var onToolbar: ((ToolbarAction) -> Void)?
    var onMenu: (() -> Void)?
    var onMenuLongPress: (() -> Void)?
    var onDismiss: (() -> Void)?
    var onConfirmRemove: ((Bool) -> Void)?
    var onPasteChip: (() -> Void)?
    var onFullAccessChip: (() -> Void)?
    /// Haptic/click when a finger lands on a suggestion, like a key press.
    var onSuggestionTouchDown: (() -> Void)?
    /// Horizontal swipe on the bar: left shows the toolbar, right goes back to the suggestions.
    var onSwipe: ((UISwipeGestureRecognizer.Direction) -> Void)?
    /// Set before a `show` to slide the new content in from that side instead of fading.
    var nextSlide: CATransitionSubtype?

    private let menuButton = UIButton(type: .system)
    /// Round key-colored backing behind the ‹ while the Tools menu is open, matching panel back buttons.
    private let backCircle = UIView()
    private let backChevron = UIImageView(image: Glass.symbol("chevron.backward", size: 15, weight: .semibold))
    private let content = UIStackView()
    private let dismissButton = UIButton(type: .system)
    private var theme: KeyboardTheme
    private var current: [StripSuggestion] = []
    /// The last copied item, offered as a one-tap paste chip (like the iOS keyboard).
    enum ClipChip {
        case preview(String, isImage: Bool)   // We could read it: show its text.
        case secure(String)                   // iOS blocked reading it (Paste from Other Apps isn't Allow).
    }
    var clipChip: ClipChip?
    /// Picture shown in the chip for a copied image.
    var clipThumbnail: UIImage?
    var onClipPermission: (() -> Void)?
    var showsFullAccessChip = false
    /// Toolbar buttons the user turned off.
    var hiddenToolbarActions: Set<ToolbarAction> = []
    private(set) var lastConfirmWord: String?
    private var lastKind = ""
    /// What the bar shows right now, to skip redrawing identical content (most key presses re-send it).
    private var lastSignature = ""
    /// The same content, kept to redraw it when the colors change.
    private var lastContent: StripContent?
    /// Reused for every word suggestion instead of building new buttons on each key press.
    private var suggestionButtons: [UIButton] = []
    private var suggestionSeparators: [UIView] = []
    private var shownSuggestionCount = 0
    /// An update that arrived while a finger was on a suggestion; shown once the finger lifts, so the
    /// word under the finger never changes or disappears mid-tap (which made taps not register).
    private var pendingContent: StripContent?
    private var fingerOnSuggestion: Bool { suggestionButtons.contains { $0.isTracking } }
    var menuExpanded = false { didSet { updateMenuIcon() } }

    init(theme: KeyboardTheme) {
        self.theme = theme
        super.init(frame: .zero)
        menuButton.addAction(UIAction { [weak self] _ in self?.onMenu?() }, for: .touchUpInside)
        menuButton.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(menuHeld(_:))))
        backCircle.isUserInteractionEnabled = false
        backChevron.contentMode = .center
        backCircle.addSubview(backChevron)
        backCircle.isHidden = true
        backCircle.layer.shadowColor = UIColor.black.cgColor
        backCircle.layer.shadowRadius = 0
        backCircle.layer.shadowOffset = CGSize(width: 0, height: 1)
        menuButton.insertSubview(backCircle, at: 0)
        addSubview(menuButton)
        dismissButton.setImage(Glass.symbol("keyboard.chevron.compact.down", size: 16), for: .normal)
        dismissButton.accessibilityLabel = "Hide keyboard"
        dismissButton.addAction(UIAction { [weak self] _ in self?.onDismiss?() }, for: .touchUpInside)
        addSubview(dismissButton)
        content.axis = .horizontal
        content.alignment = .center
        addSubview(content)
        for direction in [UISwipeGestureRecognizer.Direction.left, .right] {
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(swiped(_:)))
            swipe.direction = direction
            content.addGestureRecognizer(swipe)
        }

        updateMenuIcon()
        apply(theme: theme)
    }

    required init?(coder: NSCoder) { fatalError() }

    private var iconColor: UIColor { theme.stripText.withAlphaComponent(theme.isNative ? 0.72 : 0.8) }

    func apply(theme: KeyboardTheme) {
        let changed = theme.stripText != self.theme.stripText || theme.isNative != self.theme.isNative
        self.theme = theme
        // Colors are baked into the shown buttons; rebuild them, but only if they changed.
        if changed {
            lastSignature = ""
            if !fingerOnSuggestion {
                suggestionButtons = []
                suggestionSeparators = []
                shownSuggestionCount = 0
                // Now, not on the next key press: until then black words stayed on a dark keyboard.
                if let lastContent { show(lastContent) }
            }
        }
        dismissButton.tintColor = iconColor
        updateMenuIcon()
    }

    private func updateMenuIcon() {
        menuButton.accessibilityLabel = menuExpanded ? "Back" : "Tools"
        menuButton.accessibilityHint = menuExpanded ? nil : "Touch and hold to proofread"
        if menuExpanded {
            // The circle draws its own centred ‹; the button stays as the (larger) touch area.
            menuButton.setImage(nil, for: .normal)
            backChevron.tintColor = theme.keyText
            backCircle.backgroundColor = theme.key
            backCircle.layer.shadowOpacity = theme.isDark ? 0.35 : 0.15
            backCircle.isHidden = false
        } else {
            menuButton.setImage(Glass.symbol("square.grid.2x2", size: 17), for: .normal)
            menuButton.tintColor = iconColor
            backCircle.isHidden = true
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        // Edge buttons reach the screen edge so a tap at the very side still counts (icons stay where they were).
        menuButton.frame = CGRect(x: 0, y: 0, width: 50, height: h)
        menuButton.contentEdgeInsets = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: 2)
        dismissButton.frame = CGRect(x: bounds.width - 50, y: 0, width: 50, height: h)
        dismissButton.contentEdgeInsets = UIEdgeInsets(top: 0, left: 2, bottom: 0, right: 6)
        // Same size and spot as the back button in panel headers (36 pt circle).
        let d: CGFloat = min(34, h - 6)
        backCircle.frame = CGRect(x: 14, y: (h - d) / 2, width: d, height: d)
        backChevron.frame = backCircle.bounds
        backCircle.layer.cornerRadius = d / 2
        menuButton.sendSubviewToBack(backCircle)
        let right = dismissButton.isHidden ? bounds.width - 6 : dismissButton.frame.minX
        if lastKind == "message" {
            // Titles like "Tools" center on the keyboard, not in the space left of a hidden dismiss button.
            let inset = max(menuButton.frame.maxX, bounds.width - right)
            content.frame = CGRect(x: inset, y: 0, width: bounds.width - 2 * inset, height: h)
        } else {
            content.frame = CGRect(x: menuButton.frame.maxX, y: 0, width: right - menuButton.frame.maxX, height: h)
        }
    }

    func show(_ value: StripContent) {
        if fingerOnSuggestion {
            pendingContent = value
            return
        }
        pendingContent = nil
        lastContent = value
        let kind: String
        let signature: String
        switch value {
        case .toolbar:
            kind = "toolbar"
            signature = "toolbar|\(String(describing: clipChip))|\(clipThumbnail != nil)|\(showsFullAccessChip)|\(hiddenToolbarActions.count)"
        case .suggestions(let items):
            kind = "suggestions"
            signature = "suggestions|" + items.prefix(3).map { "\($0.text)\($0.isPrimary)\($0.isEmoji)\($0.isVerbatim)" }.joined(separator: "|")
        case .message(let text):
            kind = "message"; signature = "message|" + text
        case .confirmRemove(let word):
            kind = "confirm"; signature = "confirm|" + word
        }
        if case .suggestions(let items) = value {
            current = items
            if signature == lastSignature { return }
            // Same number of words as already shown: just change their text.
            if kind == lastKind, items.prefix(3).count == shownSuggestionCount {
                for (i, item) in items.prefix(3).enumerated() { configure(suggestionButtons[i], with: item) }
                lastSignature = signature
                return
            }
        } else if signature == lastSignature {
            return
        }
        lastSignature = signature
        shownSuggestionCount = 0
        if let slide = nextSlide, kind != lastKind, window != nil {
            let push = CATransition()
            push.type = Motion.enabled ? .push : .fade
            push.subtype = slide
            push.duration = Motion.enabled ? 0.22 : 0.12
            push.timingFunction = CAMediaTimingFunction(name: .easeOut)
            content.layer.add(push, forKey: "fade")
            dismissButton.layer.add(push, forKey: "fade")
        } else if kind != lastKind, Motion.enabled, window != nil {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.16
            content.layer.add(fade, forKey: "fade")
            dismissButton.layer.add(fade, forKey: "fade")
        }
        nextSlide = nil
        lastKind = kind
        content.arrangedSubviews.forEach { $0.removeFromSuperview() }
        current = []
        dismissButton.isHidden = true
        content.spacing = 0
        content.isLayoutMarginsRelativeArrangement = false
        switch value {
        case .toolbar:
            dismissButton.isHidden = false
            // Equal shares fit every width (fixed ones squashed the last icon on narrower iPhones), and
            // leave no dead gaps between the buttons.
            content.distribution = .fillEqually
            content.isLayoutMarginsRelativeArrangement = true
            content.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10)
            do {
                if let clip = clipChip {
                    content.distribution = .fill
                    content.spacing = 0
                    content.addArrangedSubview(clipView(clip))
                } else {
                    for action in ToolbarAction.allCases where !hiddenToolbarActions.contains(action) {
                        content.addArrangedSubview(toolButton(action))
                    }
                }
                // A small hint only; it disappears for good once Full Access is on.
                if showsFullAccessChip {
                    let lock = UIButton(type: .system)
                    lock.setImage(Glass.symbol("lock", size: 13, weight: .medium), for: .normal)
                    lock.tintColor = iconColor.withAlphaComponent(0.45)
                    lock.accessibilityLabel = "Full Access is off"
                    lock.addAction(UIAction { [weak self] _ in self?.onFullAccessChip?() }, for: .touchUpInside)
                    if clipChip != nil { lock.widthAnchor.constraint(equalToConstant: 22).isActive = true }
                    content.addArrangedSubview(lock)
                }
                if clipChip == nil {
                    for b in content.arrangedSubviews { b.heightAnchor.constraint(equalTo: content.heightAnchor).isActive = true }
                }
            }
        case .suggestions(let items):
            current = items
            content.distribution = .fill
            let shown = Array(items.prefix(3))
            while suggestionButtons.count < 3 { suggestionButtons.append(makeSuggestionButton(index: suggestionButtons.count)) }
            while suggestionSeparators.count < 2 { suggestionSeparators.append(separator()) }
            var buttons: [UIButton] = []
            for (i, item) in shown.enumerated() {
                if i > 0 { content.addArrangedSubview(suggestionSeparators[i - 1]) }
                let b = suggestionButtons[i]
                configure(b, with: item)
                buttons.append(b)
                content.addArrangedSubview(b)
            }
            // Removing the views from the bar dropped their old constraints; add them again.
            for b in buttons {
                b.heightAnchor.constraint(equalTo: content.heightAnchor).isActive = true
                if b !== buttons[0] { b.widthAnchor.constraint(equalTo: buttons[0].widthAnchor).isActive = true }
            }
            shownSuggestionCount = shown.count
        case .message(let text):
            content.distribution = .fill
            let l = UILabel()
            l.text = text
            l.font = .systemFont(ofSize: 15, weight: .medium)
            l.textColor = theme.stripText.withAlphaComponent(0.8)
            l.textAlignment = .center
            l.adjustsFontSizeToFitWidth = true
            l.minimumScaleFactor = 0.7
            content.addArrangedSubview(l)
            setNeedsLayout()
        case .confirmRemove(let word):
            lastConfirmWord = word
            content.distribution = .fill
            content.isLayoutMarginsRelativeArrangement = true
            content.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 4)
            content.spacing = 8
            let l = UILabel()
            l.text = "Remove “\(word)”?"
            l.font = .systemFont(ofSize: 15)
            l.textColor = theme.stripText
            l.adjustsFontSizeToFitWidth = true
            content.addArrangedSubview(l)
            content.addArrangedSubview(UIView())
            var cancel = Glass.button()
            cancel.title = "Cancel"
            cancel.buttonSize = .small
            cancel.baseForegroundColor = theme.stripText
            content.addArrangedSubview(UIButton(configuration: cancel, primaryAction: UIAction { [weak self] _ in
                self?.onConfirmRemove?(false)
            }))
            var remove = Glass.button(prominent: true)
            remove.title = "Remove"
            remove.buttonSize = .small
            let rb = UIButton(configuration: remove, primaryAction: UIAction { [weak self] _ in self?.onConfirmRemove?(true) })
            rb.tintColor = .systemRed
            content.addArrangedSubview(rb)
        }
        setNeedsLayout()
    }

    private func toolButton(_ action: ToolbarAction) -> UIButton {
        let b = UIButton(type: .system)
        b.setImage(Glass.symbol(action.symbol, size: 17), for: .normal)
        b.tintColor = iconColor
        b.accessibilityLabel = action.title
        b.addAction(UIAction { [weak self] _ in self?.onToolbar?(action) }, for: .touchUpInside)
        return b
    }

    /// iOS 27 style: the copied text fills the bar, with a hint underneath. Tap to paste.
    private func clipView(_ clip: ClipChip) -> UIView {
        var config = UIButton.Configuration.plain()
        config.titleAlignment = .center
        config.titleLineBreakMode = .byTruncatingTail
        config.subtitleLineBreakMode = .byTruncatingTail
        config.titlePadding = 1
        config.baseForegroundColor = theme.stripText
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer {
            var a = $0; a.font = .systemFont(ofSize: 16, weight: .regular); return a
        }
        config.subtitleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { [theme] in
            var a = $0
            a.font = .systemFont(ofSize: 12)
            a.foregroundColor = theme.stripText.withAlphaComponent(0.55)
            return a
        }
        let action: UIAction
        switch clip {
        case .preview(let text, let isImage):
            let flat = text.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
            config.title = isImage ? "Copied image" : flat
            config.subtitle = isImage ? "On your clipboard, ready to paste" : "Tap to paste"
            if isImage {
                config.image = clipThumbnail.map { Self.roundedThumbnail($0, height: 30) } ?? Glass.symbol("photo", size: 14)
                config.imagePadding = 8
            }
            action = UIAction { [weak self] _ in self?.onPasteChip?() }
        case .secure(let kind):
            config.title = kind
            config.subtitle = "Tap to allow pasting"
            config.image = Glass.symbol("doc.on.clipboard", size: 14)
            config.imagePadding = 6
            action = UIAction { [weak self] _ in self?.onClipPermission?() }
        }
        let button = UIButton(configuration: config, primaryAction: action)
        button.accessibilityLabel = config.title.map { "Paste " + $0 }
        return button
    }

    /// The copied picture as a small rounded tile, drawn as-is (not tinted like a symbol).
    private static func roundedThumbnail(_ image: UIImage, height: CGFloat) -> UIImage {
        let ratio = image.size.height > 0 ? image.size.width / image.size.height : 1
        let size = CGSize(width: min(max(height * ratio, height * 0.6), height * 1.8), height: height)
        let rendered = UIGraphicsImageRenderer(size: size).image { _ in
            let rect = CGRect(origin: .zero, size: size)
            UIBezierPath(roundedRect: rect, cornerRadius: 6).addClip()
            // Fill the tile, cropping the longer side.
            let scale = max(size.width / image.size.width, size.height / image.size.height)
            let drawn = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: CGRect(x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2,
                                  width: drawn.width, height: drawn.height))
        }
        return rendered.withRenderingMode(.alwaysOriginal)
    }

    private func chip(_ title: String, symbol: String, action: @escaping () -> Void) -> UIButton {
        var config = Glass.button()
        config.image = Glass.symbol(symbol, size: 13, weight: .medium)
        config.title = title
        config.imagePadding = 5
        config.buttonSize = .small
        config.titleLineBreakMode = .byTruncatingTail
        config.baseForegroundColor = theme.stripText
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer {
            var a = $0; a.font = .systemFont(ofSize: 13, weight: .medium); return a
        }
        return UIButton(configuration: config, primaryAction: UIAction { _ in action() })
    }

    private func separator() -> UIView {
        let line = UIView()
        line.backgroundColor = theme.stripText.withAlphaComponent(0.16)
        line.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            line.widthAnchor.constraint(equalToConstant: 1),
            line.heightAnchor.constraint(equalToConstant: 22),
        ])
        return line
    }

    /// A suggestion slot (0–2); what it inserts is read from `current` when tapped.
    private func makeSuggestionButton(index: Int) -> UIButton {
        let b = UIButton(type: .custom)
        b.setTitleColor(theme.stripText, for: .normal)
        b.setTitleColor(theme.stripText.withAlphaComponent(0.35), for: .highlighted)
        b.titleLabel?.adjustsFontSizeToFitWidth = true
        b.titleLabel?.minimumScaleFactor = 0.6
        b.titleLabel?.lineBreakMode = .byClipping
        b.ownsTouchFeedback = true
        b.addAction(UIAction { [weak self] _ in self?.onSuggestionTouchDown?() }, for: .touchDown)
        b.addAction(UIAction { [weak self] _ in
            guard let self, self.current.indices.contains(index) else { return }
            self.onSuggestion?(self.current[index])
        }, for: .touchUpInside)
        // After the tap is handled, show whatever arrived meanwhile.
        b.addAction(UIAction { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, let pending = self.pendingContent, !self.fingerOnSuggestion else { return }
                self.show(pending)
            }
        }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
        b.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(longPressed(_:))))
        return b
    }

    private func configure(_ b: UIButton, with item: StripSuggestion) {
        UIView.performWithoutAnimation {
            b.setTitle(item.isVerbatim ? "“\(item.text)”" : item.text, for: .normal)
            b.layoutIfNeeded()
        }
        let weight: UIFont.Weight = item.isPrimary ? (theme.isNative ? .medium : .semibold) : .regular
        b.titleLabel?.font = item.isEmoji ? .systemFont(ofSize: 24) : .systemFont(ofSize: 17, weight: weight)
        b.accessibilityLabel = item.text
    }

    @objc private func swiped(_ g: UISwipeGestureRecognizer) {
        guard !menuExpanded else { return }
        onSwipe?(g.direction)
    }

    @objc private func menuHeld(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began else { return }
        // With the Tools menu open this is the Back button: a slightly long press still just goes back.
        if menuExpanded { onMenu?() } else { onMenuLongPress?() }
    }

    /// While the Tools menu is open, the whole bar is its header: a tap anywhere on it goes back
    /// (except the hide-keyboard button), not just on the small ‹ in the corner. The bar handles these
    /// touches itself: a button only fires when the finger lifts near it.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if menuExpanded, bounds.contains(point), !(point.x >= dismissButton.frame.minX && !dismissButton.isHidden) {
            return self
        }
        return super.hitTest(point, with: event)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard menuExpanded else { return super.touchesBegan(touches, with: event) }
        menuButton.alpha = 0.4   // Same pressed look as the ‹ button.
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard menuExpanded else { return super.touchesEnded(touches, with: event) }
        menuButton.alpha = 1
        if let t = touches.first, bounds.insetBy(dx: 0, dy: -20).contains(t.location(in: self)) { onMenu?() }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        menuButton.alpha = 1
        super.touchesCancelled(touches, with: event)
    }

    @objc private func longPressed(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, let b = g.view as? UIButton,
              let label = b.accessibilityLabel, let item = current.first(where: { $0.text == label }) else { return }
        onLongPress?(item)
    }
}
