import AppKit
import CoreGraphics
import ApplicationServices
import Carbon

private let appName = "CleanKeys"

/// The event tap never reads, stores or logs key values.
final class KeyboardGate {
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    var onFailure: (() -> Void)?

    var healthy: Bool {
        guard let port else { return false }
        return CFMachPortIsValid(port) && CGEvent.tapIsEnabled(tap: port)
    }

    func start() -> Bool {
        stop()
        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap,
            options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, info in
                guard let info else { return Unmanaged.passUnretained(event) }
                let gate = Unmanaged<KeyboardGate>.fromOpaque(info).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    DispatchQueue.main.async { gate.onFailure?() }
                    return Unmanaged.passUnretained(event)
                }
                if type == .keyDown || type == .keyUp || type == .flagsChanged { return nil }
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ), let runSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            return false
        }
        port = tap
        source = runSource
        CFRunLoopAddSource(CFRunLoopGetMain(), runSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        if !healthy { stop(); return false }
        return true
    }

    func stop() {
        if let port {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
        }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        source = nil
        port = nil
    }

    deinit { stop() }
}

final class CleaningWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Swallows accidental keyboard input even at the local window level.
final class CleaningView: NSView {
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) {}
    override func keyUp(with event: NSEvent) {}
    override func flagsChanged(with event: NSEvent) {}
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let gate = KeyboardGate()
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var windows: [CleaningWindow] = []
    private var timers: [NSTextField] = []
    private var buttons: [NSButton] = []
    private var instructions: [NSTextField] = []
    private var timer: Timer?
    private var deadline: Date?
    private var confirmUntil: Date?
    private var duration = 180
    private var workspaceObservers: [NSObjectProtocol] = []
    private var isCleaning: Bool { deadline != nil }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        gate.onFailure = { [weak self] in self?.finish(reason: "Keyboard protection was interrupted.") }
        refreshMenu()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification,
                     NSWorkspace.screensDidSleepNotification] {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.finish(reason: nil)
            })
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        finish(reason: nil)
        for observer in workspaceObservers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
    }

    @objc private func screensChanged() {
        if isCleaning { finish(reason: "Display configuration changed.") }
    }

    private func refreshMenu() {
        if let button = status.button {
            button.image = NSImage(systemSymbolName: isCleaning ? "lock.fill" : "keyboard",
                accessibilityDescription: isCleaning ? "Keyboard blocked" : "CleanKeys")
            button.image?.isTemplate = true
            button.toolTip = isCleaning ? "CleanKeys: cleaning mode active" : "CleanKeys"
        }
        let menu = NSMenu()
        let heading = NSMenuItem(title: isCleaning ? "Keyboard protected" : appName, action: nil, keyEquivalent: "")
        heading.isEnabled = false
        menu.addItem(heading)
        menu.addItem(.separator())
        if isCleaning {
            menu.addItem(item("End cleaning mode…", #selector(endFromMenu)))
        } else {
            for (minutes, title) in [(1, "Clean for 1 minute"), (3, "Clean for 3 minutes"), (5, "Clean for 5 minutes")] {
                let entry = item(title, #selector(beginFromMenu(_:)))
                entry.tag = minutes * 60
                menu.addItem(entry)
            }
            menu.addItem(.separator())
            menu.addItem(item("Permissions & help…", #selector(showHelp)))
        }
        menu.addItem(.separator())
        menu.addItem(item("Quit CleanKeys", #selector(quit)))
        status.menu = menu
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
        entry.target = self
        return entry
    }

    @objc private func beginFromMenu(_ sender: NSMenuItem) {
        guard !isCleaning else { return }
        duration = sender.tag
        guard AXIsProcessTrusted() else {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
            showHelp()
            return
        }
        guard !IsSecureEventInputEnabled() else {
            alert("Secure keyboard input is active", "Close any password prompt or secure-input session before starting CleanKeys. No keys have been blocked.")
            return
        }
        guard !NSScreen.screens.isEmpty, gate.start() else {
            alert("Keyboard protection could not start", "Check Accessibility and Input Monitoring permissions in System Settings, then quit and reopen CleanKeys. No cleaning mode was started.")
            return
        }
        deadline = Date().addingTimeInterval(TimeInterval(duration))
        confirmUntil = nil
        makeWindows()
        refreshMenu()
        tick()
        let heartbeat = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        timer = heartbeat
        RunLoop.main.add(heartbeat, forMode: .common)
    }

    private func makeWindows() {
        // Borderless opaque screens cover the desktop. This is NOT an authenticated lock screen.
        for screen in NSScreen.screens {
            let window = CleaningWindow(contentRect: screen.frame, styleMask: [.borderless],
                backing: .buffered, defer: false, screen: screen)
            window.setFrame(screen.frame, display: false)
            window.isReleasedWhenClosed = false
            window.backgroundColor = .black
            window.isOpaque = true
            window.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            window.hasShadow = false
            window.hidesOnDeactivate = false
            let view = CleaningView(frame: NSRect(origin: .zero, size: screen.frame.size))
            window.contentView = view

            let title = label("Cleaning mode", size: 27, weight: .semibold, color: .white)
            let subtitle = label("Keyboard input is blocked", size: 14, weight: .regular,
                                 color: NSColor(white: 0.64, alpha: 1))
            let time = label("", size: 42, weight: .medium, color: .white)
            time.font = .monospacedDigitSystemFont(ofSize: 42, weight: .medium)
            let hint = label("Automatically ends when the timer expires", size: 12, weight: .regular,
                             color: NSColor(white: 0.55, alpha: 1))
            let button = NSButton(title: "Finish cleaning…", target: self, action: #selector(finishPressed))
            button.bezelStyle = .rounded
            button.controlSize = .large
            button.keyEquivalent = ""
            button.appearance = NSAppearance(named: .darkAqua)
            button.setContentHuggingPriority(.required, for: .vertical)
            let bottom = label("This is not macOS Lock Screen • Keep your Mac attended",
                               size: 11, weight: .regular, color: NSColor(white: 0.5, alpha: 1))
            let stack = NSStackView(views: [title, subtitle, time, hint, button, bottom])
            stack.orientation = .vertical
            stack.alignment = .centerX
            stack.spacing = 13
            stack.setCustomSpacing(28, after: subtitle)
            stack.setCustomSpacing(23, after: hint)
            stack.setCustomSpacing(24, after: button)
            stack.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
                stack.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 12),
                stack.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -12)
            ])
            timers.append(time)
            buttons.append(button)
            instructions.append(hint)
            windows.append(window)
            window.orderFrontRegardless()
        }
        NSApp.activate(ignoringOtherApps: true)
        if let window = windows.first {
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(window.contentView)
        }
    }

    private func label(_ value: String, size: CGFloat, weight: NSFont.Weight, color: NSColor) -> NSTextField {
        let field = NSTextField(labelWithString: value)
        field.font = .systemFont(ofSize: size, weight: weight)
        field.textColor = color
        field.alignment = .center
        field.lineBreakMode = .byWordWrapping
        field.maximumNumberOfLines = 2
        return field
    }

    private func tick() {
        guard let deadline else { return }
        guard gate.healthy, !IsSecureEventInputEnabled() else {
            finish(reason: "Keyboard protection was interrupted or secure input became active.")
            return
        }
        let remaining = Countdown.secondsRemaining(until: deadline)
        if remaining == 0 { finish(reason: nil); return }
        let text = Countdown.display(remaining)
        timers.forEach { $0.stringValue = text }
        if let confirmUntil, Date() >= confirmUntil {
            self.confirmUntil = nil
            buttons.forEach { $0.title = "Finish cleaning…" }
            instructions.forEach { $0.stringValue = "Automatically ends when the timer expires" }
        }
    }

    @objc private func finishPressed() {
        guard isCleaning else { return }
        if let confirmUntil, Date() < confirmUntil {
            finish(reason: nil)
        } else {
            confirmUntil = Date().addingTimeInterval(4)
            buttons.forEach { $0.title = "Confirm finish" }
            instructions.forEach { $0.stringValue = "Click again to restore keyboard input" }
        }
    }

    @objc private func endFromMenu() { finishPressed() }
    @objc private func quit() { NSApp.terminate(nil) }

    private func finish(reason: String?) {
        guard isCleaning else { gate.stop(); return }
        // Tear down the tap first, then remove every overlay.
        deadline = nil
        confirmUntil = nil
        timer?.invalidate()
        timer = nil
        gate.stop()
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        timers.removeAll()
        buttons.removeAll()
        instructions.removeAll()
        refreshMenu()
        if let reason { status.button?.toolTip = "CleanKeys stopped: " + reason }
    }

    @objc private func showHelp() {
        NSApp.activate(ignoringOtherApps: true)
        let dialog = NSAlert()
        dialog.messageText = "Set up CleanKeys"
        dialog.informativeText = "Allow CleanKeys in System Settings → Privacy & Security → Accessibility. If the event tap is still unavailable, check Input Monitoring too.\n\nStart cleaning while your Mac is unlocked. CleanKeys covers your desktop and suppresses ordinary keyboard events, but cannot guarantee protection at the macOS password screen, FileVault or system-level power keys. Keep your Mac attended."
        dialog.addButton(withTitle: "Open Accessibility Settings")
        dialog.addButton(withTitle: "Open Input Monitoring")
        dialog.addButton(withTitle: "Close")
        let result = dialog.runModal()
        let pane: String?
        switch result {
        case .alertFirstButtonReturn: pane = "Privacy_Accessibility"
        case .alertSecondButtonReturn: pane = "Privacy_ListenEvent"
        default: pane = nil
        }
        if let pane, let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?" + pane) {
            NSWorkspace.shared.open(url)
        }
    }

    private func alert(_ title: String, _ body: String) {
        NSApp.activate(ignoringOtherApps: true)
        let dialog = NSAlert()
        dialog.messageText = title
        dialog.informativeText = body
        dialog.addButton(withTitle: "OK")
        dialog.runModal()
    }
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.run()
