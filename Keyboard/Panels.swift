import UIKit

// MARK: - Shared header

/// A round 34 pt button in the key color (like iOS panel back buttons) that also takes touches up to 14 pt
/// outside its circle, so it stays easy to hit near the keyboard's large rounded top corners.
// MARK: - Touch feedback

extension UIView {
    private static let ownsFeedbackTag = 0x464C58
    /// Set on controls that give their own haptic and click (suggestion slots, repeat buttons, emoji picks), so the
    /// keyboard-wide feedback below skips them instead of buzzing twice.
    var ownsTouchFeedback: Bool {
        get { tag == Self.ownsFeedbackTag }
        set { tag = newValue ? Self.ownsFeedbackTag : 0 }
    }
}

/// Gives every tappable control in the keyboard the same haptic and click as the keys, from one place, so a new
/// button can't be left silent. Fires on touch down, like a key; inside a scrolling list it waits for the tap to
/// finish, so starting a scroll doesn't buzz. Never claims the touch: it fails at once and only listens.
final class ControlFeedbackRecognizer: UIGestureRecognizer {
    var onFeedback: (() -> Void)?
    private static let actionID = UIAction.Identifier("flux.controlFeedback")

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        state = .failed
        var control: UIControl?
        var inScroll = false
        var v = touches.first?.view
        while let view = v, view !== self.view {
            // Text fields behave like iOS's own: no click when placing the caret.
            if view.ownsTouchFeedback || view is UITextField { return }
            if control == nil, let c = view as? UIControl { control = c } else if control != nil, view is UIScrollView { inScroll = true }
            v = view.superview
        }
        guard let control, control.isEnabled else { return }
        // Recognizers see the touch before the control does, so this action fires for this very touch.
        control.addAction(UIAction(identifier: Self.actionID) { [weak self] _ in self?.onFeedback?() },
                          for: inScroll ? .touchUpInside : .touchDown)
    }
}

final class RoundPanelButton: UIButton {
    init(symbol: String, label: String, theme: KeyboardTheme, action: @escaping () -> Void) {
        super.init(frame: .zero)
        var c = UIButton.Configuration.filled()
        c.image = Glass.symbol(symbol, size: 15, weight: .semibold)
        c.cornerStyle = .capsule
        c.baseBackgroundColor = theme.key
        c.baseForegroundColor = theme.keyText
        configuration = c
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = theme.isDark ? 0.35 : 0.15
        layer.shadowRadius = 0
        layer.shadowOffset = CGSize(width: 0, height: 1)
        accessibilityLabel = label
        addAction(UIAction { _ in action() }, for: .touchUpInside)
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([widthAnchor.constraint(equalToConstant: 34), heightAnchor.constraint(equalToConstant: 34)])
    }
    required init?(coder: NSCoder) { fatalError() }
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: -14, dy: -14).contains(point)
    }
}

final class PanelHeader: UIView {
    let backButton = UIButton(type: .system)
    let titleLabel = UILabel()
    let accessoryContainer = UIStackView()
    private let onBack: () -> Void

    /// `centered` puts the title in the middle, like the Tools menu; for headers without controls on the right.
    init(title: String, theme: KeyboardTheme, centered: Bool = false, onBack: @escaping () -> Void) {
        self.onBack = onBack
        super.init(frame: .zero)
        // A solid round button in the key color. (Glass looked different on devices than in the simulator:
        // inside a keyboard it sits on the keyboard's own glass background.)
        var back = UIButton.Configuration.filled()
        back.image = Glass.symbol("chevron.backward", size: 15, weight: .semibold)
        back.cornerStyle = .capsule
        back.baseBackgroundColor = theme.key
        back.baseForegroundColor = theme.keyText
        backButton.configuration = back
        backButton.layer.shadowColor = UIColor.black.cgColor
        backButton.layer.shadowOpacity = theme.isDark ? 0.35 : 0.15
        backButton.layer.shadowRadius = 0
        backButton.layer.shadowOffset = CGSize(width: 0, height: 1)
        backButton.accessibilityLabel = "Back"
        backButton.addAction(UIAction { _ in onBack() }, for: .touchUpInside)
        titleLabel.text = title
        titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        titleLabel.textColor = theme.stripText
        accessoryContainer.spacing = 8
        accessoryContainer.alignment = .center
        let stack = UIStackView(arrangedSubviews: centered ? [backButton, UIView()]
                                    : [backButton, titleLabel, UIView(), accessoryContainer])
        if centered {
            // Same look as the Tools title.
            titleLabel.font = .systemFont(ofSize: 15, weight: .medium)
            titleLabel.textColor = theme.stripText.withAlphaComponent(0.8)
            titleLabel.translatesAutoresizingMaskIntoConstraints = false
            addSubview(titleLabel)
            NSLayoutConstraint.activate([titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
                                         titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor)])
        }
        stack.spacing = 10
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            // Clear of the keyboard's rounded top corner (iOS 26+ keyboards have large corner radii).
            backButton.widthAnchor.constraint(equalToConstant: 34),
            backButton.heightAnchor.constraint(equalToConstant: 34),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: 48),
        ])
    }

    /// Like an iOS navigation bar, the whole left side is Back: from the screen edge through the title,
    /// the full height of the header. The button alone (36 pt, inset from the edge) was easy to miss.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard bounds.contains(point), !backButton.isHidden, backButton.isEnabled else { return super.hitTest(point, with: event) }
        // The header handles these touches itself: a button only fires when the finger lifts near it.
        return point.x <= backEdge ? self : super.hitTest(point, with: event)
    }

    /// Right end of the Back area.
    private var backEdge: CGFloat {
        let title = titleLabel.convert(titleLabel.bounds, to: self)
        var backEdge = max(backButton.convert(backButton.bounds, to: self).maxX, title.maxX) + 8
        // Never into the controls on the right, and at most about half the width.
        if !accessoryContainer.arrangedSubviews.isEmpty {
            backEdge = min(backEdge, accessoryContainer.convert(accessoryContainer.bounds, to: self).minX - 8)
        }
        backEdge = min(backEdge, bounds.width * 0.5)
        return backEdge
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let p = touches.first?.location(in: self), p.x <= backEdge { backButton.alpha = 0.5 }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        backButton.alpha = 1
        guard let p = touches.first?.location(in: self) else { return }
        if p.x <= backEdge + 20, p.y >= -20, p.y <= bounds.height + 20 { onBack() }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        backButton.alpha = 1
    }

    required init?(coder: NSCoder) { fatalError() }
}

// MARK: - Emoji

