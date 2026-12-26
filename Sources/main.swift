import AppKit
import CoreGraphics
import ApplicationServices
import Carbon
import OSLog

private let appName = "CleanKeys"

/// Only describes why protection stopped; never contains key or user data.
private enum CleaningInterruption: String {
    case sessionInactive
    case systemSleep
    case displaySleep
    case displayChanged
    case secureInput
    case eventTapUnavailable

    var title: String {
        switch self {
        case .sessionInactive: return "macOS session became inactive"
        case .systemSleep: return "Mac went to sleep"
        case .displaySleep: return "Display went to sleep"
        case .displayChanged: return "Display configuration changed"
        case .secureInput: return "Secure keyboard input became active"
        case .eventTapUnavailable: return "Keyboard protection was interrupted"
        }
    }
}


/// The event tap never reads, stores or logs key values.
final class KeyboardGate {
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var generation: UInt64 = 0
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
                    // Ignore a delayed callback from a tap that has already been removed.
                    let generation = gate.generation
                    DispatchQueue.main.async { [weak gate] in
                        guard let gate, gate.generation == generation, gate.port != nil else { return }
                        gate.onFailure?()
                    }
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
        generation &+= 1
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

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let gate = KeyboardGate()
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let logger = Logger(subsystem: "com.tokgocode.cleankeys", category: "lifecycle")
    private var lastInterruption: CleaningInterruption?
    private var showingStatusMenu = false
    private var windows: [CleaningWindow] = []
    private var overlays: [CleaningOverlayView] = []
    private var completionToast: NSPanel?
    private var mode: CleaningMode = .keyboard
    private var screenTone: CleaningTheme = .pureBlack
    private var theme = CleaningTheme(rawValue: UserDefaults.standard.string(forKey: "appearance") ?? "") ?? .aurora
    private var timer: Timer?
    private var deadline: Date?
    private var confirmUntil: Date?
    private var duration = 180
    private var workspaceObservers: [NSObjectProtocol] = []
    private var isCleaning: Bool { deadline != nil }
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        logger.notice("CleanKeys process launched")
        gate.onFailure = { [weak self] in
            self?.finish(interruption: IsSecureEventInputEnabled() ? .secureInput : .eventTapUnavailable)
        }
        if let button = status.button {
            button.target = self
            button.action = #selector(showStatusMenu(_:))
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        }
        refreshStatusIcon()
        let center = NSWorkspace.shared.notificationCenter
        let interruptions: [(Notification.Name, CleaningInterruption)] = [
            (NSWorkspace.willSleepNotification, .systemSleep),
            (NSWorkspace.sessionDidResignActiveNotification, .sessionInactive),
            (NSWorkspace.screensDidSleepNotification, .displaySleep)
        ]
        for (name, reason) in interruptions {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                guard let self else { return }
                self.hideCompletionToast()
                self.finish(interruption: reason)
            })
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // CleanKeys is a menu bar accessory, not a window-based application.
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        logger.notice("CleanKeys process terminating")
        finish()
        hideCompletionToast()
        for observer in workspaceObservers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
    }

    @objc private func screensChanged() {
        if isCleaning { finish(interruption: .displayChanged) }
    }

    private func refreshStatusIcon() {
        if let button = status.button {
            button.image = NSImage(systemSymbolName: isCleaning ? "lock.fill" : "keyboard",
                accessibilityDescription: isCleaning ? "Keyboard blocked" : "CleanKeys")
            button.image?.isTemplate = true
            button.toolTip = isCleaning ? "CleanKeys: cleaning mode active"
                : lastInterruption.map { "CleanKeys — " + $0.title } ?? "CleanKeys"
        }
    }

    @objc private func showStatusMenu(_ button: NSStatusBarButton) {
        guard !showingStatusMenu else { return }
        // Capture the pointer before constructing the menu. A status item can
        // move between displays or be rearranged by macOS between clicks.
        let keyboard = NSApp.currentEvent?.type == .keyDown || NSApp.currentEvent?.type == .keyUp
        let pointer = keyboard ? nil : NSEvent.mouseLocation
        let rect = button.window?.convertToScreen(button.convert(button.bounds, to: nil))
        let displays = NSScreen.screens.map { screen in
            let height = max(NSStatusBar.system.thickness, screen.safeAreaInsets.top,
                             screen.frame.maxY - screen.visibleFrame.maxY)
            return MenuDisplay(frame: screen.frame, menuBarHeight: height)
        }
        let menu = makeStatusMenu()
        showingStatusMenu = true
        button.highlight(true)
        defer {
            button.highlight(false)
            showingStatusMenu = false
        }
        if let origin = MenuPlacement.origin(button: rect, pointer: pointer, displays: displays,
                                             menuWidth: menu.size.width) {
            menu.popUp(positioning: nil, at: origin, in: nil)
        } else {
            // During a display reconfiguration, only the local view may be available.
            let bounds = button.bounds
            let corner = NSPoint(x: bounds.minX, y: button.isFlipped ? bounds.maxY : bounds.minY)
            menu.popUp(positioning: nil, at: corner, in: button)
        }
    }

    private func makeStatusMenu() -> NSMenu {
        let menu = NSMenu()
        let heading = NSMenuItem(title: isCleaning ? "Keyboard protected" : appName, action: nil, keyEquivalent: "")
        heading.isEnabled = false
        menu.addItem(heading)
        menu.addItem(.separator())
        if isCleaning {
            menu.addItem(item("End cleaning mode…", #selector(endFromMenu)))
            if mode == .screen {
                menu.addItem(item(screenTone == .pureBlack ? "Switch to white" : "Switch to black",
                                  #selector(toggleScreenTone)))
            }
        } else {
            for mode in CleaningMode.allCases {
                let modeEntry = NSMenuItem(title: mode.menuTitle, action: nil, keyEquivalent: "")
                modeEntry.image = NSImage(systemSymbolName: mode == .keyboard ? "keyboard" : "display",
                                          accessibilityDescription: nil)
                let durations = NSMenu()
                for minutes in [1, 3, 5] {
                    let title = "Clean for \(minutes) minute" + (minutes == 1 ? "" : "s")
                    let entry = item(title, #selector(beginFromMenu(_:)))
                    entry.tag = minutes * 60
                    entry.representedObject = mode.rawValue
                    durations.addItem(entry)
                }
                modeEntry.submenu = durations
                menu.addItem(modeEntry)
            }
            menu.addItem(.separator())
            let appearance = NSMenuItem(title: "Appearance", action: nil, keyEquivalent: "")
            appearance.image = NSImage(systemSymbolName: "paintpalette", accessibilityDescription: nil)
            let themes = NSMenu()
            for option in CleaningTheme.allCases {
                let entry = item(option.title, #selector(selectTheme(_:)))
                entry.representedObject = option.rawValue
                entry.state = theme == option ? .on : .off
                themes.addItem(entry)
            }
            appearance.submenu = themes
            menu.addItem(appearance)
            menu.addItem(item("Permissions & help…", #selector(showHelp)))
        }
        menu.addItem(.separator())
        menu.addItem(item("Quit CleanKeys", #selector(quit)))
        return menu
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
        entry.target = self
        return entry
    }

    @objc private func selectTheme(_ sender: NSMenuItem) {
        guard !isCleaning, let value = sender.representedObject as? String,
              let selected = CleaningTheme(rawValue: value) else { return }
        theme = selected
        UserDefaults.standard.set(selected.rawValue, forKey: "appearance")
    }

    @objc private func toggleScreenTone() {
        guard isCleaning, mode == .screen else { return }
        screenTone = screenTone == .pureBlack ? .pureWhite : .pureBlack
        overlays.forEach { $0.setScreenTone(screenTone) }
    }

    @objc private func beginFromMenu(_ sender: NSMenuItem) {
        guard !isCleaning, let value = sender.representedObject as? String,
              let selected = CleaningMode(rawValue: value),
              [60, 180, 300].contains(sender.tag) else { return }
        hideCompletionToast()
        mode = selected
        screenTone = .pureBlack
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
        lastInterruption = nil
        deadline = Date().addingTimeInterval(TimeInterval(duration))
        confirmUntil = nil
        logger.notice("Cleaning session started")
        makeWindows()
        refreshStatusIcon()
        tick()
        guard isCleaning else { return }
        let heartbeat = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        timer = heartbeat
        RunLoop.main.add(heartbeat, forMode: .common)
    }

    private func makeWindows() {
        // Opaque screens cover the desktop. This is NOT an authenticated lock screen.
        for screen in NSScreen.screens {
            let overlayTheme = mode == .screen ? screenTone : theme
            let window = CleaningWindow(contentRect: screen.frame, styleMask: [.borderless],
                backing: .buffered, defer: false, screen: screen)
            window.setFrame(screen.frame, display: false)
            window.isReleasedWhenClosed = false
            window.backgroundColor = overlayTheme.palette.backgrounds[0]
            window.isOpaque = true
            window.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            window.hasShadow = false
            window.hidesOnDeactivate = false
            let view = CleaningOverlayView(frame: NSRect(origin: .zero, size: screen.frame.size),
                mode: mode, theme: overlayTheme,
                onFinish: { [weak self] in self?.finishPressed() },
                onToggleScreenTone: { [weak self] in self?.toggleScreenTone() })
            window.contentView = view
            overlays.append(view)
            windows.append(window)
            window.orderFrontRegardless()
        }
        NSApp.activate(ignoringOtherApps: true)
        if let window = windows.first {
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(window.contentView)
        }
    }

    private func tick() {
        guard let deadline else { return }
        // Yield to system authentication rather than interfering with it.
        if IsSecureEventInputEnabled() {
            finish(interruption: .secureInput)
            return
        }
        guard gate.healthy else {
            finish(interruption: .eventTapUnavailable)
            return
        }
        let now = Date()
        let remaining = Countdown.secondsRemaining(until: deadline, now: now)
        if remaining == 0 { finish(completed: true); return }
        if let confirmUntil, now >= confirmUntil { self.confirmUntil = nil }
        let fraction = Countdown.fractionRemaining(until: deadline, duration: duration, now: now)
        overlays.forEach { $0.update(remaining: remaining, fraction: fraction, confirming: confirmUntil != nil) }
    }

    @objc private func finishPressed() {
        guard isCleaning else { return }
        if IsSecureEventInputEnabled() {
            finish(interruption: .secureInput)
            return
        }
        guard gate.healthy else {
            finish(interruption: .eventTapUnavailable)
            return
        }
        if let confirmUntil, Date() < confirmUntil {
            finish(completed: true)
        } else {
            confirmUntil = Date().addingTimeInterval(4)
            tick()
        }
    }

    @objc private func endFromMenu() { finishPressed() }
    @objc private func quit() { NSApp.terminate(nil) }

    private func finish(interruption: CleaningInterruption? = nil, completed: Bool = false) {
        guard isCleaning else { gate.stop(); return }
        // Tear down the tap first, then remove every overlay.
        deadline = nil
        confirmUntil = nil
        timer?.invalidate()
        timer = nil
        gate.stop()
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        overlays.removeAll()
        lastInterruption = interruption
        if let interruption {
            logger.notice("Cleaning interrupted: \(interruption.rawValue, privacy: .public)")
        } else if completed {
            logger.notice("Cleaning completed; keyboard restored")
        } else {
            logger.notice("Cleaning ended; keyboard restored")
        }
        refreshStatusIcon()
        if completed { showCompletionToast() }
    }

    private func hideCompletionToast() {
        completionToast?.orderOut(nil)
        completionToast = nil
    }

    private func showCompletionToast() {
        hideCompletionToast()
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let toast = makeCompletionToast(on: screen)
        completionToast = toast
        toast.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self, weak toast] in
            guard let self, let toast, self.completionToast === toast else { return }
            self.hideCompletionToast()
        }
    }

    @objc private func showHelp() {
        NSApp.activate(ignoringOtherApps: true)
        let dialog = NSAlert()
        dialog.messageText = "Set up CleanKeys"
        dialog.informativeText = "Allow CleanKeys in System Settings → Privacy & Security → Accessibility. If the event tap is still unavailable, check Input Monitoring too.\n\nStart cleaning while your Mac is unlocked. CleanKeys covers your desktop and suppresses ordinary keyboard events, but does not block Touch ID, the power button, or macOS authentication. Avoid pressing Touch ID while cleaning. If macOS locks or secure input begins, cleaning ends safely; the menu bar app stays available after unlocking. Keep your Mac attended."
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
