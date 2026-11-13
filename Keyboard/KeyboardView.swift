import UIKit

enum KeyEvent {
    case keyDown(Key)               // For haptic / sound feedback
    case insert(String)
    case delete
    case deleteWord
    case deleteWords(Int)           // Swipe-left-on-delete commit
    case deletePreview(Int)         // Swipe in progress, 0 cancels
    case space
    case returnKey
    case shiftTap
    case shiftDoubleTap
    case shiftReleasedAfterUse      // Shift was held while typing letters
    case page(KeyboardPage)
    case emoji
    case switchLanguage
    case cursorBegan
    case cursor(Int)
    case cursorEnded
    case glideBegan
    case glide([CGPoint])
}

protocol KeyboardViewDelegate: AnyObject {
    func keyboardView(_ view: KeyboardView, didEmit event: KeyEvent)
    /// A view covering the whole keyboard (including the suggestion strip) for popups.
    var popupContainer: UIView { get }
    func configureGlobeControl(_ control: UIControl)
}

final class KeyboardView: UIView {
    weak var delegate: KeyboardViewDelegate?

    private(set) var rows: [[Key]] = []
    private var cells: [(frame: CGRect, view: KeyView)] = []
    private var theme: KeyboardTheme
    private var settings: KeyboardSettings
    private var globeControl: UIControl?
    private(set) var page: KeyboardPage = .letters

    private let trail = CAShapeLayer()
    private var tracks: [ObjectIdentifier: TouchTrack] = [:]
    private var lastShiftTap: TimeInterval = 0
    private var shiftHeldTrack: TouchTrack?

    /// Letter key centers in this view's coordinates, used by the glide decoder.
    private(set) var letterCenters: [Character: CGPoint] = [:]
    private(set) var keyWidth: CGFloat = 36