final class EmojiPanel: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    var onEmoji: ((String) -> Void)?
    /// Haptic/click when a finger lands on an emoji, like a key press.
    var onTouchFeedback: (() -> Void)?
    var onDelete: (() -> Void)?
    var onABC: (() -> Void)?
    var onSearch: (() -> Void)?

    private enum Mode { case emoji, kaomoji }
    private var mode: Mode = .emoji
    private let theme: KeyboardTheme
    private var sections: [(title: String, items: [String])] = []
    private var collection: UICollectionView!
    private let categoryBar = UIStackView()
    private var categoryButtons: [UIButton] = []
    private var tonePopup: UIView?
    private var deleteTimer: Timer?

    /// Closing the panel with delete still held must not leave it deleting.
    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil { deleteTimer?.invalidate() }
    }

    static let recentKey = "recentEmoji"
    static let toneKey = "emojiTones"

    init(theme: KeyboardTheme, lettersLabel: String = "ABC") {
        self.theme = theme
        super.init(frame: .zero)
        buildSections()

        // Top row: search + emoji / emoticon switch
        var searchConfig = Glass.button()
        searchConfig.image = Glass.symbol("magnifyingglass", size: 14, weight: .medium)
        searchConfig.title = "Search emoji"
        searchConfig.imagePadding = 6
        searchConfig.cornerStyle = .capsule
        searchConfig.buttonSize = .small
        searchConfig.baseForegroundColor = theme.stripText.withAlphaComponent(0.7)
        let search = UIButton(configuration: searchConfig, primaryAction: UIAction { [weak self] _ in self?.onSearch?() })
        search.contentHorizontalAlignment = .leading
        let segment = UISegmentedControl(items: [UIImage(systemName: "face.smiling")!, ":-)"])
        segment.selectedSegmentIndex = 0
        segment.addAction(UIAction { [weak self, weak segment] _ in
            self?.mode = segment?.selectedSegmentIndex == 1 ? .kaomoji : .emoji
            self?.buildSections()
            // Emoji scroll sideways in columns like iOS; emoticons have different widths, so they stay a vertical list.
            self?.collection.setCollectionViewLayout(self?.mode == .kaomoji ? Self.kaomojiLayout() : Self.emojiLayout(),
                                                     animated: false)
            self?.collection.reloadData()
            // Hide the categories without removing them from the row, so delete stays at the right edge.
            let kaomoji = self?.mode == .kaomoji
            self?.categoryBar.alpha = kaomoji ? 0 : 1
            self?.categoryBar.isUserInteractionEnabled = !kaomoji
            let inset = kaomoji ? .zero : Self.emojiInset
            self?.collection.contentInset = inset
            self?.collection.setContentOffset(CGPoint(x: -inset.left, y: 0), animated: false)
        }, for: .valueChanged)
        segment.widthAnchor.constraint(equalToConstant: 100).isActive = true
        let top = UIStackView(arrangedSubviews: [search, segment])
        top.spacing = 8
        top.alignment = .center

        // Grid
        collection = UICollectionView(frame: .zero, collectionViewLayout: Self.emojiLayout())
        collection.backgroundColor = .clear
        collection.dataSource = self
        collection.delegate = self
        collection.register(TextCell.self, forCellWithReuseIdentifier: "cell")
        collection.register(HeaderView.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
                            withReuseIdentifier: "header")
        collection.showsVerticalScrollIndicator = false
        collection.showsHorizontalScrollIndicator = false
        collection.prepareForKeyboard()
        collection.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(longPress(_:))))

        // Bottom bar: ABC, categories, delete
        let abc = UIButton(type: .system)
        abc.setTitle(lettersLabel, for: .normal)
        abc.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        abc.tintColor = theme.stripText
        abc.addAction(UIAction { [weak self] _ in self?.onABC?() }, for: .touchUpInside)
        abc.widthAnchor.constraint(equalToConstant: 48).isActive = true

        categoryBar.distribution = .fillEqually
        rebuildCategoryButtons()

        let delete = UIButton(type: .system)
        delete.setImage(UIImage(systemName: "delete.left"), for: .normal)
        delete.tintColor = theme.stripText
        delete.accessibilityLabel = "Delete"
        delete.widthAnchor.constraint(equalToConstant: 48).isActive = true
        delete.ownsTouchFeedback = true
        delete.addAction(UIAction { [weak self] _ in
            self?.onDelete?()
            self?.deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
                self?.deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in self?.onDelete?() }
            }
        }, for: .touchDown)
        delete.addAction(UIAction { [weak self] _ in self?.deleteTimer?.invalidate() },
                         for: [.touchUpInside, .touchUpOutside, .touchCancel])

        let bottom = UIStackView(arrangedSubviews: [abc, categoryBar, delete])
        bottom.alignment = .fill

        // The grid scrolls edge to edge, so emoji slide off the screen instead of being cut just before it.
        for row in [top, bottom] {
            row.isLayoutMarginsRelativeArrangement = true
            row.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 6, bottom: 0, trailing: 6)
        }
        collection.contentInset = Self.emojiInset
        let stack = UIStackView(arrangedSubviews: [top, collection, bottom])
        stack.axis = .vertical
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            top.heightAnchor.constraint(equalToConstant: 40),
            bottom.heightAnchor.constraint(equalToConstant: 40),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    private static let emojiInset = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: 6)
    /// Height of the small category label above each emoji section.
    private static let headerHeight: CGFloat = 22

    /// Like the iOS emoji keyboard: columns that scroll sideways, as many rows as fit at about native size
    /// (five in portrait, three in landscape), each section titled by a small label on its own line.
    private static func emojiLayout() -> UICollectionViewLayout {
        let config = UICollectionViewCompositionalLayoutConfiguration()
        config.scrollDirection = .horizontal
        config.interSectionSpacing = 12
        return UICollectionViewCompositionalLayout(sectionProvider: { _, env in
            let size = env.container.effectiveContentSize
            let available = max(size.height - headerHeight, 60)
            let rows = max(3, min(5, Int(available / 34)))
            let rowHeight = floor(available / CGFloat(rows))
            // Columns in proportion to the rows, like iOS: about 45 pt in portrait (8–9 across, with a cut-off
            // column hinting that the grid scrolls), tighter in landscape where rows and emoji are smaller.
            let columnWidth = max(36, min(52, (rowHeight * 1.28).rounded()))
            let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                                                                 heightDimension: .absolute(rowHeight)))
            let column = NSCollectionLayoutGroup.vertical(
                layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(columnWidth),
                                                   heightDimension: .absolute(rowHeight * CGFloat(rows))),
                repeatingSubitem: item, count: rows)
            let section = NSCollectionLayoutSection(group: column)
            section.contentInsets = NSDirectionalEdgeInsets(top: headerHeight, leading: 0, bottom: 0, trailing: 0)
            // Without extending the section, the label is placed inside the section's content area; the
            // offset lifts it into the top inset reserved for it, above the first row.
            let header = NSCollectionLayoutBoundarySupplementaryItem(
                layoutSize: NSCollectionLayoutSize(widthDimension: .estimated(120), heightDimension: .absolute(headerHeight)),
                elementKind: UICollectionView.elementKindSectionHeader, alignment: .topLeading,
                absoluteOffset: CGPoint(x: 0, y: -headerHeight))
            // Sits in the section's top inset instead of pushing the section sideways (the default in a
            // horizontal layout). It stays at the left edge while its section scrolls by, on its own line,
            // so emoji never pass under it.
            header.extendsBoundary = false
            header.pinToVisibleBounds = true
            section.boundarySupplementaryItems = [header]
            return section
        }, configuration: config)
    }

    /// Emoticons ("¯\_(ツ)_/¯") have different widths, so they flow in rows and scroll vertically.
    private static func kaomojiLayout() -> UICollectionViewLayout {
        UICollectionViewCompositionalLayout { _, _ in
            let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .estimated(80),
                                                                                 heightDimension: .absolute(40)))
            let group = NSCollectionLayoutGroup.horizontal(
                layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(40)),
                subitems: [item])
            group.interItemSpacing = .fixed(6)
            let section = NSCollectionLayoutSection(group: group)
            section.interGroupSpacing = 6
            section.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 12, bottom: 8, trailing: 12)
            let header = NSCollectionLayoutBoundarySupplementaryItem(
                layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(24)),
                elementKind: UICollectionView.elementKindSectionHeader, alignment: .top)
            section.boundarySupplementaryItems = [header]
            return section
        }
    }

    private func rebuildCategoryButtons() {
        categoryButtons.forEach { $0.removeFromSuperview() }
        categoryButtons = []
        for (i, section) in sections.enumerated() {
            let symbol = i == 0 && section.title == "Recent" ? "clock"
                : EmojiData.categories.first { $0.title == section.title }?.symbol ?? "circle"
            let b = UIButton(type: .system)
            b.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15)), for: .normal)
            b.tintColor = theme.stripText.withAlphaComponent(0.6)
            b.accessibilityLabel = section.title
            b.addAction(UIAction { [weak self] _ in
                guard let self, self.collection.numberOfSections > i, self.collection.numberOfItems(inSection: i) > 0,
                      let first = self.collection.layoutAttributesForItem(at: IndexPath(item: 0, section: i)) else { return }
                // Jump so the category starts at the left edge (or as far as the grid scrolls).
                let inset = Self.emojiInset.left
                let maxX = max(-inset, self.collection.contentSize.width - self.collection.bounds.width + inset)
                self.collection.contentOffset.x = min(maxX, first.frame.minX - inset)
            }, for: .touchUpInside)
            categoryBar.addArrangedSubview(b)
            categoryButtons.append(b)
        }
        highlightCategory(0)
    }

    /// Tints the category the grid is showing, like the iOS emoji keyboard.
    private func highlightCategory(_ section: Int) {
        for (i, b) in categoryButtons.enumerated() {
            b.tintColor = i == section && mode == .emoji ? theme.accent : theme.stripText.withAlphaComponent(0.6)
        }
    }

    private func buildSections() {
        switch mode {
        case .emoji:
            let tones = UserDefaults.standard.dictionary(forKey: Self.toneKey) as? [String: String] ?? [:]
            var s: [(String, [String])] = []
            s.append(("Recent", Self.recentFilled))
            for c in EmojiData.categories { s.append((c.title, c.emoji.map { tones[$0] ?? $0 })) }
            sections = s
        case .kaomoji:
            sections = Kaomoji.groups.map { ($0.0, $0.1) }
        }
    }

    static var recentOrDefault: [String] {
        let recent = UserDefaults.standard.stringArray(forKey: recentKey) ?? []
        return recent.isEmpty ? ["😂", "❤️", "👍", "😊", "🙏", "😭", "🥰", "🔥", "😍", "🎉", "😅", "👏"] : recent
    }

    /// The Recent section: recent picks first, then popular emoji, so it is always at least two columns wide
    /// (like iOS's Frequently Used) and its label never runs into the next section's.
    static var recentFilled: [String] {
        var items = recentOrDefault
        let defaults = ["😂", "❤️", "👍", "😊", "🙏", "😭", "🥰", "🔥", "😍", "🎉", "😅", "👏"]
        for e in defaults where items.count < 10 && !items.contains(e) { items.append(e) }
        return items
    }

    static func recordRecent(_ emoji: String) {
        var recent = UserDefaults.standard.stringArray(forKey: recentKey) ?? []
        recent.removeAll { $0 == emoji }
        recent.insert(emoji, at: 0)
        UserDefaults.standard.set(Array(recent.prefix(32)), forKey: recentKey)
    }

    func numberOfSections(in collectionView: UICollectionView) -> Int { sections.count }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        sections[section].items.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath) as! TextCell
        let text = sections[indexPath.section].items[indexPath.item]
        cell.configure(text: text, emoji: mode == .emoji, theme: theme,
                       hasTones: mode == .emoji && EmojiData.skinToneBases.contains(baseEmoji(text)))
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        let v = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "header", for: indexPath) as! HeaderView
        // Small all-caps labels, like the iOS emoji keyboard.
        v.label.attributedText = NSAttributedString(string: sections[indexPath.section].title.uppercased(),
                                                    attributes: [.kern: 0.4])
        v.label.textColor = theme.stripText.withAlphaComponent(0.55)
        return v
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let text = sections[indexPath.section].items[indexPath.item]
        // Feedback only for a real pick: a touch that turns into a scroll never selects.
        onTouchFeedback?()
        dismissTones()
        onEmoji?(text)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        dismissTones()
        guard mode == .emoji else { return }
        // The category at the grid's left edge (the lowest visible section lags behind in a sideways grid).
        let probe = CGPoint(x: collection.contentOffset.x + 24, y: Self.headerHeight + 12)
        guard let current = collection.indexPathForItem(at: probe) ?? collection.indexPathsForVisibleItems.min() else { return }
        highlightCategory(current.section)
    }

    private func baseEmoji(_ e: String) -> String {
        let scalars = e.unicodeScalars.filter { !(0x1F3FB...0x1F3FF).contains($0.value) }
        let base = String(String.UnicodeScalarView(scalars))
        if EmojiData.skinToneBases.contains(base) { return base }
        return EmojiData.skinToneBases.first { $0.replacingOccurrences(of: "\u{FE0F}", with: "") == base } ?? base
    }

    // Skin tone picker
    @objc private func longPress(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, mode == .emoji,
              let ip = collection.indexPathForItem(at: g.location(in: collection)),
              let cell = collection.cellForItem(at: ip) else { return }
        let base = baseEmoji(sections[ip.section].items[ip.item])
        let variants = EmojiData.skinToneVariants(of: base)
        guard !variants.isEmpty else { return }
        dismissTones()
        let popup = UIStackView()
        popup.backgroundColor = theme.popup.withAlphaComponent(1)
        popup.layer.cornerRadius = 10
        popup.layer.shadowOpacity = 0.25
        popup.layer.shadowRadius = 4
        popup.layer.shadowOffset = CGSize(width: 0, height: 1)
        popup.isLayoutMarginsRelativeArrangement = true
        popup.layoutMargins = UIEdgeInsets(top: 2, left: 4, bottom: 2, right: 4)
        for v in variants {
            let b = UIButton(type: .system)
            b.setTitle(v, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 30)
            b.ownsTouchFeedback = true
            b.addAction(UIAction { [weak self] _ in self?.onTouchFeedback?() }, for: .touchDown)
            b.addAction(UIAction { [weak self] _ in
                var tones = UserDefaults.standard.dictionary(forKey: Self.toneKey) as? [String: String] ?? [:]
                tones[base] = v
                UserDefaults.standard.set(tones, forKey: Self.toneKey)
                self?.dismissTones()
                self?.onEmoji?(v)
                self?.buildSections()
                self?.collection.reloadData()
            }, for: .touchUpInside)
            popup.addArrangedSubview(b)
        }
        let width = CGFloat(variants.count) * 44 + 8
        let cellFrame = cell.convert(cell.bounds, to: self)
        var x = cellFrame.midX - width / 2
        x = min(max(4, x), bounds.width - width - 4)
        popup.frame = CGRect(x: x, y: max(0, cellFrame.minY - 50), width: width, height: 48)
        addSubview(popup)
        tonePopup = popup
    }

    private func dismissTones() {
        tonePopup?.removeFromSuperview()
        tonePopup = nil
    }

    final class TextCell: UICollectionViewCell {
        let label = UILabel()
        private let toneMark = UIView()
        override init(frame: CGRect) {
            super.init(frame: frame)
            label.textAlignment = .center
            label.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(label)
            toneMark.translatesAutoresizingMaskIntoConstraints = false
            toneMark.layer.cornerRadius = 1.5
            contentView.addSubview(toneMark)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 4),
                label.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -4),
                label.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
                toneMark.widthAnchor.constraint(equalToConstant: 3), toneMark.heightAnchor.constraint(equalToConstant: 3),
                toneMark.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -3),
                toneMark.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -3),
            ])
            contentView.layer.cornerRadius = 8
        }
        required init?(coder: NSCoder) { fatalError() }
        func configure(text: String, emoji: Bool, theme: KeyboardTheme, hasTones: Bool) {
            label.text = text
            label.font = emoji ? .systemFont(ofSize: 30) : .systemFont(ofSize: 16)
            label.textColor = theme.keyText
            contentView.backgroundColor = emoji ? .clear : theme.key
            toneMark.backgroundColor = theme.stripText.withAlphaComponent(0.35)
            toneMark.isHidden = !hasTones
            isEmoji = emoji
            setNeedsLayout()
        }
        private var isEmoji = true
        override func layoutSubviews() {
            super.layoutSubviews()
            // Emoji fill their row (shorter rows in landscape get smaller emoji); 30 pt at most, like iOS.
            if isEmoji { label.font = .systemFont(ofSize: min(30, (bounds.height * 0.82).rounded())) }
        }
        override var isHighlighted: Bool {
            didSet {
                let pressed = isHighlighted
                Motion.spring(pressed ? 0.12 : 0.3, damping: pressed ? 1 : 0.55) {
                    self.contentView.transform = pressed && Motion.enabled ? CGAffineTransform(scaleX: 0.82, y: 0.82) : .identity
                    self.contentView.alpha = pressed && !Motion.enabled ? 0.5 : 1
                }
            }
        }
    }

    final class HeaderView: UICollectionReusableView {
        let label = UILabel()
        override init(frame: CGRect) {
            super.init(frame: frame)
            label.font = .systemFont(ofSize: 12, weight: .semibold)
            // Constraints (not a fixed frame) so the sideways grid can size each label to its text.
            label.translatesAutoresizingMaskIntoConstraints = false
            addSubview(label)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
                label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
                label.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])
        }
        required init?(coder: NSCoder) { fatalError() }
    }
}

