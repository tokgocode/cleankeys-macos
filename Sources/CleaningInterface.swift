import AppKit
import QuartzCore

enum CleaningMode: String, CaseIterable {
    case keyboard, screen

    var menuTitle: String {
        switch self {
        case .keyboard: return "Keyboard Cleaning"
        case .screen: return "Screen Cleaning"
        }
    }
}

enum CleaningTheme: String, CaseIterable {
    case aurora, zen, cosmos, pureBlack, pureWhite

    var title: String {
        switch self {
        case .aurora: return "Aurora"
        case .zen: return "Zen"
        case .cosmos: return "Cosmos"
        case .pureBlack: return "Pure Black"
        case .pureWhite: return "Pure White"
        }
    }

    var palette: CleaningPalette {
        switch self {
        case .aurora:
            return .init(backgrounds: [0x0B192B, 0x102E3B, 0x091923], glows: [0x2EBDA5, 0x426EAB],
                         text: 0xF2FAF8, secondary: 0xB4CCCB, accent: 0x8DE9D0,
                         surface: 0x203C47, buttonText: 0x0B302A, dark: true)
        case .zen:
            return .init(backgrounds: [0xF8F4E9, 0xE6EDE1, 0xE9E1D5], glows: [0x99C4A1, 0xE1BB86],
                         text: 0x263C33, secondary: 0x4C6459, accent: 0x38765B,
                         surface: 0xD3DFD2, buttonText: 0xFFFFFF, dark: false)
        case .cosmos:
            return .init(backgrounds: [0x130F24, 0x252044, 0x111A33], glows: [0x9A65D6, 0x4275D0],
                         text: 0xF6F2FF, secondary: 0xC4BEDD, accent: 0xD6BDFF,
                         surface: 0x37324F, buttonText: 0x291741, dark: true)
        case .pureBlack:
            return .init(backgrounds: [0x000000], glows: [],
                         text: 0xF5F5F5, secondary: 0xB0B0B0, accent: 0xFFFFFF,
                         surface: 0x262626, buttonText: 0x111111, dark: true)
        case .pureWhite:
            return .init(backgrounds: [0xFFFFFF], glows: [],
                         text: 0x202020, secondary: 0x555555, accent: 0x242424,
                         surface: 0xE9E9E9, buttonText: 0xFFFFFF, dark: false)
        }
    }
}

struct CleaningPalette {
    let backgrounds: [NSColor]
    let glows: [NSColor]
    let text: NSColor
    let secondary: NSColor
    let accent: NSColor
    let surface: NSColor
    let buttonText: NSColor
    let dark: Bool

    init(backgrounds: [UInt32], glows: [UInt32], text: UInt32, secondary: UInt32,
         accent: UInt32, surface: UInt32, buttonText: UInt32, dark: Bool) {
        self.backgrounds = backgrounds.map(Self.color)
        self.glows = glows.map(Self.color)
        self.text = Self.color(text)
        self.secondary = Self.color(secondary)
        self.accent = Self.color(accent)
        self.surface = Self.color(surface)
        self.buttonText = Self.color(buttonText)
        self.dark = dark
    }

