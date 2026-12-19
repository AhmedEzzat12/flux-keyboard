import UIKit

/// One drawn key. Touches are handled by `KeyboardView`, never by the key itself.
final class KeyView: UIView {
    private(set) var key: Key
    private let cap = UIView()
    private let label = UILabel()
    private let hintLabel = UILabel()
    private let captionLabel = UILabel()
    private let iconView = UIImageView()
    private var theme: KeyboardTheme
    private var showBorders: Bool
    /// The user's key text size (1 = default).
    private var textScale: CGFloat = 1
    /// The user's key width (1 = default gaps between keys).
    private var widthScale: Double = 1
    /// The label font before any compact-row shrinking.
    private var baseFont: UIFont?

    var isHighlighted = false {
        didSet {
            guard oldValue != isHighlighted else { return }
            applyColors()
            animatePress()
        }
    }

    /// Presses shrink the key slightly and release springs it back.
    /// Uses `sublayerTransform`, so the key's frame (set by the keyboard layout) is never affected.
    private func animatePress() {
        let scale: CGFloat = isHighlighted && Motion.enabled ? 0.92 : 1
        let to = CATransform3DMakeScale(scale, scale, 1)
        let from = layer.presentation()?.sublayerTransform ?? layer.sublayerTransform
        layer.sublayerTransform = to
        guard Motion.enabled else { layer.removeAnimation(forKey: "press"); return }
        let animation: CABasicAnimation
        if isHighlighted {
            animation = CABasicAnimation(keyPath: "sublayerTransform")
            animation.duration = 0.06
            animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        } else {
            let spring = CASpringAnimation(keyPath: "sublayerTransform")
            spring.mass = 1
            spring.stiffness = 420
            spring.damping = 16
            spring.duration = spring.settlingDuration
            animation = spring
        }
        animation.fromValue = from
        animation.toValue = to
        layer.add(animation, forKey: "press")
    }

