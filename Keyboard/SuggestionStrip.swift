import UIKit

struct StripSuggestion {
    var text: String
    var isPrimary = false
    var isEmoji = false
    var isVerbatim = false   // The literal typed word, shown in quotes when unknown
}

enum ToolbarAction: CaseIterable {
    case emoji, clipboard, textEdit, oneHanded, themes, settings
    var symbol: String {
        switch self {
        case .emoji: return "face.smiling"
        case .clipboard: return "list.clipboard"
        case .textEdit: return "character.cursor.ibeam"
        case .oneHanded: return "hand.raised"
        case .themes: return "paintpalette"
        case .settings: return "gearshape"
        }
    }
    var title: String {
        switch self {
        case .emoji: return "Emoji"
        case .clipboard: return "Clipboard"
        case .textEdit: return "Text editing"
        case .oneHanded: return "One-handed"
        case .themes: return "Theme"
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
    var onDismiss: (() -> Void)?
    var onConfirmRemove: ((Bool) -> Void)?
    var onPasteChip: (() -> Void)?

    private let menuButton = UIButton(type: .system)
    private let content = UIStackView()
    private let dismissButton = UIButton(type: .system)
    private var theme: KeyboardTheme
    private var current: [StripSuggestion] = []
    var showsPasteChip = false
    private(set) var lastConfirmWord: String?
    var menuExpanded = false { didSet { updateMenuIcon() } }

    init(theme: KeyboardTheme) {
        self.theme = theme
        super.init(frame: .zero)
        menuButton.addAction(UIAction { [weak self] _ in self?.onMenu?() }, for: .touchUpInside)
        menuButton.accessibilityLabel = "Menu"
        addSubview(menuButton)
        dismissButton.setImage(UIImage(systemName: "keyboard.chevron.compact.down"), for: .normal)
        dismissButton.accessibilityLabel = "Hide keyboard"
        dismissButton.addAction(UIAction { [weak self] _ in self?.onDismiss?() }, for: .touchUpInside)
        addSubview(dismissButton)
        content.axis = .horizontal
        content.alignment = .fill
        content.distribution = .fill
        addSubview(content)
        updateMenuIcon()
        apply(theme: theme)
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(theme: KeyboardTheme) {
        self.theme = theme
        menuButton.tintColor = theme.stripText
        dismissButton.tintColor = theme.stripText
        for case let b as UIButton in content.arrangedSubviews { b.tintColor = theme.stripText }
    }

    private func updateMenuIcon() {
        let config = UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)
        menuButton.setImage(UIImage(systemName: menuExpanded ? "chevron.left" : "square.grid.2x2", withConfiguration: config),
                            for: .normal)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        menuButton.frame = CGRect(x: 4, y: 0, width: 44, height: h)
        dismissButton.frame = CGRect(x: bounds.width - 48, y: 0, width: 44, height: h)
        let right = dismissButton.isHidden ? bounds.width - 4 : dismissButton.frame.minX
        content.frame = CGRect(x: menuButton.frame.maxX, y: 0, width: right - menuButton.frame.maxX, height: h)
    }

    func show(_ value: StripContent) {
        content.arrangedSubviews.forEach { $0.removeFromSuperview() }
        current = []
        dismissButton.isHidden = true
        switch value {
        case .toolbar:
            dismissButton.isHidden = false
            content.distribution = .fillEqually
            if showsPasteChip { content.addArrangedSubview(pasteChip()) }
            for action in ToolbarAction.allCases where !(showsPasteChip && action == .clipboard) {
                let b = UIButton(type: .system)
                b.setImage(UIImage(systemName: action.symbol,
                                   withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .regular)), for: .normal)
                b.tintColor = theme.stripText
                b.accessibilityLabel = action.title
                b.addAction(UIAction { [weak self] _ in self?.onToolbar?(action) }, for: .touchUpInside)
                content.addArrangedSubview(b)
            }
        case .suggestions(let items):
            current = items
            content.distribution = .fillEqually
            for (i, item) in items.prefix(3).enumerated() {
                if i > 0 { content.addArrangedSubview(separator()) }
                content.addArrangedSubview(suggestionButton(item))
            }
            // Equal widths for the buttons, fixed width for separators.
            content.distribution = .fill
            let buttons = content.arrangedSubviews.filter { $0 is UIButton }
            for b in buttons.dropFirst() { b.widthAnchor.constraint(equalTo: buttons[0].widthAnchor).isActive = true }
        case .message(let text):
            let l = UILabel()
            l.text = text
            l.font = .systemFont(ofSize: 15, weight: .medium)
            l.textColor = theme.stripText
            l.textAlignment = .center
            l.adjustsFontSizeToFitWidth = true
            l.minimumScaleFactor = 0.7
            content.distribution = .fill
            content.addArrangedSubview(l)
        case .confirmRemove(let word):
            lastConfirmWord = word
            content.distribution = .fill
            let l = UILabel()
            l.text = "Remove “\(word)”?"
            l.font = .systemFont(ofSize: 15)
            l.textColor = theme.stripText
            l.adjustsFontSizeToFitWidth = true
            content.addArrangedSubview(l)
            var remove = UIButton.Configuration.filled()
            remove.title = "Remove"
            remove.baseBackgroundColor = .systemRed
            remove.cornerStyle = .capsule
            remove.buttonSize = .small
            let rb = UIButton(configuration: remove, primaryAction: UIAction { [weak self] _ in self?.onConfirmRemove?(true) })
            var cancel = UIButton.Configuration.gray()
            cancel.title = "Cancel"
            cancel.cornerStyle = .capsule
            cancel.buttonSize = .small
            let cb = UIButton(configuration: cancel, primaryAction: UIAction { [weak self] _ in self?.onConfirmRemove?(false) })
            let buttons = UIStackView(arrangedSubviews: [cb, rb])
            buttons.spacing = 8
            buttons.alignment = .center
            content.addArrangedSubview(buttons)
            content.spacing = 8
        }
        setNeedsLayout()
    }

    private func pasteChip() -> UIView {
        var config = UIButton.Configuration.gray()
        config.image = UIImage(systemName: "doc.on.clipboard", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13))
        config.title = "Paste"
        config.imagePadding = 4
        config.cornerStyle = .capsule
        config.buttonSize = .small
        let b = UIButton(configuration: config, primaryAction: UIAction { [weak self] _ in self?.onPasteChip?() })
        b.tintColor = theme.stripText
        return b
    }