    private static func color(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

/// Soft light fields are drawn once by Core Animation and drift independently.
/// Coordinates are fractions of the screen, measured from the lower left.
final class ThemeBackgroundView: NSView {
    private struct Light {
        let layer: CAGradientLayer
        let center: CGPoint
        let radius: CGSize
        let travel: CGPoint
        let seconds: Double
    }

    private let base = CAGradientLayer()
    private let stars = CAShapeLayer()
    private var lights: [Light] = []
    private var lastSize = CGSize.zero
    private var reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

    override var isOpaque: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.addSublayer(base)
        base.startPoint = CGPoint(x: 0.10, y: 0.90)
        base.endPoint = CGPoint(x: 0.90, y: 0.10)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(motionChanged),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { NSWorkspace.shared.notificationCenter.removeObserver(self) }

    func apply(_ theme: CleaningTheme) {
        let palette = theme.palette
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        layer?.backgroundColor = palette.backgrounds[0].cgColor
        base.colors = palette.backgrounds.count > 1 ? palette.backgrounds.map(\.cgColor) : nil
        lights.forEach { $0.layer.removeFromSuperlayer() }
        lights.removeAll()
        stars.removeFromSuperlayer()
        stars.path = nil

        // A soft pool, a translucent curved fold, and a diffuse outer halo.
        let pool: [(Double, CGFloat)] = [(0, 1), (0.34, 0.68), (0.72, 0.17), (1, 0)]
        let fold: [(Double, CGFloat)] = [(0, 0), (0.45, 0.08), (0.69, 0.44),
                                       (0.80, 1), (0.84, 0.35), (0.91, 0.08), (1, 0)]
        let haze: [(Double, CGFloat)] = [(0, 0.12), (0.47, 0.65), (0.65, 1), (0.86, 0.20), (1, 0)]
        func add(_ color: NSColor, _ stops: [(Double, CGFloat)], strength: CGFloat,
                 center: CGPoint, radius: CGSize, travel: CGPoint, seconds: Double) {
            let field = CAGradientLayer()
            field.type = .radial
            field.startPoint = CGPoint(x: 0.5, y: 0.5)
            field.endPoint = CGPoint(x: 1, y: 1)
            field.locations = stops.map { NSNumber(value: $0.0) }
            field.colors = stops.map { color.withAlphaComponent($0.1 * strength).cgColor }
            layer?.addSublayer(field)
            lights.append(Light(layer: field, center: center, radius: radius, travel: travel, seconds: seconds))
        }

        switch theme {
        case .aurora:
            // Two offset arcs on the left form a slowly shifting turquoise curtain.
            add(palette.glows[0], pool, strength: 0.42, center: .init(x: 0.04, y: 0.74),
                radius: .init(width: 0.5, height: 0.66), travel: .init(x: 0.10, y: -0.18), seconds: 14)
            add(palette.accent, fold, strength: 0.22, center: .init(x: -0.245, y: 1.10),
                radius: .init(width: 0.72, height: 1.13), travel: .init(x: 0.025, y: -0.10), seconds: 16)
            add(palette.glows[0], fold, strength: 0.32, center: .init(x: -0.28, y: 0.97),
                radius: .init(width: 0.75, height: 0.81), travel: .init(x: 0.02, y: 0.14), seconds: 12)
            add(palette.glows[1], pool, strength: 0.60, center: .init(x: 0.96, y: 0.30),
                radius: .init(width: 0.49, height: 0.78), travel: .init(x: -0.08, y: 0.19), seconds: 19)
            add(palette.glows[0], fold, strength: 0.33, center: .init(x: 1.20, y: -0.18),
                radius: .init(width: 0.69, height: 1.14), travel: .init(x: -0.02, y: -0.13), seconds: 15)
        case .zen:
            // Broad sage shadows and a sunlit edge, with very little contrast.
            add(palette.accent, haze, strength: 0.18, center: .init(x: -0.10, y: 1.15),
                radius: .init(width: 0.62, height: 1.06), travel: .init(x: -0.08, y: -0.17), seconds: 21)
            add(palette.glows[0], pool, strength: 0.56, center: .init(x: 0.07, y: 0.49),
                radius: .init(width: 0.38, height: 0.67), travel: .init(x: 0.13, y: 0.19), seconds: 18)
            add(palette.glows[1], pool, strength: 0.54, center: .init(x: 0.89, y: 0.16),
                radius: .init(width: 0.47, height: 0.76), travel: .init(x: -0.06, y: 0.24), seconds: 16)
            add(.white, fold, strength: 0.39, center: .init(x: 1.06, y: -0.34),
                radius: .init(width: 0.71, height: 1.18), travel: .init(x: 0.06, y: 0.12), seconds: 20)
        case .cosmos:
            add(palette.glows[0], pool, strength: 0.52, center: .init(x: 0.12, y: 0.65),
                radius: .init(width: 0.37, height: 0.64), travel: .init(x: 0.06, y: -0.22), seconds: 19)
            add(palette.glows[1], haze, strength: 0.29, center: .init(x: -0.06, y: 0.84),
                radius: .init(width: 0.44, height: 0.89), travel: .init(x: 0.07, y: 0.16), seconds: 16)
            add(palette.glows[1], pool, strength: 0.58, center: .init(x: 0.93, y: 0.26),
                radius: .init(width: 0.42, height: 0.72), travel: .init(x: -0.09, y: 0.24), seconds: 18)
            add(palette.glows[0], haze, strength: 0.30, center: .init(x: 1.12, y: 0.05),
                radius: .init(width: 0.45, height: 0.94), travel: .init(x: -0.07, y: -0.10), seconds: 14)
            stars.fillColor = palette.text.withAlphaComponent(0.48).cgColor
            layer?.addSublayer(stars)
        case .pureBlack, .pureWhite:
            break
        }
        positionLayers()
    }

    override func layout() {
        super.layout()
        guard bounds.size != lastSize else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        positionLayers()
        CATransaction.commit()
    }

    private func positionLayers() {
        lastSize = bounds.size
        base.frame = bounds
        let w = bounds.width, h = bounds.height
        for light in lights {
            light.layer.bounds = CGRect(x: 0, y: 0, width: 2 * w * light.radius.width,
                                        height: 2 * h * light.radius.height)
            light.layer.position = CGPoint(x: w * light.center.x, y: h * light.center.y)
        }
        if stars.superlayer != nil {
            // One static path for the entire sky. Keep the controls and timer clear.
            stars.frame = bounds
            let sky = CGMutablePath()
            var seed: UInt32 = 2026
            func sample() -> CGFloat {
                seed = seed &* 1664525 &+ 1013904223
                return CGFloat(seed) / CGFloat(UInt32.max)
            }
            for _ in 0..<210 {
                let x = sample(), y = sample()
                let radius = 0.45 + pow(sample(), 3) * 0.95
                guard abs(x - 0.5) > 0.21, y < 0.88 else { continue }
                sky.addEllipse(in: CGRect(x: w * x - radius, y: h * y - radius,
                                          width: 2 * radius, height: 2 * radius))
            }
            stars.path = sky
        }
        updateMotion(reduced: reduceMotion)
    }

    @objc private func motionChanged() {
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if reduced != reduceMotion { updateMotion(reduced: reduced) }
    }

    func updateMotion(reduced: Bool) {
        reduceMotion = reduced
        for light in lights {
            let field = light.layer
            field.removeAnimation(forKey: "drift")
            guard !reduced, !bounds.isEmpty else { continue }
            let drift = CABasicAnimation(keyPath: "position")
            drift.fromValue = field.position
            drift.toValue = CGPoint(x: field.position.x + bounds.width * light.travel.x,
                                    y: field.position.y + bounds.height * light.travel.y)
            drift.duration = light.seconds
            drift.autoreverses = true
            drift.repeatCount = .infinity
            drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            field.add(drift, forKey: "drift")
        }
    }
}

private final class CountdownRing: NSView {
    var fraction: Double = 1 { didSet { needsDisplay = true } }
    var trackColor: NSColor = .gray { didSet { needsDisplay = true } }
    var progressColor: NSColor = .white { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let lineWidth = max(3, min(bounds.width, bounds.height) * 0.026)
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        let radius = min(bounds.width, bounds.height) / 2 - lineWidth
        guard radius > 0 else { return }
        let track = NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius,
                                               width: radius * 2, height: radius * 2))
        track.lineWidth = lineWidth
        trackColor.setStroke()
        track.stroke()
        guard fraction > 0 else { return }
        let progress = NSBezierPath()
        if fraction >= 1 {
            progress.appendOval(in: NSRect(x: center.x - radius, y: center.y - radius,
                                           width: radius * 2, height: radius * 2))
        } else {
            progress.appendArc(withCenter: center, radius: radius, startAngle: 90,
                               endAngle: 90 - 360 * CGFloat(fraction), clockwise: true)
        }
        progress.lineWidth = lineWidth
        progress.lineCapStyle = .round
        progressColor.setStroke()
        progress.stroke()
    }
}