    init(key: Key, theme: KeyboardTheme, showBorders: Bool, textScale: CGFloat = 1, widthScale: Double = 1) {
        self.key = key
        self.theme = theme
        self.showBorders = showBorders
        self.textScale = textScale
        self.widthScale = widthScale
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        cap.layer.cornerCurve = .continuous
        addSubview(cap)

        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.5
        label.baselineAdjustment = .alignCenters
        addSubview(label)

        hintLabel.font = .systemFont(ofSize: 9.5, weight: .medium)
        hintLabel.textAlignment = .right
        addSubview(hintLabel)

        captionLabel.font = .systemFont(ofSize: 11, weight: .medium)
        captionLabel.textAlignment = .right
        addSubview(captionLabel)

        iconView.contentMode = .center
        addSubview(iconView)

        configureContent()
        applyColors()
        isAccessibilityElement = true
        accessibilityTraits = key.isDimmed ? [.keyboardKey, .notEnabled] : .keyboardKey
        accessibilityLabel = accessibilityText
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Reuses this view for another key in the same spot (e.g. shift changing the letters).
    func configure(key: Key, theme: KeyboardTheme, showBorders: Bool, textScale: CGFloat = 1, widthScale: Double = 1) {
        self.key = key
        self.theme = theme
        self.showBorders = showBorders
        self.textScale = textScale
        self.widthScale = widthScale
        isHighlighted = false
        configureContent()
        applyColors()
        accessibilityLabel = accessibilityText
        accessibilityTraits = key.isDimmed ? [.keyboardKey, .notEnabled] : .keyboardKey
        setNeedsLayout()
    }

    private var accessibilityText: String {
        switch key.kind {
        case .character(let c), .text(let c): return c
        case .shift: return "shift"
        case .delete: return "delete"
        case .space: return "space"
        case .returnKey: return key.label ?? "return"
        case .page: return key.label ?? "more"
        case .emoji: return "emoji"
        case .globe: return "next keyboard"
        case .language: return "switch language"
        }
    }

    private var isArabicGlyph: Bool {
        guard let scalar = (key.label ?? key.character)?.unicodeScalars.first else { return false }
        return (0x0600...0x06FF).contains(scalar.value)
    }

    private func configureContent() {
        if let symbol = key.symbol {
            let size: CGFloat = (key.kind == .emoji ? 21 : 19) * textScale
            let config = UIImage.SymbolConfiguration(pointSize: size, weight: .regular)
            iconView.image = UIImage(systemName: symbol, withConfiguration: config)
            label.isHidden = true
            baseFont = nil
        } else {
            iconView.image = nil
            label.isHidden = false
            let text: String
            switch key.kind {
            case .character(let c): text = key.label ?? c
            default: text = key.label ?? ""
            }
            label.text = text
            defer { baseFont = label.font }
            var isCharacter = false
            if case .character = key.kind { isCharacter = text.count <= 2 }
            if case .space = key.kind {
                label.font = .systemFont(ofSize: (16) * textScale, weight: .regular)
            } else if key.width >= 2.5, case .character = key.kind {
                label.font = .systemFont(ofSize: (27) * textScale, weight: .regular)      // Number pad digits
            } else if isArabicGlyph && text.count <= 2 {
                label.font = .systemFont(ofSize: (25) * textScale, weight: .regular)
            } else if isCharacter {
                let lower = text == text.lowercased() && text != text.uppercased()
                label.font = .systemFont(ofSize: (lower ? 25.5 : 23.5) * textScale, weight: .regular)
            } else {
                label.font = .systemFont(ofSize: (16.5) * textScale, weight: .regular)
            }
        }
        hintLabel.text = key.hint
        hintLabel.isHidden = key.hint == nil
        captionLabel.text = key.caption
        captionLabel.isHidden = key.caption == nil
    }

    func update(theme: KeyboardTheme) {
        self.theme = theme
        applyColors()
    }

    private func applyColors() {
        var fill: UIColor
        var text: UIColor
        if key.isAccent {
            fill = theme.accent; text = theme.accentText
            if isHighlighted { fill = theme.accent.adjustedBrightness(theme.isDark ? 1.25 : 0.85) }
        } else if key.isSpecial {
            fill = isHighlighted ? theme.specialKeyPressed : theme.specialKey
            text = theme.specialKeyText
        } else {
            fill = isHighlighted ? theme.keyPressed : theme.key
            text = theme.keyText
        }
        if !showBorders && !key.isAccent && !isHighlighted {
            fill = .clear
        }
        if key.isDimmed { text = text.withAlphaComponent(0.35) }
        cap.backgroundColor = fill
        label.textColor = text
        iconView.tintColor = text
        hintLabel.textColor = theme.hintText
        captionLabel.textColor = theme.hintText
    }

    /// The visible cap is inset inside the touch cell so the gaps still register touches.
    /// Spacing measured from the iOS keyboard: ~6.5pt between keys, ~11pt between rows.
    static func capInsets(for bounds: CGRect, widthScale: Double = 1) -> UIEdgeInsets {
        let h = KeySize.horizontalInset(slotWidth: bounds.width, widthScale: widthScale)
        let v: CGFloat = bounds.height > 48 ? 5.5 : 4
        return UIEdgeInsets(top: v, left: h, bottom: v, right: h)
    }

    var capFrame: CGRect { bounds.inset(by: Self.capInsets(for: bounds, widthScale: widthScale)) }

    override func layoutSubviews() {
        super.layoutSubviews()
        let frame = capFrame
        cap.frame = frame
        cap.layer.cornerRadius = min(theme.cornerRadius, frame.height / 2)
        label.frame = frame.insetBy(dx: 2, dy: 0)
        // Compact number row: smaller text. Always derived from the key's own font, so a short
        // temporary layout (the keyboard animating in) can't leave the text small.
        if let base = baseFont {
            var size = frame.height < 36 && base.pointSize > 20 * textScale ? 20 * textScale : base.pointSize
            size = min(size, frame.height * 0.82)   // Big text on short keys stays inside the key.
            // Single letters: limit by the key's width too, the same for every letter, so wide ones
            // (W, M) aren't shrunk on their own and the row stays even.
            if case .character(let c) = key.kind, c.count == 1, key.symbol == nil {
                size = min(size, (frame.width - 4) / 0.95)
            }
            label.font = size == base.pointSize ? base : base.withSize(size)
        }
        // Lowercase Latin letters sit slightly high in SF; nudge like the system keyboard.
        if key.isLetter, let c = key.character, c == c.lowercased(), c != c.uppercased() {
            label.frame = label.frame.offsetBy(dx: 0, dy: -1.5)
        }
        iconView.frame = frame
        // Corner hints grow a little with the key text, and are hidden on keys too short or too narrow
        // (one-handed mode, narrow key width) to fit them without touching the letter.
        let hintSize = min(max(9.5 * textScale, 8.5), 12)
        if hintLabel.font.pointSize != hintSize { hintLabel.font = .systemFont(ofSize: hintSize, weight: .medium) }
        hintLabel.isHidden = key.hint == nil || frame.height < 36 || frame.width < 30   // short or narrow keys
        hintLabel.frame = CGRect(x: frame.minX, y: frame.minY + 2, width: frame.width - 4, height: hintSize + 2)
        captionLabel.frame = CGRect(x: frame.minX, y: frame.maxY - 16, width: frame.width - 8, height: 13)
    }
}

// MARK: - Popups

/// The magnified bubble shown above a pressed character key (iOS keycap shape).
final class KeyPreviewView: UIView {
    private let shape = CAShapeLayer()
    private let label = UILabel()
    private var pathKey: (CGSize, CGFloat)?

