import AppKit
import WebKit

@main
@MainActor
final class Chat: NSObject, NSApplicationDelegate, NSWindowDelegate {
    lazy var canvas = Canvas(target: self)
    var web: WKWebView { canvas.web }
    private(set) var tools: ToolsPanel?
    var toolsOpen: Bool { tools?.embedded == true }
    var panel: QuickPanel!
    var big: NSWindow!
    var current: NSWindow?
    var popup: NSWindow?
    var pinned = false
    var modal = false
    var anchor = NSPoint.zero
    var switching = false
    var returnAfterFullscreen = false
    var loadingTimeout: DispatchWorkItem?
    var urlObservation: NSKeyValueObservation?

    static func main() {
        signal(SIGPIPE, SIG_IGN)
        let app = NSApplication.shared
        let chat = Chat()
        app.delegate = chat
        withExtendedLifetime(chat) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMenus()
        panel = QuickPanel(contentRect: .zero, styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: true)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        big = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1020, height: 760),
                       styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                       backing: .buffered, defer: true)
        big.minSize = NSSize(width: 440, height: 420)
        big.collectionBehavior = [.fullScreenPrimary]
        big.isMovableByWindowBackground = true
        big.center()
        big.setFrameAutosaveName("MiniWhaleWindow")
        for window in [panel!, big!] as [NSWindow] {
            window.title = "Mini Whale"
            window.acceptsMouseMovedEvents = true
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.isRestorable = false
            window.delegate = self
            window.titlebarSeparatorStyle = .none
        }
        web.navigationDelegate = self
        web.uiDelegate = self
        urlObservation = web.observe(\.url, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.locationChanged() }
        }
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .mouseMoved, .leftMouseDown]) { [weak self] event in
            guard let self, self.popup == nil, !self.modal, self.current === NSApp.keyWindow else { return event }
            if event.type == .leftMouseDown {
                if event.window === self.current, self.canvas.header.ocean.tap(event) { return nil }
                return event
            }
            if event.type == .mouseMoved {
                if event.window === self.current { self.canvas.header.ocean.track(event) }
                return event
            }
            if self.toolsOpen && event.keyCode == 53 {
                if !event.isARepeat { self.cancelOperation(nil) }
                return nil
            }
            if event.keyCode == 53, self.current === self.panel, !event.isARepeat {
                self.hide()
                return nil
            }
            if event.keyCode == 36, event.modifierFlags.intersection(.deviceIndependentFlagsMask) == [.command, .shift] {
                self.switchMode()
                return nil
            }
            return event
        }
        DispatchQueue.global(qos: .userInitiated).async {
            while let line = readLine() {
                DispatchQueue.main.async { self.command(line) }
            }
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
        #if TESTING
        Task { await self.checkPanel() }
        #else
        newChat()
        #endif
    }

    func report(_ event: ChatEvent) {
        try? FileHandle.standardOutput.write(contentsOf: Data([event.rawValue]))
    }

    func command(_ line: String) {
        if line.hasPrefix("power ") {
            if toolsOpen, let status = try? JSONDecoder().decode(PanelState.self, from: Data(line.dropFirst(6).utf8)) {
                tools?.update(status)
            }
            return
        }
        let parts = line.split(separator: " ")
        guard parts.count == 3, let x = Double(parts[1]), let y = Double(parts[2]) else { return }
        anchor = .init(x: x, y: y)
        if let popup { NSApp.activate(); popup.makeKeyAndOrderFront(nil); return }
        if modal { NSApp.activate(); return }
        switch parts[0] {
        case "hide": hide()
        case "tools":
            present(current ?? panel)
            showTools()
        case "toggle" where toolsOpen: closeTools(); present(current ?? panel)
        case "toggle" where current === panel: hide()
        case "panel": present(panel)
        case "window": present(big)
        default: closeTools(); present(current ?? panel)
        }
    }

    private func positionPanel() {
        let screen = NSScreen.screens.first { $0.frame.contains(anchor) } ?? NSScreen.main
        guard let screen else { return }
        let p = screen.frame.contains(anchor) ? anchor : .init(x: screen.visibleFrame.maxX, y: screen.visibleFrame.maxY)
        panel.setFrame(Rules.panel(visible: screen.visibleFrame, x: p.x, y: p.y), display: false)
    }

    private func present(_ next: NSWindow) {
        if current === big && next === panel && big.styleMask.contains(.fullScreen) {
            returnAfterFullscreen = true
            big.toggleFullScreen(nil)
            return
        }
        switching = true
        defer { switching = false }
        let expanded = next === big
        if !expanded { positionPanel() }
        if next.isMiniaturized { next.deminiaturize(nil) }
        if current !== next {
            current?.orderOut(nil)
            canvas.removeFromSuperview()
            current = next
            canvas.header.update(expanded: expanded, pinned: pinned)
            let root = next.contentView!
            canvas.frame = root.bounds
            canvas.autoresizingMask = [.width, .height]
            root.addSubview(canvas)
        }
        NSApp.unhideWithoutActivation()
        NSApp.activate(ignoringOtherApps: true)
        next.makeKeyAndOrderFront(nil)
        report(expanded ? .window : .panel)
        focus()
    }

    func focus() {
        guard !toolsOpen, let current, current.isKeyWindow, !web.isHidden else { return }
        current.makeFirstResponder(web)
        // Focus the question box only. Never read fields or submit on the user's behalf.
        web.evaluateJavaScript("""
            if (location.origin === 'https://chat.deepseek.com' &&
                (location.pathname === '/' || location.pathname.startsWith('/a/chat/')) &&
                document.activeElement === document.body) {
                document.querySelector('textarea:not([disabled])')?.focus({preventScroll:true})
            }
            """, completionHandler: nil)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        if notification.object as? NSWindow === current { focus() }
    }

    func windowDidResignKey(_ notification: Notification) {
        guard notification.object as? NSWindow === panel, !switching else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.current === self.panel, !self.panel.isKeyWindow,
                  self.popup == nil, !self.modal, !self.pinned else { return }
            self.hide()
        }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if sender === big { hide(); return false }
        return true
    }

    func windowWillClose(_ notification: Notification) {
        if notification.object as? NSWindow === popup {
            popup = nil
            current?.makeKeyAndOrderFront(nil)
        }
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        if returnAfterFullscreen {
            returnAfterFullscreen = false
            present(panel)
        }
    }

    @objc func hide() {
        if let popup { popup.close(); return }
        if modal { return }
        closeTools(refocus: false)
        let old = current
        current = nil
        old?.orderOut(nil)
        canvas.removeFromSuperview()
        report(.hidden)
        if NSApp.isActive { NSApp.hide(nil) }
    }

    @objc func switchMode() {
        guard popup == nil, !modal else { return }
        closeTools(refocus: false)
        present(current === big ? panel : big)
    }

    @objc func togglePin() {
        pinned.toggle()
        canvas.header.update(expanded: current === big, pinned: pinned)
    }

    @objc func newChat() {
        guard popup == nil, !modal else { return }
        closeTools(refocus: false)
        web.load(URLRequest(url: Rules.home))
    }

    @objc func reloadPage() {
        guard popup == nil, !modal else { return }
        closeTools(refocus: false)
        if let url = web.url, Rules.chat(url) { web.reload() } else { newChat() }
    }

    @objc func back() {
        if toolsOpen { closeTools(); return }
        if let popupWeb = popup?.contentView as? WKWebView {
            if popupWeb.canGoBack { popupWeb.goBack() }
        } else if web.canGoBack { web.goBack() }
    }

    @objc func quit() { report(.quit); NSApp.terminate(nil) }

    @objc func showTools() {
        guard current != nil, popup == nil, !modal else { return }
        if toolsOpen { closeTools(); return }
        let controls = tools ?? ToolsPanel()
        tools = controls
        controls.onClose = { [weak self] in self?.closeTools() }
        controls.onIcon = { [weak self] outline in self?.report(outline ? .outlineIcon : .blueIcon) }
        controls.onPower = { [weak self] phase in
            switch phase {
            case .off: self?.report(.startAwake)
            case .on: self?.report(.stopAwake)
            case .recovery: self?.report(.restoreSleep)
            default: break
            }
        }
        canvas.showControls(controls)
        report(.openTools)
    }

    func closeTools(refocus: Bool = true) {
        guard let tools, tools.embedded else { return }
        tools.unmount()
        canvas.hideControls()
        report(.closeTools)
        if refocus { focus() }
    }

    @objc func cancelOperation(_ sender: Any?) {
        if toolsOpen { closeTools() } else if current === panel { hide() }
    }

    @objc func closeFront() {
        if toolsOpen { closeTools() } else { hide() }
    }

    @objc func toggleOcean() { canvas.header.ocean.enabled.toggle() }

    @objc func more() {
        let menu = NSMenu()
        menu.autoenablesItems = false
        func add(_ name: String, _ key: String, _ action: Selector, _ icon: String) -> NSMenuItem {
            let item = menu.addItem(withTitle: name, action: action, keyEquivalent: key)
            item.target = self
            item.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
            return item
        }
        add("Back", "[", #selector(back), "chevron.left").isEnabled = web.canGoBack
        _ = add("Reload", "r", #selector(reloadPage), "arrow.clockwise")
        _ = add("New Chat", "n", #selector(newChat), "square.and.pencil")
        menu.addItem(.separator())
        let swim = add("Animate Whale", "", #selector(toggleOcean), "water.waves")
        swim.state = canvas.header.ocean.enabled ? .on : .off
        swim.isEnabled = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        menu.addItem(.separator())
        _ = add("Close", "w", #selector(closeFront), "xmark")
        _ = add("Quit Mini Whale", "q", #selector(quit), "xmark.circle")
        menu.popUp(positioning: nil, at: NSPoint(x: -120, y: 0), in: canvas.header.more)
    }

    private func installMenus() {
        let bar = NSMenu()
        let app = NSMenu(title: "Mini Whale")
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = app
        for (name, key, action) in [("New Chat","n",#selector(newChat)), ("Reload","r",#selector(reloadPage)),
                                    ("Back","[",#selector(back)), ("Close","w",#selector(closeFront)), ("Quit","q",#selector(quit))] {
            app.addItem(withTitle: name, action: action, keyEquivalent: key).target = self
        }
        let edit = NSMenu(title: "Edit")
        bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
        for (name, key, action) in [("Undo","z","undo:"),("Redo","Z","redo:"),("Cut","x","cut:"),("Copy","c","copy:"),("Paste","v","paste:"),("Select All","a","selectAll:")] {
            edit.addItem(withTitle: name, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        NSApp.mainMenu = bar
    }
}