// MARK: - Clipboard

final class ClipboardPanel: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    var onPaste: ((ClipboardItem) -> Void)?
    var onBack: (() -> Void)?
    private var items: [ClipboardItem] = []
    private var deleteAllButton: UIButton!
    private var collection: UICollectionView!
    private let empty = UILabel()
    private let theme: KeyboardTheme
    private var isEnabled = false

    init(theme: KeyboardTheme, hasFullAccess: Bool, enabled: Bool) {
        self.theme = theme
        super.init(frame: .zero)
        let header = PanelHeader(title: "Clipboard", theme: theme) { [weak self] in self?.onBack?() }
        let toggle = UISwitch()
        toggle.isOn = enabled
        toggle.onTintColor = theme.accent
        toggle.isEnabled = hasFullAccess
        toggle.addAction(UIAction { [weak self, weak toggle] _ in
            KeyboardSettings.set(toggle?.isOn ?? false, for: SettingKey.clipboard)
            if toggle?.isOn == false { ClipboardStore.save(ClipboardStore.load().filter(\.pinned)) }
            self?.reload(enabled: toggle?.isOn ?? false, hasFullAccess: hasFullAccess)
        }, for: .valueChanged)
        toggle.accessibilityLabel = "Save copied items"
        deleteAllButton = makeDeleteAllButton(theme: theme)
        header.accessoryContainer.addArrangedSubview(deleteAllButton)
        header.accessoryContainer.addArrangedSubview(retentionButton(theme: theme, hasFullAccess: hasFullAccess))
        header.accessoryContainer.addArrangedSubview(toggle)

        let layout = UICollectionViewCompositionalLayout { _, _ in
            let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(0.5),
                                                                                 heightDimension: .absolute(64)))
            item.contentInsets = NSDirectionalEdgeInsets(top: 3, leading: 3, bottom: 3, trailing: 3)
            let group = NSCollectionLayoutGroup.horizontal(
                layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(64)),
                subitems: [item])
            let section = NSCollectionLayoutSection(group: group)
            section.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 6, bottom: 6, trailing: 6)
            return section
        }
        collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collection.backgroundColor = .clear
        collection.dataSource = self
        collection.delegate = self
        collection.register(ClipCell.self, forCellWithReuseIdentifier: "clip")
        collection.prepareForKeyboard()

        empty.numberOfLines = 0
        empty.textAlignment = .center
        empty.font = .systemFont(ofSize: 15)
        empty.textColor = theme.stripText.withAlphaComponent(0.6)

        let stack = UIStackView(arrangedSubviews: [header, collection])
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        empty.translatesAutoresizingMaskIntoConstraints = false
        addSubview(empty)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            empty.centerXAnchor.constraint(equalTo: centerXAnchor),
            empty.centerYAnchor.constraint(equalTo: collection.centerYAnchor),
            empty.widthAnchor.constraint(equalTo: widthAnchor, multiplier: 0.8),
        ])
        reload(enabled: enabled, hasFullAccess: hasFullAccess)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Trash button with "Delete unpinned" and "Delete all" (pinned too). The menu itself is the confirmation step.
    private func makeDeleteAllButton(theme: KeyboardTheme) -> UIButton {
        var config = Glass.button()
        config.image = Glass.symbol("trash", size: 13, weight: .semibold)
        config.buttonSize = .small
        config.baseForegroundColor = theme.stripText
        let button = UIButton(configuration: config)
        button.accessibilityLabel = "Delete clipboard items"
        button.showsMenuAsPrimaryAction = true
        button.menu = UIMenu(title: "Delete clipboard items", children: [
            UIAction(title: "Delete Unpinned", image: UIImage(systemName: "trash")) { [weak self] _ in
                ClipboardStore.deleteAllEverywhere(keepPinned: true)
                self?.reload(enabled: true, hasFullAccess: true)
            },
            UIAction(title: "Delete All, Including Pinned", image: UIImage(systemName: "trash.fill"),
                     attributes: .destructive) { [weak self] _ in
                ClipboardStore.deleteAllEverywhere(keepPinned: false)
                self?.reload(enabled: true, hasFullAccess: true)
            },
        ])
        return button
    }

    /// "Keep: 7 days" pull-down; unpinned items older than this are removed.
    private func retentionButton(theme: KeyboardTheme, hasFullAccess: Bool) -> UIButton {
        let options: [(String, Int)] = [("1 hour", 1), ("1 day", 24), ("7 days", 168), ("30 days", 720), ("Forever", 0)]
        let current = AppGroup.defaults.object(forKey: SettingKey.clipboardRetention) as? Int ?? 168
        var config = Glass.button()
        config.title = "Keep: " + (options.first { $0.1 == current }?.0 ?? "7 days")
        config.image = Glass.symbol("chevron.up.chevron.down", size: 10, weight: .semibold)
        config.imagePlacement = .trailing
        config.imagePadding = 4
        config.buttonSize = .small
        config.baseForegroundColor = theme.stripText
        let button = UIButton(configuration: config)
        button.showsMenuAsPrimaryAction = true
        // Single selection, so the checkmark moves to the option just picked.
        button.menu = UIMenu(title: "Keep unpinned items", options: .singleSelection, children: options.map { title, hours in
            UIAction(title: title, state: hours == current ? .on : .off) { [weak self, weak button] _ in
                KeyboardSettings.set(hours, for: SettingKey.clipboardRetention)
                button?.configuration?.title = "Keep: " + title
                if let self { self.reload(enabled: self.isEnabled, hasFullAccess: hasFullAccess) }
            }
        })
        return button
    }

    func reload(enabled: Bool, hasFullAccess: Bool) {
        isEnabled = enabled
        items = enabled && hasFullAccess ? ClipboardStore.load() : []
        items.sort { ($0.pinned ? 1 : 0, $0.date.timeIntervalSince1970) > ($1.pinned ? 1 : 0, $1.date.timeIntervalSince1970) }
        collection.reloadData()
        if !hasFullAccess {
            empty.text = "Turn on Allow Full Access in Settings › Keyboards to use the clipboard."
        } else if !enabled {
            empty.text = "Turn on the clipboard to save text and images you copy."
        } else {
            let keep: String
            if let r = ClipboardStore.retention {
                let (n, unit) = r >= 86400 ? (Int(r / 86400), "day") : (Int(r / 3600), "hour")
                keep = "for \(n) \(unit)\(n == 1 ? "" : "s")"
            } else {
                keep = "until you delete them"
            }
            empty.text = "Anything you copy is saved here. Unpinned items are kept \(keep)."
        }
        empty.isHidden = !items.isEmpty
        deleteAllButton.isHidden = items.isEmpty
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { items.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "clip", for: indexPath) as! ClipCell
        let item = items[indexPath.item]
        cell.configure(item, theme: theme, menu: UIMenu(children: [
            UIAction(title: item.pinned ? "Unpin" : "Pin", image: UIImage(systemName: item.pinned ? "pin.slash" : "pin")) {
                [weak self] _ in self?.mutate(item.id) { $0.pinned.toggle() }
            },
            UIAction(title: "Delete", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
                self?.remove(item.id)
            },
        ]))
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        onPaste?(items[indexPath.item])
    }

    private func mutate(_ id: UUID, _ change: (inout ClipboardItem) -> Void) {
        var all = ClipboardStore.load()
        if let i = all.firstIndex(where: { $0.id == id }) { change(&all[i]) }
        ClipboardStore.save(all)
        reload(enabled: true, hasFullAccess: true)
    }

    private func remove(_ id: UUID) {
        ClipboardStore.save(ClipboardStore.load().filter { $0.id != id })
        reload(enabled: true, hasFullAccess: true)
    }

    final class ClipCell: UICollectionViewCell {
        private let label = UILabel()
        private let pin = UIImageView(image: UIImage(systemName: "pin.fill"))
        private let thumbnail = UIImageView()
        private let more = UIButton(type: .system)
        override init(frame: CGRect) {
            super.init(frame: frame)
            contentView.layer.cornerRadius = 12
            contentView.layer.cornerCurve = .continuous
            label.numberOfLines = 2
            label.font = .systemFont(ofSize: 14)
            more.setImage(UIImage(systemName: "ellipsis", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13)), for: .normal)
            more.showsMenuAsPrimaryAction = true
            more.accessibilityLabel = "Pin or delete"
            pin.contentMode = .scaleAspectFit
            thumbnail.contentMode = .scaleAspectFill
            thumbnail.clipsToBounds = true
            thumbnail.layer.cornerRadius = 6
            thumbnail.layer.cornerCurve = .continuous
            [label, thumbnail, pin, more].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; contentView.addSubview($0) }
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 10),
                label.trailingAnchor.constraint(equalTo: more.leadingAnchor, constant: -2),
                label.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
                thumbnail.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 6),
                thumbnail.trailingAnchor.constraint(equalTo: more.leadingAnchor, constant: -2),
                thumbnail.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
                thumbnail.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6),
                more.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
                more.topAnchor.constraint(equalTo: contentView.topAnchor),
                more.widthAnchor.constraint(equalToConstant: 32), more.heightAnchor.constraint(equalToConstant: 32),
                pin.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -10),
                pin.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
                pin.widthAnchor.constraint(equalToConstant: 11), pin.heightAnchor.constraint(equalToConstant: 11),
            ])
        }
        required init?(coder: NSCoder) { fatalError() }
        private var shownImageFile: String?

        func configure(_ item: ClipboardItem, theme: KeyboardTheme, menu: UIMenu) {
            label.text = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
            // Cells are reused while scrolling; only apply a thumbnail if this cell still shows that item.
            shownImageFile = item.imageFile
            thumbnail.image = item.isImage ? ClipboardStore.cachedThumbnail(for: item) : nil
            if item.isImage, thumbnail.image == nil {
                ClipboardStore.loadThumbnail(for: item) { [weak self] image in
                    guard let self, self.shownImageFile == item.imageFile else { return }
                    self.thumbnail.image = image
                }
            }
            thumbnail.isHidden = !item.isImage
            label.isHidden = item.isImage
            label.textColor = theme.keyText
            contentView.backgroundColor = theme.key
            pin.isHidden = !item.pinned
            pin.tintColor = theme.accent
            more.tintColor = theme.keyText.withAlphaComponent(0.6)
            more.menu = menu
        }
        override var isHighlighted: Bool { didSet { contentView.alpha = isHighlighted ? 0.6 : 1 } }
    }
}