    private func separator() -> UIView {
        let container = UIView()
        let line = UIView()
        line.backgroundColor = theme.stripText.withAlphaComponent(0.2)
        line.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(line)
        NSLayoutConstraint.activate([
            container.widthAnchor.constraint(equalToConstant: 1),
            line.widthAnchor.constraint(equalToConstant: 1),
            line.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            line.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            line.heightAnchor.constraint(equalTo: container.heightAnchor, multiplier: 0.5),
        ])
        return container
    }

    private func suggestionButton(_ item: StripSuggestion) -> UIButton {
        let b = UIButton(type: .custom)
        let title = item.isVerbatim ? "“\(item.text)”" : item.text
        b.setTitle(title, for: .normal)
        b.setTitleColor(theme.stripText, for: .normal)
        b.setTitleColor(theme.stripText.withAlphaComponent(0.4), for: .highlighted)
        b.titleLabel?.font = item.isEmoji ? .systemFont(ofSize: 24)
            : .systemFont(ofSize: 17, weight: item.isPrimary ? .semibold : .regular)
        b.titleLabel?.adjustsFontSizeToFitWidth = true
        b.titleLabel?.minimumScaleFactor = 0.6
        b.titleLabel?.lineBreakMode = .byClipping
        b.addAction(UIAction { [weak self] _ in self?.onSuggestion?(item) }, for: .touchUpInside)
        let press = UILongPressGestureRecognizer(target: self, action: #selector(longPressed(_:)))
        b.addGestureRecognizer(press)
        b.accessibilityLabel = item.text
        return b
    }

    @objc private func longPressed(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, let b = g.view as? UIButton,
              let label = b.accessibilityLabel, let item = current.first(where: { $0.text == label }) else { return }
        onLongPress?(item)
    }
}