    /// Built once and reused for every key press (see `KeyboardView.preview(for:)`).
    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        shape.shadowColor = UIColor.black.cgColor
        shape.shadowRadius = 6
        shape.shadowOffset = CGSize(width: 0, height: 2)
        layer.addSublayer(shape)
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 36, weight: .regular)
        label.adjustsFontSizeToFitWidth = true
        addSubview(label)
    }

    func configure(text: String, keyFrame: CGRect, theme: KeyboardTheme, maxTop: CGFloat) {
        let bubbleW = keyFrame.width + 24
        let bubbleH = min(keyFrame.height * 1.1, keyFrame.minY - maxTop)
        frame = CGRect(x: keyFrame.midX - bubbleW / 2, y: keyFrame.minY - bubbleH,
                       width: bubbleW, height: bubbleH + keyFrame.height)
        // The bubble shape only depends on the key size, so it's rebuilt only when that changes.
        let radius = theme.cornerRadius + 2
        if pathKey?.0 != frame.size || pathKey?.1 != radius {
            let local = CGRect(x: (bubbleW - keyFrame.width) / 2, y: bubbleH, width: keyFrame.width, height: keyFrame.height)
            let path = Self.path(bubble: CGRect(x: 0, y: 0, width: bubbleW, height: bubbleH), key: local, radius: radius).cgPath
            shape.path = path
            shape.shadowPath = path   // Without it the shadow is computed from pixels on every frame.
            pathKey = (frame.size, radius)
        }
        shape.fillColor = theme.popup.cgColor
        shape.shadowOpacity = theme.isDark ? 0.5 : 0.18
        label.text = text
        label.textColor = theme.keyText
        label.frame = CGRect(x: 2, y: 2, width: bubbleW - 4, height: bubbleH - 4)
    }

    required init?(coder: NSCoder) { fatalError() }

    static func path(bubble: CGRect, key: CGRect, radius r: CGFloat) -> UIBezierPath {
        let kr: CGFloat = min(r - 2, 8)
        let p = UIBezierPath()
        p.move(to: CGPoint(x: bubble.minX + r, y: bubble.minY))
        p.addLine(to: CGPoint(x: bubble.maxX - r, y: bubble.minY))
        p.addQuadCurve(to: CGPoint(x: bubble.maxX, y: bubble.minY + r), controlPoint: CGPoint(x: bubble.maxX, y: bubble.minY))
        p.addLine(to: CGPoint(x: bubble.maxX, y: bubble.maxY - 12))
        p.addCurve(to: CGPoint(x: key.maxX, y: key.minY + 8),
                   controlPoint1: CGPoint(x: bubble.maxX, y: bubble.maxY + 2),
                   controlPoint2: CGPoint(x: key.maxX, y: key.minY - 2))
        p.addLine(to: CGPoint(x: key.maxX, y: key.maxY - kr))
        p.addQuadCurve(to: CGPoint(x: key.maxX - kr, y: key.maxY), controlPoint: CGPoint(x: key.maxX, y: key.maxY))
        p.addLine(to: CGPoint(x: key.minX + kr, y: key.maxY))
        p.addQuadCurve(to: CGPoint(x: key.minX, y: key.maxY - kr), controlPoint: CGPoint(x: key.minX, y: key.maxY))
        p.addLine(to: CGPoint(x: key.minX, y: key.minY + 8))
        p.addCurve(to: CGPoint(x: bubble.minX, y: bubble.maxY - 12),
                   controlPoint1: CGPoint(x: key.minX, y: key.minY - 2),
                   controlPoint2: CGPoint(x: bubble.minX, y: bubble.maxY + 2))
        p.addLine(to: CGPoint(x: bubble.minX, y: bubble.minY + r))
        p.addQuadCurve(to: CGPoint(x: bubble.minX + r, y: bubble.minY), controlPoint: CGPoint(x: bubble.minX, y: bubble.minY))
        p.close()
        return p
    }
}