// MARK: - Text editing

enum EditAction {
    case left, right, wordLeft, wordRight, lineStart, lineEnd, selectAll, copy, cut, paste, delete, deleteWord
}

final class TextEditPanel: UIView {
    var onAction: ((EditAction) -> Void)?
    /// Haptic and click for each press (and each auto-repeat step), like the keys.
    var onFeedback: ((EditAction) -> Void)?
    var onBack: (() -> Void)?
    private var repeatTimer: Timer?

    /// Closing the panel with a button still held must not leave it repeating.
    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil { repeatTimer?.invalidate() }
    }
    private var header: PanelHeader!
    private var selectAllButton: UIButton!
    private let theme: KeyboardTheme
    private(set) var allSelected = false

    func flash(_ text: String) {
        header.titleLabel.text = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            guard let self else { return }
            self.header.titleLabel.text = self.allSelected ? "All text selected" : "Text editing"
        }
    }

    func setAllSelected(_ selected: Bool) {
        allSelected = selected
        var c = selectAllButton.configuration
        c?.baseBackgroundColor = selected ? theme.accent : theme.specialKey
        c?.baseForegroundColor = selected ? theme.accentText : theme.keyText
        selectAllButton.configuration = c
        selectAllButton.accessibilityTraits = selected ? [.button, .selected] : .button
        header.titleLabel.text = selected ? "All text selected" : "Text editing"
    }

    init(theme: KeyboardTheme) {
        self.theme = theme
        super.init(frame: .zero)
        let header = PanelHeader(title: "Text editing", theme: theme, centered: true) { [weak self] in self?.onBack?() }
        self.header = header
        func button(_ symbol: String, _ title: String, _ action: EditAction, repeats: Bool = false,
                    voiceOver: String? = nil) -> UIButton {
            var c = UIButton.Configuration.filled()
            c.image = Glass.symbol(symbol, size: 17)
            c.title = title
            c.imagePlacement = .top
            c.imagePadding = 4
            c.baseBackgroundColor = theme.specialKey
            c.baseForegroundColor = theme.keyText
            c.background.cornerRadius = theme.cornerRadius
            c.cornerStyle = .fixed
            c.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer {
                var a = $0; a.font = .systemFont(ofSize: 12); return a
            }
            let b = UIButton(configuration: c)
            b.ownsTouchFeedback = true   // Its own feedback ticks on every auto-repeat step too.
            b.accessibilityLabel = voiceOver ?? title
            b.addAction(UIAction { [weak self] _ in
                self?.onFeedback?(action)
                self?.onAction?(action)
                guard repeats else { return }
                self?.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
                    self?.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { [weak self] _ in
                        self?.onFeedback?(action)
                        self?.onAction?(action)
                    }
                }
            }, for: .touchDown)
            b.addAction(UIAction { [weak self] _ in self?.repeatTimer?.invalidate() },
                        for: [.touchUpInside, .touchUpOutside, .touchCancel])
            return b
        }
        func row(_ views: [UIView]) -> UIStackView {
            let s = UIStackView(arrangedSubviews: views)
            s.spacing = 6
            s.distribution = .fillEqually
            return s
        }
        let selectAll = button("selection.pin.in.out", "Select all", .selectAll)
        self.selectAllButton = selectAll
        let grid = UIStackView(arrangedSubviews: [
            row([button("arrow.left.to.line", "Line start", .lineStart), button("chevron.left", "Left", .left, repeats: true),
                 button("chevron.right", "Right", .right, repeats: true), button("arrow.right.to.line", "Line end", .lineEnd)]),
            row([button("chevron.left.2", "Word", .wordLeft, repeats: true, voiceOver: "Previous word"), selectAll,
                 button("delete.left.fill", "Delete word", .deleteWord, repeats: true), button("chevron.right.2", "Word", .wordRight, repeats: true, voiceOver: "Next word")]),
            row([button("scissors", "Cut", .cut), button("doc.on.doc", "Copy", .copy),
                 button("doc.on.clipboard", "Paste", .paste), button("delete.left", "Delete", .delete, repeats: true)]),
        ])
        grid.axis = .vertical
        grid.spacing = 8
        grid.distribution = .fillEqually
        let stack = UIStackView(arrangedSubviews: [header, grid])
        stack.axis = .vertical
        stack.spacing = 4
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 0)
        grid.isLayoutMarginsRelativeArrangement = true
        grid.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 8)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor), stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor), stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }
}

