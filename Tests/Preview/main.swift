import AppKit
import QuartzCore

// This harness never installs an event tap or requests input permissions.
let app = NSApplication.shared
let live = CommandLine.arguments.dropFirst(2).contains("--live")
app.setActivationPolicy(live ? .accessory : .prohibited)
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func descendants(of view: NSView) -> [NSView] {
    [view] + view.subviews.flatMap(descendants(of:))
}

// Optional windowed demo. Only the theme background animates, so this preview
// cannot be mistaken for an active cleaning session.
final class LightPreview: NSObject, NSWindowDelegate {
    private let themes: [CleaningTheme] = [.aurora, .zen, .cosmos]
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 600),
                                 styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
    private let background = ThemeBackgroundView(frame: .zero)

    func show() {
        window.title = "CleanKeys — Light preview (keyboard stays active)"
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 380, height: 280)
        let content = window.contentView!
        background.frame = content.bounds
        background.autoresizingMask = [.width, .height]
        content.addSubview(background)
        let selector = NSSegmentedControl(labels: themes.map(\.title), trackingMode: .selectOne,
                                          target: self, action: #selector(selectTheme(_:)))
        selector.selectedSegment = 0
        selector.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(selector)
        NSLayoutConstraint.activate([
            selector.centerXAnchor.constraint(equalTo: background.centerXAnchor),
            selector.bottomAnchor.constraint(equalTo: background.bottomAnchor, constant: -24)
        ])
        selectTheme(selector)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func selectTheme(_ sender: NSSegmentedControl) {
        guard themes.indices.contains(sender.selectedSegment) else { return }
        let theme = themes[sender.selectedSegment]
        background.apply(theme)
        sender.appearance = NSAppearance(named: theme.palette.dark ? .darkAqua : .aqua)
    }

    func windowWillClose(_ notification: Notification) { NSApp.terminate(nil) }
}

if live {
    let preview = LightPreview()
    preview.show()
    withExtendedLifetime(preview) { app.run() }
    exit(0)
}

func render(mode: CleaningMode, theme: CleaningTheme, size: NSSize, name: String) throws {
    let frame = NSRect(origin: .zero, size: size)
    let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    var finishClicks = 0
    var toneClicks = 0
    let overlay = CleaningOverlayView(frame: frame, mode: mode, theme: theme,
        onFinish: { finishClicks += 1 }, onToggleScreenTone: { toneClicks += 1 })
    window.contentView = overlay
    overlay.update(remaining: 138, fraction: 138.0 / 180, confirming: false)
    overlay.layoutSubtreeIfNeeded()

    let views = descendants(of: overlay)
    let labels = views.compactMap { $0 as? NSTextField }
    let buttons = views.compactMap { $0 as? NSButton }
    assert(labels.contains { $0.stringValue == "02:18" })
    guard let finish = buttons.first(where: { $0.title == "Finish cleaning…" }) else {
        fatalError("Missing finish button in \(name)")
    }
    func checkVisibleControls() {
        overlay.layoutSubtreeIfNeeded()
        for view in (labels.map { $0 as NSView } + buttons.map { $0 as NSView }) {
            let frame = view.convert(view.bounds, to: overlay)
            assert(overlay.bounds.contains(frame), "Control clipped in \(name): \(view)")
            assert(frame.width > 0 && frame.height > 0, "Collapsed control in \(name)")
        }
    }
    checkVisibleControls()
    assert(finish.target != nil && finish.action != nil)

    guard let bitmap = overlay.bitmapImageRepForCachingDisplay(in: overlay.bounds) else {
        fatalError("Cannot allocate preview bitmap")
    }
    overlay.cacheDisplay(in: overlay.bounds, to: bitmap)
    guard let image = bitmap.representation(using: .png, properties: [:]) else {
        fatalError("Cannot encode preview")
    }
    try image.write(to: output.appendingPathComponent(name + ".png"))

    guard let background = views.compactMap({ $0 as? ThemeBackgroundView }).first else {
        fatalError("Missing theme background")
    }
    let layers = background.layer?.sublayers ?? []
    func drifts() -> [CABasicAnimation] {
        layers.compactMap { $0.animation(forKey: "drift") as? CABasicAnimation }
    }
    let decorative = theme != .pureBlack && theme != .pureWhite
    assert(drifts().isEmpty == (!decorative || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion))
    background.updateMotion(reduced: true)
    assert(drifts().isEmpty)
    background.updateMotion(reduced: false)
    assert(drifts().isEmpty == !decorative)
    for motion in drifts() {
        assert(motion.keyPath == "position" && motion.autoreverses && motion.duration >= 12)
        assert(motion.repeatCount.isInfinite)
    }
    if decorative && name != "keyboard-compact" {
        // Snapshot the extreme of each light's travel to check readability.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in layers {
            if let drift = layer.animation(forKey: "drift") as? CABasicAnimation,
               let point = (drift.toValue as? NSValue)?.pointValue {
                layer.removeAnimation(forKey: "drift")
                layer.position = point
            }
        }
        CATransaction.commit()
        overlay.cacheDisplay(in: overlay.bounds, to: bitmap)
        let shifted = bitmap.representation(using: .png, properties: [:])!
        assert(shifted != image, "Expected visible lighting change in \(name)")
        try shifted.write(to: output.appendingPathComponent(name + "-shifted.png"))
    }

    overlay.update(remaining: 137, fraction: 137.0 / 180, confirming: true)
    assert(finish.title == "Confirm finish")
    assert(labels.contains { $0.stringValue.contains("within 4 seconds") })
    checkVisibleControls()
    overlay.update(remaining: 133, fraction: 133.0 / 180, confirming: false)
    assert(finish.title == "Finish cleaning…")
    assert(finishClicks == 0 && toneClicks == 0)
    // Dispatch only to the offscreen view's test closures.
    assert(app.sendAction(finish.action!, to: finish.target, from: finish))
    assert(finishClicks == 1)
    if mode == .screen {
        let toggle = buttons.first { $0 !== finish }
        assert(toggle != nil)
        assert(app.sendAction(toggle!.action!, to: toggle!.target, from: toggle))
        assert(toneClicks == 1)
        overlay.setScreenTone(theme == .pureBlack ? .pureWhite : .pureBlack)
        assert(toggle?.title == (theme == .pureBlack ? "Switch to black" : "Switch to white"))
        checkVisibleControls()
    }
    window.close()
    print("Pass: \(name)")
}

for theme in CleaningTheme.allCases {
    try render(mode: .keyboard, theme: theme, size: NSSize(width: 1280, height: 800),
               name: "keyboard-\(theme.rawValue)")
}
for tone in [CleaningTheme.pureBlack, .pureWhite] {
    try render(mode: .screen, theme: tone, size: NSSize(width: 1280, height: 800),
               name: "screen-\(tone.rawValue)")
}
try render(mode: .keyboard, theme: .aurora, size: NSSize(width: 800, height: 480), name: "keyboard-compact")
try render(mode: .screen, theme: .pureWhite, size: NSSize(width: 800, height: 480), name: "screen-compact")
