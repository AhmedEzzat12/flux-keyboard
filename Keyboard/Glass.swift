import UIKit

/// Liquid Glass on iOS 26+, with plain system styles as the fallback on older versions.
enum Glass {
    static func button(prominent: Bool = false) -> UIButton.Configuration {
        if #available(iOS 26.0, *) {
            return prominent ? .prominentGlass() : .glass()
        }
        return prominent ? .filled() : .gray()
    }

    /// A glass (or blur) background view with continuous rounded corners.
    static func background(cornerRadius: CGFloat, tint: UIColor? = nil, dark: Bool) -> UIVisualEffectView {
        let view: UIVisualEffectView
        if #available(iOS 26.0, *) {
            let effect = UIGlassEffect(style: .regular)
            effect.tintColor = tint
            view = UIVisualEffectView(effect: effect)
        } else {
            view = UIVisualEffectView(effect: UIBlurEffect(style: dark ? .systemThickMaterialDark : .systemThickMaterialLight))
        }
        view.layer.cornerRadius = cornerRadius
        view.layer.cornerCurve = .continuous
        view.clipsToBounds = true
        view.isUserInteractionEnabled = false
        return view
    }

    static func symbol(_ name: String, size: CGFloat = 17, weight: UIImage.SymbolWeight = .regular) -> UIImage? {
        UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: weight))
    }
}

/// Scroll view for rows of buttons inside the keyboard. Buttons react on touch down (`delaysContentTouches`
/// is off), and a drag that starts on a button still scrolls: UIScrollView refuses to take touches back
/// from controls by default.
final class PanelScrollView: UIScrollView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        prepareForKeyboard()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func touchesShouldCancel(in view: UIView) -> Bool { true }
}

/// A sideways scroller whose content fades out at the left edge once scrolled, for a row that starts beside
/// another button (a hard cut there looked broken).
final class FadingScrollView: UIScrollView {
    private let fade = CAGradientLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        prepareForKeyboard()
        fade.startPoint = CGPoint(x: 0, y: 0.5)
        fade.endPoint = CGPoint(x: 1, y: 0.5)
        layer.mask = fade
    }

    required init?(coder: NSCoder) { fatalError() }

    override func touchesShouldCancel(in view: UIView) -> Bool { true }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.frame = bounds
        // Grows in over the first points scrolled, so nothing is faded at rest.
        let edge = UIColor(white: 0, alpha: 1 - min(1, max(0, contentOffset.x / 12)))
        fade.colors = [edge.cgColor, UIColor.black.cgColor, UIColor.black.cgColor]
        fade.locations = [0, NSNumber(value: Double(16 / bounds.width)), 1]
        CATransaction.commit()
    }
}

extension UIScrollView {
    /// Scroll views inside the keyboard:
    /// - Buttons react to a touch at once. By default a scroll view holds touches back for 150 ms to see
    ///   if they scroll, and a quick tap in that window can be dropped. Dragging still scrolls.
    /// - iOS 26 blurs content near scroll view edges; inside a keyboard that just smears the controls.
    func prepareForKeyboard() {
        delaysContentTouches = false
        if #available(iOS 26.0, *) {
            for effect in [topEdgeEffect, bottomEdgeEffect, leftEdgeEffect, rightEdgeEffect] { effect.isHidden = true }
        }
    }
}

/// Whether keyboard animations run: the user's setting, and never with Reduce Motion.
enum Motion {
    static var enabled = true

    static func update(setting: Bool) {
        enabled = setting && !UIAccessibility.isReduceMotionEnabled
    }

    /// Runs `changes` with a short spring when motion is on, instantly otherwise.
    static func spring(_ duration: TimeInterval = 0.28, damping: CGFloat = 0.82, delay: TimeInterval = 0,
                       _ changes: @escaping () -> Void, completion: ((Bool) -> Void)? = nil) {
        guard enabled else { changes(); completion?(true); return }
        UIView.animate(withDuration: duration, delay: delay, usingSpringWithDamping: damping, initialSpringVelocity: 0,
                       options: [.allowUserInteraction, .beginFromCurrentState], animations: changes, completion: completion)
    }
}
