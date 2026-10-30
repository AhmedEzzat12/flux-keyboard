import UIKit

/// One drawn key. Touches are handled by `KeyboardView`, never by the key itself.
final class KeyView: UIView {
    let key: Key
    private let capLayer = CALayer()
    private let label = UILabel()
    private let hintLabel = UILabel()
    private let iconView = UIImageView()
    private var theme: KeyboardTheme
    private let showBorders: Bool

    var isHighlighted = false { didSet { applyColors() } }

    init(key: Key, theme: KeyboardTheme, showBorders: Bool) {
        self.key = key
        self.theme = theme
        self.showBorders = showBorders
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        layer.addSublayer(capLayer)

        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.5
        addSubview(label)

        hintLabel.font = .systemFont(ofSize: 10, weight: .regular)
        hintLabel.textAlignment = .right
        addSubview(hintLabel)

        iconView.contentMode = .center
        addSubview(iconView)

        configureContent()
        applyColors()
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
        accessibilityLabel = accessibilityText
    }

    required init?(coder: NSCoder) { fatalError() }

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
        }
    }

    private func configureContent() {
        if let symbol = key.symbol {
            let config = UIImage.SymbolConfiguration(pointSize: 18, weight: .regular)
            iconView.image = UIImage(systemName: symbol, withConfiguration: config)
            label.isHidden = true
        } else {
            let text: String
            switch key.kind {
            case .character(let c): text = c
            default: text = key.label ?? ""
            }
            label.text = text
            let isLetterLike = key.kind == .character(text) && text.count == 1 && !key.isSpecial
            if isLetterLike {
                label.font = .systemFont(ofSize: 25, weight: .regular)
            } else if case .space = key.kind {
                label.font = .systemFont(ofSize: 15, weight: .regular)
            } else if key.width >= 2.5, case .character = key.kind {
                label.font = .systemFont(ofSize: 26, weight: .regular)   // Number pad digits
            } else {
                label.font = .systemFont(ofSize: 16, weight: .regular)
            }
        }
        hintLabel.text = key.hint
        hintLabel.isHidden = key.hint == nil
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
        } else if key.isSpecial {
            fill = theme.specialKey; text = theme.specialKeyText
        } else {
            fill = theme.key; text = theme.keyText
        }
        if isHighlighted {
            // Native: special keys flip to the regular key color. Others darken.
            if key.isSpecial && !key.isAccent {
                fill = theme.key
            } else {
                fill = fill.adjustedBrightness(theme.isDark ? 1.35 : 0.82)
            }
        }
        if !showBorders && !key.isAccent && !isHighlighted {
            fill = .clear
        }
        capLayer.backgroundColor = fill.cgColor
        capLayer.shadowColor = theme.keyShadow.cgColor
        capLayer.shadowOpacity = (theme.nativeShape && showBorders) ? 1 : 0
        capLayer.shadowOffset = CGSize(width: 0, height: 1)
        capLayer.shadowRadius = 0
        label.textColor = text
        iconView.tintColor = text
        hintLabel.textColor = theme.hintText
    }

    /// The visible cap is inset inside the touch cell so the gaps still register touches.
    static func capInsets(for bounds: CGRect) -> UIEdgeInsets {
        let h: CGFloat = bounds.width < 30 ? 2.5 : 3
        return UIEdgeInsets(top: 5, left: h, bottom: 5, right: h)
    }

    var capFrame: CGRect { bounds.inset(by: Self.capInsets(for: bounds)) }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let cap = capFrame
        capLayer.frame = cap
        capLayer.cornerRadius = theme.nativeShape ? 5 : min(8, cap.height / 4)
        CATransaction.commit()
        label.frame = cap.insetBy(dx: 2, dy: 0)
        // Lowercase letters sit slightly high in SF; nudge like the system keyboard.
        if key.isLetter, let c = key.character, c == c.lowercased() {
            label.frame = label.frame.offsetBy(dx: 0, dy: -1.5)
        }
        iconView.frame = cap
        hintLabel.frame = CGRect(x: cap.minX, y: cap.minY + 2, width: cap.width - 4, height: 12)
    }
}

extension UIColor {
    func adjustedBrightness(_ factor: CGFloat) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        if getHue(&h, saturation: &s, brightness: &b, alpha: &a) {
            return UIColor(hue: h, saturation: s, brightness: min(max(b * factor, 0), 1), alpha: max(a, 0.35))
        }
        var w: CGFloat = 0
        getWhite(&w, alpha: &a)
        return UIColor(white: min(max(w * factor, 0), 1), alpha: max(a, 0.35))
    }
}

// MARK: - Popups

/// The magnified bubble shown above a pressed character key (iOS keycap shape).
final class KeyPreviewView: UIView {
    private let shape = CAShapeLayer()
    private let label = UILabel()