    init(theme: KeyboardTheme, settings: KeyboardSettings) {
        self.theme = theme
        self.settings = settings
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        trail.fillColor = UIColor.clear.cgColor
        trail.lineCap = .round
        trail.lineJoin = .round
        trail.lineWidth = 6
        trail.zPosition = 10
        layer.addSublayer(trail)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Height of the first row relative to the others (a compact number row).
    private var firstRowScale: CGFloat = 1

    func setRows(_ rows: [[Key]], page: KeyboardPage, theme: KeyboardTheme, settings: KeyboardSettings,
                 firstRowScale: CGFloat = 1) {
        self.rows = rows
        self.firstRowScale = firstRowScale
        self.page = page
        self.theme = theme
        self.settings = settings
        trail.strokeColor = theme.accent.withAlphaComponent(0.85).cgColor
        // Same shape (shift, caps lock, return key label): update the existing keys instead of rebuilding them.
        let flat = rows.flatMap { $0 }
        if flat.count == cells.count,
           zip(flat, cells).allSatisfy({ ($0.kind == .globe) == ($1.view.key.kind == .globe) }) {
            for (key, cell) in zip(flat, cells) {
                cell.view.configure(key: key, theme: theme, showBorders: settings.keyBorders,
                                    textScale: CGFloat(settings.keyTextScale), widthScale: settings.keyWidthScale)
            }
            setNeedsLayout()
            return
        }
        cells.forEach { $0.view.removeFromSuperview() }
        globeControl?.removeFromSuperview()
        globeControl = nil
        cells = []
        for row in rows {
            for key in row {
                let v = KeyView(key: key, theme: theme, showBorders: settings.keyBorders,
                                textScale: CGFloat(settings.keyTextScale), widthScale: settings.keyWidthScale)
                insertSubview(v, at: 0)
                cells.append((.zero, v))
                if key.kind == .globe {
                    let control = UIControl()
                    addSubview(control)
                    delegate?.configureGlobeControl(control)
                    globeControl = control
                }
            }
        }
        // Tracks point at views that no longer exist; keep the touches but drop the visuals.
        for track in tracks.values { track.keyView = nil }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !rows.isEmpty else { return }
        let weights = rows.indices.map { $0 == 0 ? firstRowScale : 1 }
        let unitHeight = bounds.height / weights.reduce(0, +)
        // iOS leaves ~6.5pt between the outer keys and the keyboard edge.
        let area = bounds.insetBy(dx: 3.25, dy: 0)
        let maxUnits = rows.map { $0.reduce(0) { $0 + $1.width } }.max() ?? 10
        var index = 0
        letterCenters = [:]
        for (r, row) in rows.enumerated() {
            let units = row.reduce(0) { $0 + $1.width }
            let unitWidth = area.width / max(units, 10)
            var x = area.minX + (area.width - units * unitWidth) / 2
            let y = weights[..<r].reduce(0, +) * unitHeight
            let rowHeight = weights[r] * unitHeight
            for key in row {
                // Snap each edge once to the pixel grid, so neighbours share an edge and equal keys get equal
                // widths. (`.integral` rounded every key outward on its own, making some up to 2pt wider.)
                let frame = CGRect(x: snap(x), y: snap(y), width: snap(x + key.width * unitWidth) - snap(x),
                                   height: snap(y + rowHeight) - snap(y))
                cells[index].frame = frame
                cells[index].view.frame = frame
                if key.isLetter, let c = key.character?.lowercased().first {
                    letterCenters[c] = CGPoint(x: frame.midX, y: frame.midY)
                }
                if key.kind == .globe { globeControl?.frame = frame }
                x += key.width * unitWidth
                index += 1
            }
        }
        let letterRow = rows.first(where: { $0.contains { $0.isLetter } })
        keyWidth = area.width / max(letterRow?.reduce(0) { $0 + $1.width } ?? maxUnits, 10)
    }

    private func snap(_ v: CGFloat) -> CGFloat {
        let scale = window?.screen.scale ?? traitCollection.displayScale
        return (v * scale).rounded() / scale
    }

    func update(theme: KeyboardTheme) {
        self.theme = theme
        trail.strokeColor = theme.accent.withAlphaComponent(0.85).cgColor
        cells.forEach { $0.view.update(theme: theme) }
    }

    // MARK: Hit testing

    private func cell(at point: CGPoint) -> KeyView? {
        if let hit = cells.first(where: { $0.frame.contains(point) }) { return hit.view }
        // Fall back to the nearest key so gaps and edges still register.
        var best: KeyView?
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for c in cells {
            let dx = max(c.frame.minX - point.x, 0, point.x - c.frame.maxX)
            let dy = max(c.frame.minY - point.y, 0, point.y - c.frame.maxY)
            let d = dx * dx + dy * dy
            if d < bestDistance { bestDistance = d; best = c.view }
        }
        return bestDistance < 40 * 40 ? best : nil
    }

    // MARK: Touches

    final class TouchTrack {
        enum Mode { case pending, alternates, cursor, deleteSwipe, deleteRepeat, glide, pageSlide }
        let key: Key
        weak var keyView: KeyView?
        let start: CGPoint
        var mode: Mode = .pending
        var timer: Timer?
        var repeatCount = 0
        var points: [CGPoint] = []
        var cursorAnchorX: CGFloat = 0
        var deleteWords = 0
        var preview: UIView?
        var alternates: AlternatesView?
        var usedWhileHeld = false
        var pageBeforeSlide: KeyboardPage = .letters

        init(key: Key, view: KeyView, start: CGPoint) {
            self.key = key; self.keyView = view; self.start = start
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let p = touch.location(in: self)
            guard let view = cell(at: p) else { continue }
            if view.key.kind == .globe { continue }

            // Rollover: a new finger commits any pending character immediately.
            for (id, other) in tracks where other.mode == .pending && isCharacterLike(other.key) {
                commit(other)
                tracks[id] = nil
            }

            let track = TouchTrack(key: view.key, view: view, start: p)
            tracks[ObjectIdentifier(touch)] = track
            delegate?.keyboardView(self, didEmit: .keyDown(view.key))
            view.isHighlighted = true

            switch view.key.kind {
            case .character, .text:
                if view.key.instantAlternates {
                    showAlternates(track)
                } else {
                    showPreview(for: track)
                    scheduleLongPress(track)
                }
            case .delete:
                track.timer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self, weak track] _ in
                    guard let self, let track else { return }
                    self.startDeleteRepeat(track)
                }
            case .shift:
                let now = touch.timestamp
                if now - lastShiftTap < 0.35 {
                    delegate?.keyboardView(self, didEmit: .shiftDoubleTap)
                    lastShiftTap = 0
                } else {
                    delegate?.keyboardView(self, didEmit: .shiftTap)
                    lastShiftTap = now
                }
                shiftHeldTrack = track
            case .page(let target):
                track.mode = .pageSlide
                track.pageBeforeSlide = page
                delegate?.keyboardView(self, didEmit: .page(target))
            default:
                break
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let track = tracks[ObjectIdentifier(touch)] else { continue }
            let p = touch.location(in: self)
            let dx = p.x - track.start.x
            let dist = hypot(dx, p.y - track.start.y)

            switch track.mode {
            case .alternates:
                if let alt = track.alternates {
                    alt.track(x: convert(p, to: delegate?.popupContainer).x)
                }
            case .cursor:
                let step: CGFloat = 9
                let delta = p.x - track.cursorAnchorX
                let moves = Int(delta / step)
                if moves != 0 {
                    track.cursorAnchorX += CGFloat(moves) * step
                    delegate?.keyboardView(self, didEmit: .cursor(moves))
                }
            case .deleteSwipe:
                let words = max(0, Int((-dx - 10) / 24) + (dx < -10 ? 1 : 0))
                if words != track.deleteWords {
                    track.deleteWords = words
                    delegate?.keyboardView(self, didEmit: .deletePreview(words))
                }
            case .glide:
                if let last = track.points.last, hypot(p.x - last.x, p.y - last.y) < 3 { continue }
                track.points.append(p)
                if settings.glideTrail { updateTrail(track.points) }
            case .deleteRepeat:
                break
            case .pageSlide:
                // Highlight whichever key on the new page the finger is over.
                break
            case .pending:
                switch track.key.kind {
                case .space where settings.cursorGesture && abs(dx) > 12:
                    track.mode = .cursor
                    track.cursorAnchorX = p.x
                    track.timer?.invalidate()
                    delegate?.keyboardView(self, didEmit: .cursorBegan)
                case .delete where settings.deleteGesture && dx < -15:
                    track.timer?.invalidate()
                    track.mode = .deleteSwipe
                    track.deleteWords = 1
                    delegate?.keyboardView(self, didEmit: .deletePreview(1))
                case .character where track.key.isLetter && page == .letters && settings.glideTyping && dist > keyWidth * 0.6:
                    beginGlide(track, at: p)
                case .character, .text:
                    // Without glide, sliding moves the selection to the key under the finger.
                    if !settings.glideTyping || !track.key.isLetter, let v = cell(at: p), v !== track.keyView,
                       isCharacterLike(v.key) {
                        replaceTrackKey(touch: touch, track: track, with: v, at: p)
                    }
                default:
                    break
                }
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            guard let track = tracks[id] else { continue }
            tracks[id] = nil
            let p = touch.location(in: self)

            switch track.mode {
            case .pending:
                commit(track)
            case .alternates:
                if let alt = track.alternates { emitCharacter(alt.selected) }
            case .cursor:
                delegate?.keyboardView(self, didEmit: .cursorEnded)
            case .deleteSwipe:
                if track.deleteWords > 0 {
                    delegate?.keyboardView(self, didEmit: .deleteWords(track.deleteWords))
                } else {
                    delegate?.keyboardView(self, didEmit: .deletePreview(0))
                }
            case .deleteRepeat:
                break
            case .glide:
                endGlide(track)
            case .pageSlide:
                // Slid from ?123 onto a symbol: type it and return to the previous page.
                if hypot(p.x - track.start.x, p.y - track.start.y) > keyWidth * 0.8,
                   let v = cell(at: p), let c = v.key.character {
                    emitCharacter(c)
                    delegate?.keyboardView(self, didEmit: .page(track.pageBeforeSlide))
                }
            }
            if track.key.kind == .shift {
                if track.usedWhileHeld { delegate?.keyboardView(self, didEmit: .shiftReleasedAfterUse) }
                shiftHeldTrack = nil
            }
            cleanup(track)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            guard let track = tracks[id] else { continue }
            tracks[id] = nil
            if track.mode == .cursor { delegate?.keyboardView(self, didEmit: .cursorEnded) }
            if track.mode == .deleteSwipe { delegate?.keyboardView(self, didEmit: .deletePreview(0)) }
            cleanup(track)
        }
    }

    // MARK: Actions

    private func isCharacterLike(_ key: Key) -> Bool {
        switch key.kind {
        case .character, .text: return true
        default: return false
        }
    }

    private func commit(_ track: TouchTrack) {
        switch track.key.kind {
        case .character(let c): emitCharacter(c)
        case .text(let t): emitCharacter(t)
        case .delete: delegate?.keyboardView(self, didEmit: .delete)
        case .space: delegate?.keyboardView(self, didEmit: .space)
        case .returnKey: delegate?.keyboardView(self, didEmit: .returnKey)
        case .emoji: delegate?.keyboardView(self, didEmit: .emoji)
        case .language: delegate?.keyboardView(self, didEmit: .switchLanguage)
        default: break
        }
        track.mode = .deleteRepeat   // Mark as done so it is not committed twice.
        hidePopups(track)
        track.keyView?.isHighlighted = false
    }

    private func emitCharacter(_ text: String) {
        if let shift = shiftHeldTrack, shift.mode == .pending { shift.usedWhileHeld = true }
        delegate?.keyboardView(self, didEmit: .insert(text))
    }

    private func replaceTrackKey(touch: UITouch, track: TouchTrack, with view: KeyView, at p: CGPoint) {
        cleanup(track)
        let new = TouchTrack(key: view.key, view: view, start: p)
        tracks[ObjectIdentifier(touch)] = new
        view.isHighlighted = true
        showPreview(for: new)
        scheduleLongPress(new)
    }

    private func scheduleLongPress(_ track: TouchTrack) {
        guard !track.key.longPressOptions.isEmpty else { return }
        track.timer = Timer.scheduledTimer(withTimeInterval: max(0.15, settings.longPressDelay), repeats: false) {
            [weak self, weak track] _ in
            guard let self, let track, track.mode == .pending else { return }
            self.showAlternates(track)
        }
    }

    private func startDeleteRepeat(_ track: TouchTrack) {
        guard track.mode == .pending else { return }
        track.mode = .deleteRepeat
        delegate?.keyboardView(self, didEmit: .delete)
        track.timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self, weak track] timer in
            guard let self, let track else { timer.invalidate(); return }
            track.repeatCount += 1
            // After ~1.5s of holding, accelerate to whole words like Gboard.
            if track.repeatCount > 18 {
                if track.repeatCount % 3 == 0 { self.delegate?.keyboardView(self, didEmit: .deleteWord) }
            } else {
                self.delegate?.keyboardView(self, didEmit: .delete)
            }
        }
    }

    // MARK: Glide

    private func beginGlide(_ track: TouchTrack, at p: CGPoint) {
        track.timer?.invalidate()
        hidePopups(track)
        track.keyView?.isHighlighted = false
        track.mode = .glide
        track.points = [track.start, p]
        // Any other pending key is part of fast typing, not this gesture.
        delegate?.keyboardView(self, didEmit: .glideBegan)
        trail.removeAllAnimations()
        trail.opacity = 1
        if settings.glideTrail { updateTrail(track.points) }
    }

    private func endGlide(_ track: TouchTrack) {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        fade.duration = 0.25
        trail.add(fade, forKey: "fade")
        trail.opacity = 0
        if track.points.count >= 2 {
            delegate?.keyboardView(self, didEmit: .glide(track.points))
        }
    }

    private func updateTrail(_ points: [CGPoint]) {
        let path = UIBezierPath()
        let recent = points.suffix(60)
        guard let first = recent.first else { return }
        path.move(to: first)
        var previous = first
        for point in recent.dropFirst() {
            let mid = CGPoint(x: (previous.x + point.x) / 2, y: (previous.y + point.y) / 2)
            path.addQuadCurve(to: mid, controlPoint: previous)
            previous = point
        }
        path.addLine(to: previous)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trail.frame = bounds
        trail.path = path.cgPath
        CATransaction.commit()
    }

    // MARK: Popups

    private func showPreview(for track: TouchTrack) {
        guard settings.keyPopup, !track.key.isSpecial, let view = track.keyView,
              let container = delegate?.popupContainer else { return }
        let text: String
        switch track.key.kind {
        case .character(let c): text = c
        case .text(let t): text = t
        default: return
        }
        let capFrame = view.convert(view.capFrame, to: container)
        guard capFrame.minY - container.bounds.minY > 20 else { return }
        // Like iOS, the bubble appears the instant the key is touched (no fade-in) and is reused, not rebuilt.
        let preview = previewPool.popLast() ?? KeyPreviewView()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        preview.configure(text: text, keyFrame: capFrame, theme: theme, maxTop: container.bounds.minY)
        preview.isHidden = false
        if preview.superview !== container { container.addSubview(preview) }
        CATransaction.commit()
        track.preview = preview
    }

    /// Spare key preview bubbles; one per finger is enough.
    private var previewPool: [KeyPreviewView] = []

    private func showAlternates(_ track: TouchTrack) {
        guard let view = track.keyView, let container = delegate?.popupContainer else { return }
        if let preview = track.preview as? KeyPreviewView {
            preview.isHidden = true
            previewPool.append(preview)
        }
        track.preview = nil
        let capFrame = view.convert(view.capFrame, to: container)
        let alt = AlternatesView(options: track.key.longPressOptions, keyFrame: capFrame, theme: theme,
                                 bounds: container.bounds)
        container.addSubview(alt)
        track.alternates = alt
        if Motion.enabled {
            alt.alpha = 0
            alt.transform = CGAffineTransform(translationX: 0, y: 10).scaledBy(x: 0.88, y: 0.88)
            Motion.spring(0.3, damping: 0.72) {
                alt.alpha = 1
                alt.transform = .identity
            }
        }
        track.mode = .alternates
        delegate?.keyboardView(self, didEmit: .keyDown(track.key))
    }

    private func hidePopups(_ track: TouchTrack) {
        if let preview = track.preview as? KeyPreviewView {
            preview.isHidden = true
            previewPool.append(preview)
            track.preview = nil
        }
        for popup in [track.preview, track.alternates].compactMap({ $0 }) {
            guard Motion.enabled else { popup.removeFromSuperview(); continue }
            UIView.animate(withDuration: 0.08, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                popup.alpha = 0
            } completion: { _ in popup.removeFromSuperview() }
        }
        track.preview = nil
        track.alternates = nil
    }

    private func cleanup(_ track: TouchTrack) {
        track.timer?.invalidate()
        track.timer = nil
        hidePopups(track)
        track.keyView?.isHighlighted = false
    }

    func cancelAllTouches() {
        for track in tracks.values { cleanup(track) }
        tracks = [:]
    }
}