/// The row of accented / symbol options shown on long press. Selection follows the finger.
final class AlternatesView: UIView {
    let options: [String]
    private var labels: [UILabel] = []
    private let theme: KeyboardTheme
    private let cellWidth: CGFloat
    private(set) var selectedIndex: Int = 0 { didSet { refresh() } }

    init(options: [String], keyFrame: CGRect, theme: KeyboardTheme, bounds container: CGRect) {
        self.options = options
        self.theme = theme
        let longest = options.map { $0.count }.max() ?? 1
        cellWidth = longest > 2 ? max(keyFrame.width * 1.4, 46) : max(keyFrame.width, 32)
        let height = max(keyFrame.height + 4, 46)
        let width = min(cellWidth * CGFloat(options.count) + 10, container.width - 8)
        var x = keyFrame.midX - cellWidth / 2 - 5
        if x + width > container.maxX - 4 { x = container.maxX - 4 - width }
        x = max(container.minX + 4, x)
        let y = max(container.minY + 2, keyFrame.minY - height - 6)
        super.init(frame: CGRect(x: x, y: y, width: width, height: height))
        isUserInteractionEnabled = false
        backgroundColor = theme.popup
        layer.cornerRadius = theme.cornerRadius + 5
        layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = theme.isDark ? 0.5 : 0.2
        layer.shadowRadius = 10
        layer.shadowOffset = CGSize(width: 0, height: 3)

        let cell = (width - 10) / CGFloat(options.count)
        for (i, option) in options.enumerated() {
            let l = UILabel(frame: CGRect(x: 5 + CGFloat(i) * cell, y: 5, width: cell, height: height - 10))
            l.text = Self.display(option)
            l.textAlignment = .center
            l.font = .systemFont(ofSize: option.count > 2 ? 17 : 25)
            l.adjustsFontSizeToFitWidth = true
            l.minimumScaleFactor = 0.5
            l.layer.cornerRadius = theme.cornerRadius
            l.layer.cornerCurve = .continuous
            l.layer.masksToBounds = true
            addSubview(l)
            labels.append(l)
        }
        // Start on the option above the finger.
        selectedIndex = Int(((keyFrame.midX - frame.minX - 5) / cell).rounded(.down)).clamped(0, options.count - 1)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Lone combining marks (Arabic harakat) are shown on a dotted circle.
    static func display(_ option: String) -> String {
        if option.unicodeScalars.count == 1, let s = option.unicodeScalars.first,
           s.properties.generalCategory == .nonspacingMark {
            return "◌" + option
        }
        return option
    }

    func track(x: CGFloat) {
        let cell = (bounds.width - 10) / CGFloat(options.count)
        let index = Int(((x - frame.minX - 5) / cell).rounded(.down)).clamped(0, options.count - 1)
        if index != selectedIndex { selectedIndex = index }
    }

    var selected: String { options[selectedIndex] }

    private func refresh() {
        for (i, l) in labels.enumerated() {
            let on = i == selectedIndex
            l.backgroundColor = on ? theme.accent : .clear
            l.textColor = on ? theme.accentText : theme.keyText
        }
    }
}

extension Comparable {
    func clamped(_ lo: Self, _ hi: Self) -> Self { min(max(self, lo), hi) }
}