private final class PillButton: NSButton {
    private let pointSize: CGFloat

    init(pointSize: CGFloat, height: CGFloat) {
        self.pointSize = pointSize
        super.init(frame: .zero)
        isBordered = false
        setButtonType(.momentaryPushIn)
        focusRingType = .none
        keyEquivalent = ""
        wantsLayer = true
        layer?.cornerRadius = height / 2
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: height).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func apply(title: String, foreground: NSColor, background: NSColor) {
        self.title = title
        attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: pointSize, weight: .semibold),
            .foregroundColor: foreground
        ])
        setAccessibilityLabel(title)
        layer?.backgroundColor = background.cgColor
    }
}

/// Full-display content only. The AppDelegate owns the event tap, timing and
/// confirmation state; this view can neither start nor stop keyboard protection.
final class CleaningOverlayView: NSView {
    private let mode: CleaningMode
    private let scale: CGFloat
    private let background = ThemeBackgroundView(frame: .zero)
    private var theme: CleaningTheme
    private var palette: CleaningPalette { theme.palette }
    private let onFinish: () -> Void
    private let onToggleScreenTone: () -> Void

    private var clock: NSTextField!
    private var hint: NSTextField!
    private var finishButton: PillButton!
    private var toggleButton: PillButton?
    private var ring: CountdownRing?
    private var screenPanel: NSView?
    private var primaryLabels: [NSTextField] = []
    private var secondaryLabels: [NSTextField] = []
    private var confirming = false

    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) {}
    override func keyUp(with event: NSEvent) {}
    override func flagsChanged(with event: NSEvent) {}

    init(frame: NSRect, mode: CleaningMode, theme: CleaningTheme,
         onFinish: @escaping () -> Void, onToggleScreenTone: @escaping () -> Void) {
        self.mode = mode
        self.theme = theme
        self.scale = max(0.50, min(1.12, min(frame.width / 780, frame.height / 700)))
        self.onFinish = onFinish
        self.onToggleScreenTone = onToggleScreenTone
        super.init(frame: frame)
        background.frame = bounds
        background.autoresizingMask = [.width, .height]
        addSubview(background)
        switch mode {
        case .keyboard: makeKeyboardInterface()
        case .screen: makeScreenInterface()
        }
        applyPalette()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func label(_ value: String, size: CGFloat, weight: NSFont.Weight,
                       primary: Bool = true, monospaced: Bool = false) -> NSTextField {
        let field = NSTextField(labelWithString: value)
        field.font = monospaced
            ? .monospacedDigitSystemFont(ofSize: size * scale, weight: weight)
            : .systemFont(ofSize: size * scale, weight: weight)
        field.alignment = .center
        field.lineBreakMode = .byWordWrapping
        field.maximumNumberOfLines = 2
        if primary { primaryLabels.append(field) } else { secondaryLabels.append(field) }
        return field
    }

    private func symbol(_ name: String, size: CGFloat, color: NSColor) -> NSImageView {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size * scale, weight: .medium))
        let view = NSImageView(image: image ?? NSImage())
        view.contentTintColor = color
        view.imageScaling = .scaleProportionallyDown
        view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            view.widthAnchor.constraint(equalToConstant: size * scale + 8),
            view.heightAnchor.constraint(equalToConstant: size * scale + 8)
        ])
        return view
    }

    private func stack(_ views: [NSView], orientation: NSUserInterfaceLayoutOrientation,
                       spacing: CGFloat) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = orientation
        stack.alignment = orientation == .vertical ? .centerX : .centerY
        stack.spacing = spacing * scale
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }

    private func makeFinishButton(height: CGFloat, width: CGFloat) -> PillButton {
        let button = PillButton(pointSize: 15 * scale, height: height * scale)
        button.target = self
        button.action = #selector(finishClicked)
        button.widthAnchor.constraint(equalToConstant: width * scale).isActive = true
        return button
    }

    private func makeKeyboardInterface() {
        let brand = stack([symbol("keyboard", size: 20, color: palette.text),
                           label("CleanKeys", size: 16, weight: .semibold)], orientation: .horizontal, spacing: 8)
        let status = stack([symbol("checkmark.shield", size: 16, color: palette.accent),
                            label("Keyboard protected", size: 13, weight: .medium)], orientation: .horizontal, spacing: 5)
        addSubview(brand)
        addSubview(status)

        let icon = symbol("sparkles", size: 36, color: palette.accent)
        let title = label("Time for a little refresh.", size: 32, weight: .semibold)
        let subtitle = label("Your keyboard is temporarily disabled.", size: 16, weight: .regular, primary: false)

        let ring = CountdownRing(frame: .zero)
        self.ring = ring
        ring.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            ring.widthAnchor.constraint(equalToConstant: 226 * scale),
            ring.heightAnchor.constraint(equalTo: ring.widthAnchor)
        ])
        clock = label("03:00", size: 48, weight: .light, monospaced: true)
        clock.setAccessibilityLabel("Time remaining")
        let remaining = label("REMAINING", size: 10, weight: .medium, primary: false)
        let clockStack = stack([clock, remaining], orientation: .vertical, spacing: 3)
        ring.addSubview(clockStack)
        NSLayoutConstraint.activate([
            clockStack.centerXAnchor.constraint(equalTo: ring.centerXAnchor),
            clockStack.centerYAnchor.constraint(equalTo: ring.centerYAnchor)
        ])

        finishButton = makeFinishButton(height: 46, width: 236)
        hint = label("Automatically restores keyboard input when the timer ends.", size: 13,
                     weight: .regular, primary: false)
        let content = stack([icon, title, subtitle, ring, finishButton, hint], orientation: .vertical, spacing: 12)
        content.setCustomSpacing(25 * scale, after: subtitle)
        content.setCustomSpacing(26 * scale, after: ring)
        content.setCustomSpacing(13 * scale, after: finishButton)
        addSubview(content)

        let footer = label("Not a lock screen. Keep your Mac attended.", size: 12, weight: .regular, primary: false)
        footer.translatesAutoresizingMaskIntoConstraints = false
        addSubview(footer)
        let margin = 32 * scale
        NSLayoutConstraint.activate([
            brand.leadingAnchor.constraint(equalTo: leadingAnchor, constant: margin),
            brand.topAnchor.constraint(equalTo: topAnchor, constant: margin),
            status.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -margin),
            status.centerYAnchor.constraint(equalTo: brand.centerYAnchor),
            status.leadingAnchor.constraint(greaterThanOrEqualTo: brand.trailingAnchor, constant: 12),
            content.centerXAnchor.constraint(equalTo: centerXAnchor),
            content.centerYAnchor.constraint(equalTo: centerYAnchor),
            content.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 16),
            content.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -16),
            footer.centerXAnchor.constraint(equalTo: centerXAnchor),
            footer.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -margin),
            footer.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 12),
            footer.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -12)
        ])
    }

    private func makeScreenInterface() {
        let panel = NSView(frame: .zero)
        panel.wantsLayer = true
        panel.layer?.cornerRadius = 16 * scale
        panel.translatesAutoresizingMaskIntoConstraints = false
        screenPanel = panel
        addSubview(panel)

        clock = label("03:00", size: 23, weight: .medium, monospaced: true)
        clock.setAccessibilityLabel("Time remaining")
        let title = label("Screen cleaning", size: 13, weight: .semibold)
        let clockGroup = stack([title, clock], orientation: .vertical, spacing: 3)
        let toggle = PillButton(pointSize: 13 * scale, height: 36 * scale)
        toggle.target = self
        toggle.action = #selector(toggleClicked)
        toggle.widthAnchor.constraint(equalToConstant: 150 * scale).isActive = true
        toggleButton = toggle
        finishButton = makeFinishButton(height: 36, width: 160)
        let actions = stack([clockGroup, toggle, finishButton], orientation: .horizontal, spacing: 14)

        hint = label("Keyboard blocked · Keep your Mac attended", size: 11,
                     weight: .regular, primary: false)
        let content = stack([actions, hint], orientation: .vertical, spacing: 9)
        panel.addSubview(content)
        let inset = 14 * scale
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: panel.topAnchor, constant: inset),
            content.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -inset),
            content.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: inset),
            content.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -inset),
            panel.centerXAnchor.constraint(equalTo: centerXAnchor),
            panel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -24 * scale),
            panel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 10),
            panel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -10)
        ])
    }

    private func applyPalette() {
        let palette = self.palette
        background.apply(theme)
        appearance = NSAppearance(named: palette.dark ? .darkAqua : .aqua)
        primaryLabels.forEach { $0.textColor = palette.text }
        secondaryLabels.forEach { $0.textColor = palette.secondary }
        ring?.trackColor = palette.surface
        ring?.progressColor = palette.accent
        screenPanel?.layer?.backgroundColor = palette.surface.cgColor
        toggleButton?.apply(title: theme == .pureBlack ? "Switch to white" : "Switch to black",
                            foreground: palette.text, background: palette.backgrounds[0])
        updateConfirmation(confirming)
    }

    func setScreenTone(_ theme: CleaningTheme) {
        guard mode == .screen, theme == .pureBlack || theme == .pureWhite else { return }
        self.theme = theme
        applyPalette()
    }

    func update(remaining: Int, fraction: Double, confirming: Bool) {
        clock.stringValue = Countdown.display(remaining)
        clock.setAccessibilityValue(clock.stringValue)
        ring?.fraction = fraction
        if self.confirming != confirming { updateConfirmation(confirming) }
    }

    private func updateConfirmation(_ confirming: Bool) {
        self.confirming = confirming
        finishButton.apply(title: confirming ? "Confirm finish" : "Finish cleaning…",
                           foreground: palette.buttonText, background: palette.accent)
        if confirming {
            hint.stringValue = "Click again within 4 seconds to restore keyboard input."
        } else {
            hint.stringValue = mode == .keyboard
                ? "Automatically restores keyboard input when the timer ends."
                : "Keyboard blocked · Keep your Mac attended"
        }
    }

    @objc private func finishClicked() { onFinish() }
    @objc private func toggleClicked() { onToggleScreenTone() }
}