    init(text: String, keyFrame: CGRect, theme: KeyboardTheme, maxTop: CGFloat) {
        let bubbleW = keyFrame.width + 22
        let bubbleH = min(keyFrame.height * 1.05, keyFrame.minY - maxTop)
        let total = CGRect(x: keyFrame.midX - bubbleW / 2, y: keyFrame.minY - bubbleH,
                           width: bubbleW, height: bubbleH + keyFrame.height)
        super.init(frame: total)
        isUserInteractionEnabled = false
        let local = CGRect(x: (bubbleW - keyFrame.width) / 2, y: bubbleH, width: keyFrame.width, height: keyFrame.height)
        shape.path = Self.path(bubble: CGRect(x: 0, y: 0, width: bubbleW, height: bubbleH), key: local).cgPath
        shape.fillColor = theme.popup.withAlphaComponent(1).cgColor
        shape.shadowColor = UIColor.black.cgColor
        shape.shadowOpacity = 0.25
        shape.shadowRadius = 2
        shape.shadowOffset = CGSize(width: 0, height: 1)
        layer.addSublayer(shape)
        label.text = text
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 34, weight: .regular)
        label.textColor = theme.keyText
        label.frame = CGRect(x: 0, y: 2, width: bubbleW, height: bubbleH - 2)
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError() }

    static func path(bubble: CGRect, key: CGRect) -> UIBezierPath {
        let r: CGFloat = 8
        let p = UIBezierPath()
        p.move(to: CGPoint(x: bubble.minX + r, y: bubble.minY))
        p.addLine(to: CGPoint(x: bubble.maxX - r, y: bubble.minY))
        p.addQuadCurve(to: CGPoint(x: bubble.maxX, y: bubble.minY + r), controlPoint: CGPoint(x: bubble.maxX, y: bubble.minY))
        p.addLine(to: CGPoint(x: bubble.maxX, y: bubble.maxY - 10))
        p.addCurve(to: CGPoint(x: key.maxX, y: key.minY + 6),
                   controlPoint1: CGPoint(x: bubble.maxX, y: bubble.maxY),
                   controlPoint2: CGPoint(x: key.maxX, y: key.minY - 4))
        p.addLine(to: CGPoint(x: key.maxX, y: key.maxY - 5))
        p.addQuadCurve(to: CGPoint(x: key.maxX - 5, y: key.maxY), controlPoint: CGPoint(x: key.maxX, y: key.maxY))
        p.addLine(to: CGPoint(x: key.minX + 5, y: key.maxY))
        p.addQuadCurve(to: CGPoint(x: key.minX, y: key.maxY - 5), controlPoint: CGPoint(x: key.minX, y: key.maxY))
        p.addLine(to: CGPoint(x: key.minX, y: key.minY + 6))
        p.addCurve(to: CGPoint(x: bubble.minX, y: bubble.maxY - 10),
                   controlPoint1: CGPoint(x: key.minX, y: key.minY - 4),
                   controlPoint2: CGPoint(x: bubble.minX, y: bubble.maxY))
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
        cellWidth = longest > 2 ? max(keyFrame.width * 1.4, 46) : max(keyFrame.width, 30)
        let height = max(keyFrame.height, 42)
        let width = cellWidth * CGFloat(options.count) + 8
        var x = keyFrame.midX - cellWidth / 2 - 4
        if x + width > container.maxX - 2 { x = container.maxX - 2 - width }
        x = max(container.minX + 2, x)
        let y = max(container.minY + 2, keyFrame.minY - height - 4)
        super.init(frame: CGRect(x: x, y: y, width: width, height: height))
        isUserInteractionEnabled = false
        backgroundColor = theme.popup.withAlphaComponent(1)
        layer.cornerRadius = 10
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 4
        layer.shadowOffset = CGSize(width: 0, height: 1)

        for (i, option) in options.enumerated() {
            let l = UILabel(frame: CGRect(x: 4 + CGFloat(i) * cellWidth, y: 4, width: cellWidth, height: height - 8))
            l.text = option
            l.textAlignment = .center
            l.font = .systemFont(ofSize: option.count > 2 ? 17 : 24)
            l.adjustsFontSizeToFitWidth = true
            l.layer.cornerRadius = 7
            l.layer.masksToBounds = true
            addSubview(l)
            labels.append(l)
        }
        // Start on the option above the finger.
        selectedIndex = Int(((keyFrame.midX - frame.minX - 4) / cellWidth).rounded(.down)).clamped(0, options.count - 1)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    func track(x: CGFloat) {
        let local = x - frame.minX - 4
        let index = Int((local / cellWidth).rounded(.down)).clamped(0, options.count - 1)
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