// MARK: - Tools menu

enum MenuTile: CaseIterable {
    case write, proofread, rewrite, cards, emoji, clipboard, selectAll, textEdit, oneHanded, language, numberRow, glide, autocorrect, incognito, settings
}

/// Control Center-style grid of round glass buttons.
final class MenuPanel: UIView {
    var onTile: ((MenuTile) -> Void)?
    private var tileViews: [UIView] = []
    private let grid = UIStackView()
    private var perRow = 0
    private var animatedIn = false

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, !animatedIn, Motion.enabled else { return }
        animatedIn = true
        for (i, tile) in tileViews.enumerated() {
            tile.alpha = 0
            tile.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
            Motion.spring(0.36, damping: 0.7, delay: Double(i) * 0.012) {
                tile.alpha = 1
                tile.transform = .identity
            }
        }
    }
    var onFullAccess: (() -> Void)?

    init(theme: KeyboardTheme, settings: KeyboardSettings, language: KeyboardLanguage, hasFullAccess: Bool,
         animateIn: Bool = true) {
        animatedIn = !animateIn
        super.init(frame: .zero)
        func tile(_ t: MenuTile) -> UIView {
            let (symbol, title, isOn): (String, String, Bool?) = {
                switch t {
                case .write: return ("square.and.pencil", "Write", nil)
                case .proofread: return ("text.badge.checkmark", "Proofread", nil)
                case .rewrite: return ("wand.and.sparkles", "Rewrite", nil)
                case .cards: return ("creditcard", "Cards", nil)
                case .emoji: return ("face.smiling", "Emoji", nil)
                case .clipboard: return ("list.clipboard", "Clipboard", nil)
                case .selectAll: return ("selection.pin.in.out", "Select all", nil)
                case .textEdit: return ("character.cursor.ibeam", "Editing", nil)
                case .oneHanded: return ("hand.raised", "One-handed", settings.oneHanded != .off)
                case .language: return ("globe", language == .english ? "العربية" : "English", nil)
                case .numberRow:
                    return ("textformat.123", settings.numberRow ? "Numbers \(settings.numberRowSize.shortTitle)" : "Numbers",
                            settings.numberRow)
                case .glide: return ("scribble.variable", "Glide", settings.glideTyping)
                case .autocorrect: return ("textformat.abc.dottedunderline", "Autocorrect", settings.autoCorrect)
                case .incognito: return ("eyeglasses", "Incognito", settings.incognito)
                case .settings: return ("gearshape", "Settings", nil)
                }
            }()
            var c = Glass.button(prominent: isOn == true)
            c.image = Glass.symbol(symbol, size: 17)
            c.cornerStyle = .capsule
            c.contentInsets = .zero
            c.baseForegroundColor = isOn == true ? theme.accentText : theme.stripText
            let b = UIButton(configuration: c, primaryAction: UIAction { [weak self] _ in self?.onTile?(t) })
            b.tintColor = theme.accent
            b.accessibilityLabel = title
            if isOn != nil { b.accessibilityValue = isOn == true ? "On" : "Off" }
            b.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([b.widthAnchor.constraint(equalToConstant: 44),
                                         b.heightAnchor.constraint(equalToConstant: 44)])
            let label = UILabel()
            label.text = title
            label.font = .systemFont(ofSize: 11, weight: .medium)
            label.textColor = theme.stripText.withAlphaComponent(0.85)
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.8
            label.isAccessibilityElement = false   // The button already says it.
            let stack = MenuTileView(button: b, label: label)
            stack.axis = .vertical
            stack.alignment = .center
            stack.spacing = 3
            return stack
        }
        tileViews = MenuTile.allCases.filter { $0 != .selectAll || settings.selectAllShortcut }.map(tile)
        grid.axis = .vertical
        grid.alignment = .fill
        grid.spacing = 8
        grid.translatesAutoresizingMaskIntoConstraints = false
        // Scrolls when the keyboard is short (no number row, landscape, smaller height setting).
        let scroll = PanelScrollView()
        scroll.showsVerticalScrollIndicator = false
        scroll.alwaysBounceVertical = false
        scroll.prepareForKeyboard()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(grid)
        addSubview(scroll)
        // Otherwise no taller than it needs to be. Weaker than the rows' own heights, so it never stretches them.
        let fits = scroll.contentLayoutGuide.heightAnchor.constraint(equalTo: grid.heightAnchor, constant: 16)
        fits.priority = .fittingSizeLevel
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            grid.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 8),
            grid.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -8),
            // The content is at least as tall as the panel, and the grid sits in its middle: centred when it
            // fits, scrolling when it doesn't.
            grid.topAnchor.constraint(greaterThanOrEqualTo: scroll.contentLayoutGuide.topAnchor, constant: 8),
            grid.centerYAnchor.constraint(equalTo: scroll.contentLayoutGuide.centerYAnchor),
            scroll.contentLayoutGuide.heightAnchor.constraint(greaterThanOrEqualTo: scroll.frameLayoutGuide.heightAnchor),
            fits,
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Six across in portrait. Landscape is wide but short: eight across makes two rows that fit without
    /// cutting off the labels of a third.
    override func layoutSubviews() {
        let wanted = bounds.width > 560 ? 8 : 6
        if wanted != perRow {
            perRow = wanted
            grid.arrangedSubviews.forEach { $0.removeFromSuperview() }
            for i in stride(from: 0, to: tileViews.count, by: perRow) {
                var views = Array(tileViews[i..<min(i + perRow, tileViews.count)])
                while views.count < perRow { views.append(UIView()) }
                let row = UIStackView(arrangedSubviews: views)
                row.distribution = .fillEqually
                row.alignment = .top
                grid.addArrangedSubview(row)
            }
        }
        super.layoutSubviews()
    }
}