/// A short, click-through confirmation shown only after successful restoration.
func makeCompletionToast(on screen: NSScreen) -> NSPanel {
    let frame = NSRect(x: screen.visibleFrame.midX - 138, y: screen.visibleFrame.maxY - 84,
                       width: 276, height: 62)
    let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false, screen: screen)
    panel.setFrame(frame, display: false)
    panel.isReleasedWhenClosed = false
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.level = .floating
    panel.hasShadow = true
    panel.ignoresMouseEvents = true
    panel.hidesOnDeactivate = false
    let background = NSVisualEffectView(frame: NSRect(origin: .zero, size: frame.size))
    background.material = .hudWindow
    background.state = .active
    background.blendingMode = .behindWindow
    background.appearance = NSAppearance(named: .darkAqua)
    background.wantsLayer = true
    background.layer?.cornerRadius = 18
    background.layer?.masksToBounds = true
    panel.contentView = background
    let image = NSImageView(image: NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil) ?? NSImage())
    image.contentTintColor = .systemGreen
    image.translatesAutoresizingMaskIntoConstraints = false
    image.widthAnchor.constraint(equalToConstant: 28).isActive = true
    image.heightAnchor.constraint(equalToConstant: 28).isActive = true
    let title = NSTextField(labelWithString: "All clean!")
    title.font = .systemFont(ofSize: 16, weight: .semibold)
    title.textColor = .white
    let subtitle = NSTextField(labelWithString: "Keyboard input restored")
    subtitle.font = .systemFont(ofSize: 12)
    subtitle.textColor = NSColor(white: 0.82, alpha: 1)
    let labels = NSStackView(views: [title, subtitle])
    labels.orientation = .vertical
    labels.alignment = .leading
    labels.spacing = 3
    let stack = NSStackView(views: [image, labels])
    stack.orientation = .horizontal
    stack.alignment = .centerY
    stack.spacing = 12
    stack.translatesAutoresizingMaskIntoConstraints = false
    background.addSubview(stack)
    NSLayoutConstraint.activate([
        stack.centerXAnchor.constraint(equalTo: background.centerXAnchor),
        stack.centerYAnchor.constraint(equalTo: background.centerYAnchor)
    ])
    return panel
}