/// A round button over its label. Touches on the label and around the circle press the button too.
private final class MenuTileView: UIStackView {
    private let button: UIButton

    init(button: UIButton, label: UILabel) {
        self.button = button
        super.init(frame: .zero)
        addArrangedSubview(button)
        addArrangedSubview(label)
    }

    required init(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        bounds.contains(point) && isUserInteractionEnabled && !isHidden ? button : nil
    }
}

// MARK: - Themes

// MARK: - Proofread

/// Shows the corrected text with changes highlighted, and replaces the original on confirm.
/// The keyboard is already a glass surface, so controls inside use plain fills (no glass on glass).
final class ProofreadPanel: UIView {
    var onBack: (() -> Void)?
    var onReplace: (() -> Void)?
    var onSelectTask: ((WritingTask) -> Void)?

    private let theme: KeyboardTheme
    private let scope: String
    private let taskBar = UIStackView()
    private var taskButtons: [WritingTask: UIButton] = [:]
    private(set) var selectedTask: WritingTask
    private let textView = UITextView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let statusLabel = UILabel()
    private let engineLabel = UILabel()
    private let replaceButton: UIButton

    init(theme: KeyboardTheme, scope: String, task: WritingTask) {
        self.theme = theme
        self.scope = scope
        self.selectedTask = task
        var replace = UIButton.Configuration.filled()
        replace.title = "Replace"
        replace.image = Glass.symbol("checkmark", size: 13, weight: .semibold)
        replace.imagePadding = 5
        replace.cornerStyle = .capsule
        replace.baseBackgroundColor = theme.accent
        replace.baseForegroundColor = theme.accentText
        replace.contentInsets = NSDirectionalEdgeInsets(top: 9, leading: 16, bottom: 9, trailing: 18)
        replaceButton = UIButton(configuration: replace)
        replaceButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        replaceButton.setContentHuggingPriority(.required, for: .horizontal)
        super.init(frame: .zero)
        replaceButton.isEnabled = false
        replaceButton.addAction(UIAction { [weak self] _ in self?.onReplace?() }, for: .touchUpInside)

        // Top row: back, then the style chips.
        // Clear of the keyboard's rounded corner, where touches often don't register (same as PanelHeader).
        let backButton = RoundPanelButton(symbol: "chevron.backward", label: "Back", theme: theme) { [weak self] in self?.onBack?() }

        let taskScroll = FadingScrollView()
        taskScroll.showsHorizontalScrollIndicator = false
        taskScroll.prepareForKeyboard()
        taskBar.spacing = 6
        taskBar.alignment = .center
        taskBar.translatesAutoresizingMaskIntoConstraints = false
        taskScroll.addSubview(taskBar)
        for t in WritingTask.allCases {
            let b = UIButton(configuration: .plain())
            b.addAction(UIAction { [weak self] _ in self?.select(t) }, for: .touchUpInside)
            taskButtons[t] = b
            taskBar.addArrangedSubview(b)
        }
        refreshChips()

        textView.isEditable = false
        textView.backgroundColor = theme.key
        textView.layer.cornerRadius = theme.cornerRadius + 4
        textView.layer.cornerCurve = .continuous
        textView.textContainerInset = UIEdgeInsets(top: 10, left: 8, bottom: 10, right: 8)
        textView.font = .systemFont(ofSize: 16)
        textView.textColor = theme.keyText
        textView.isHidden = true

        statusLabel.font = .systemFont(ofSize: 15)
        statusLabel.textColor = theme.stripText.withAlphaComponent(0.7)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        spinner.color = theme.stripText
        spinner.hidesWhenStopped = true

        engineLabel.font = .systemFont(ofSize: 12, weight: .medium)
        engineLabel.textColor = theme.stripText.withAlphaComponent(0.6)
        engineLabel.adjustsFontSizeToFitWidth = true
        engineLabel.minimumScaleFactor = 0.8
        engineLabel.lineBreakMode = .byTruncatingTail
        engineLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let center = UIStackView(arrangedSubviews: [spinner, statusLabel])
        center.axis = .vertical
        center.spacing = 8
        center.alignment = .center

        let bottom = UIStackView(arrangedSubviews: [engineLabel, UIView(), replaceButton])
        bottom.alignment = .center
        bottom.spacing = 8

        for v in [backButton, taskScroll, textView, center, bottom] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            backButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            backButton.centerYAnchor.constraint(equalTo: taskScroll.centerYAnchor),
            taskScroll.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            taskScroll.leadingAnchor.constraint(equalTo: backButton.trailingAnchor, constant: 8),
            taskScroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            taskScroll.heightAnchor.constraint(equalToConstant: 40),
            taskBar.leadingAnchor.constraint(equalTo: taskScroll.contentLayoutGuide.leadingAnchor),
            taskBar.trailingAnchor.constraint(equalTo: taskScroll.contentLayoutGuide.trailingAnchor, constant: -8),
            taskBar.topAnchor.constraint(equalTo: taskScroll.contentLayoutGuide.topAnchor),
            taskBar.bottomAnchor.constraint(equalTo: taskScroll.contentLayoutGuide.bottomAnchor),
            taskBar.heightAnchor.constraint(equalTo: taskScroll.frameLayoutGuide.heightAnchor),
            textView.topAnchor.constraint(equalTo: taskScroll.bottomAnchor, constant: 8),
            textView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            textView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            textView.bottomAnchor.constraint(equalTo: bottom.topAnchor, constant: -8),
            center.centerXAnchor.constraint(equalTo: textView.centerXAnchor),
            center.centerYAnchor.constraint(equalTo: textView.centerYAnchor),
            center.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: 0.85),
            bottom.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            bottom.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            bottom.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            bottom.heightAnchor.constraint(equalToConstant: 44),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    private func select(_ task: WritingTask) {
        // Tapping the current chip again retries it.
        selectedTask = task
        refreshChips()
        onSelectTask?(task)
    }

    /// Key-coloured capsules; the selected one takes the accent colour.
    private func refreshChips() {
        for (t, b) in taskButtons {
            let on = t == selectedTask
            var c = UIButton.Configuration.filled()
            c.title = t.title
            c.image = Glass.symbol(t.symbol, size: 12, weight: .medium)
            c.imagePadding = 5
            c.cornerStyle = .capsule
            c.baseBackgroundColor = on ? theme.accent : theme.key
            c.baseForegroundColor = on ? theme.accentText : theme.keyText
            c.contentInsets = NSDirectionalEdgeInsets(top: 7, leading: 12, bottom: 7, trailing: 13)
            c.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer {
                var a = $0; a.font = .systemFont(ofSize: 14, weight: .medium); return a
            }
            b.configuration = c
            b.accessibilityTraits = on ? [.button, .selected] : .button
        }
    }

    func showLoading(_ message: String, engine: ProofreadEngine) {
        textView.isHidden = true
        spinner.startAnimating()
        statusLabel.text = message
        statusLabel.isHidden = false
        engineLabel.text = "\(scopeTitle) · \(engine.title)"
        replaceButton.isEnabled = false
    }

    func showMessage(_ message: String) {
        spinner.stopAnimating()
        textView.isHidden = true
        statusLabel.text = message
        statusLabel.isHidden = false
        replaceButton.isEnabled = false
    }

    private var scopeTitle: String { scope.prefix(1).uppercased() + scope.dropFirst() }

    func show(_ result: ProofreadResult, rtl: Bool, partial: Bool) {
        spinner.stopAnimating()
        engineLabel.text = "\(scopeTitle) · \(result.engine.title)"
        guard result.hasChanges else {
            showMessage(result.task == .proofread ? "Looks good. No changes needed." : "No changes for this style.")
            return
        }
        let isProofread = result.task == .proofread
        let changes = isProofread ? Proofreader.changedRanges(original: result.original, corrected: result.corrected) : []
        let paragraph = NSMutableParagraphStyle()
        paragraph.baseWritingDirection = rtl ? .rightToLeft : .natural
        paragraph.alignment = rtl ? .right : .natural
        let text = NSMutableAttributedString(string: result.corrected, attributes: [
            .font: UIFont.systemFont(ofSize: 16), .foregroundColor: theme.keyText, .paragraphStyle: paragraph,
        ])
        for range in changes {
            text.addAttributes([
                .foregroundColor: theme.accent,
                .font: UIFont.systemFont(ofSize: 16, weight: .semibold),
                .underlineStyle: NSUnderlineStyle.single.rawValue,
            ], range: range)
        }
        if Motion.enabled {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.2
            textView.layer.add(fade, forKey: "fade")
        }
        textView.attributedText = text
        textView.isHidden = false
        statusLabel.isHidden = true
        replaceButton.isEnabled = true
        let summary = isProofread ? (changes.count == 1 ? "1 fix" : "\(changes.count) fixes") : result.task.title
        engineLabel.text = "\(summary) · \(result.engine.title)" + (partial ? " · visible text only" : "")
    }
}
