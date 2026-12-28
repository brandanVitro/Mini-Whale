import AppKit
import ServiceManagement

@main
@MainActor
final class Launcher: NSObject, NSApplicationDelegate {
    private var item: NSStatusItem!
    private var outline = UserDefaults.standard.bool(forKey: "OutlineIcon")
    private let awake = Awake()
    private var tools: ToolsPanel?
    private var session: Process?
    private var input: FileHandle?
    private var output: FileHandle?
    private var releaseWork: DispatchWorkItem?
    private var visibleChat: ChatEvent?
    private var inlineTools = false
    private var standaloneTools = false
    private var lastPhase: PanelState.Phase?

    static func main() {
        signal(SIGPIPE, SIG_IGN)
        let app = NSApplication.shared
        let launcher = Launcher()
        app.delegate = launcher
        withExtendedLifetime(launcher) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A renamed app can still have its old URL in Login Items. Only
        // refresh an already enabled entry during an explicit upgrade.
        if CommandLine.arguments.contains("--refresh-login") {
            let service = SMAppService.mainApp
            if service.status == .enabled {
                do {
                    try service.unregister()
                    try service.register()
                } catch {
                    NSLog("Could not refresh Open at Login: %@", error.localizedDescription)
                }
            }
        }
        item = NSStatusBar.system.statusItem(withLength: 18)
        item.autosaveName = "MiniWhale"
        guard let button = item.button else { return }
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleNone
        button.image = Whale.menuImage(outline: outline)
        button.setAccessibilityLabel("Mini Whale")
        awake.changed = { [weak self] in self?.powerChanged() }
        powerChanged()
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        #if TESTING
        if CommandLine.arguments.contains("--test-tools") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                precondition(button.title.isEmpty && button.bounds.width == 18)
                let bitmap = button.bitmapImageRepForCachingDisplay(in: button.bounds)!
                button.cacheDisplay(in: button.bounds, to: bitmap)
                let dir = Bundle.main.bundleURL.deletingLastPathComponent()
                try! bitmap.representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent("status.png"))
                self.showTools()
                Task {
                    try? await Task.sleep(for: .milliseconds(450))
                    for _ in 0..<65 where self.tools?.testPending == true {
                        try? await Task.sleep(for: .milliseconds(100))
                    }
                    guard self.tools?.renderTest() == true else {
                        self.debug("FAIL standalone controls. Visible \(self.standaloneTools), launcher active \(NSApp.isActive)")
                        self.quit()
                        return
                    }
                    precondition(self.session == nil, "Control Panel loaded WebKit")
                    self.tools?.testIcon(true)
                    precondition(self.outline && button.image?.isTemplate == true && button.bounds.width == 18)
                    let mono = button.bitmapImageRepForCachingDisplay(in: button.bounds)!
                    button.cacheDisplay(in: button.bounds, to: mono)
                    try! mono.representation(using:.png, properties:[:])!.write(to:dir.appendingPathComponent("outline.png"))
                    precondition(UserDefaults.standard.bool(forKey:"OutlineIcon"))
                    self.tools?.testIcon(false)
                    precondition(!self.outline && button.image?.isTemplate == false)
                    self.debug("Standalone controls and outline switch worked without starting the chat helper")
                    self.tools?.testCloseButton()
                }
            }
        }
        #endif
        if CommandLine.arguments.contains("--show") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { self.send("show") }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        send("show")
        return false
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .leftMouseDown && event?.modifierFlags.contains(.option) == true {
            showTools()
        } else if event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true {
            let menu = NSMenu()
            func add(_ title: String, _ action: Selector, _ icon: String) {
                let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
                entry.target = self
                entry.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
            }
            add("Control Panel…", #selector(showTools), "slider.horizontal.3")
            menu.addItem(.separator())
            add("Quick Chat", #selector(quick), "menubar.rectangle")
            add("Open in Window", #selector(window), "macwindow")
            menu.addItem(.separator())
            add("Open at Login", #selector(login), "power")
            menu.items.last?.state = SMAppService.mainApp.status == .enabled ? .on : .off
            if session != nil { add("Close Chat and Free Memory", #selector(releaseSession), "memorychip") }
            menu.addItem(.separator())
            add("Quit Mini Whale", #selector(quit), "xmark.circle")
            item.menu = menu
            item.button?.performClick(nil)
            item.menu = nil
        } else {
            if standaloneTools {
                tools?.dismissPanel()
            } else {
                send(visibleChat == .panel && !inlineTools ? "hide" : "toggle")
            }
        }
    }

    private func setOutline(_ value: Bool) {
        outline = value
        UserDefaults.standard.set(value, forKey: "OutlineIcon")
        item.button?.image = Whale.menuImage(outline: value)
        powerChanged()
    }

    private func powerChanged() {
        guard standaloneTools || inlineTools || lastPhase != awake.phase else { return }
        var state = awake.snapshot
        state.outline = outline
        if standaloneTools { tools?.update(state) }
        if inlineTools, let data = try? JSONEncoder().encode(state) {
            try? input?.write(contentsOf: Data("power ".utf8) + data + Data([10]))
        }
        guard lastPhase != awake.phase else { return }
        lastPhase = awake.phase
        let description: String
        switch awake.phase {
        case .on: description = "Mini Whale · Keep Awake on"
        case .recovery: description = "Mini Whale · Check sleep settings"
        case .starting: description = "Mini Whale · Waiting for approval"
        case .repairing, .stopping: description = "Mini Whale · Restoring sleep"
        case .off: description = "Mini Whale"
        }
        item.button?.toolTip = description + "  ·  Option-click for Control Panel"
        item.button?.setAccessibilityLabel(description)
    }

    @objc private func showTools() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let button = self.item.button else { return }
            if self.visibleChat != nil {
                self.send("tools")
                return
            }
            if self.tools == nil {
                let controls = ToolsPanel()
                controls.onVisibility = { [weak self] shown in
                    guard let self else { return }
                    self.standaloneTools = shown
                    self.awake.setVisible(shown || self.inlineTools)
                    if shown {
                        self.releaseWork?.cancel()
                        self.powerChanged()
                    } else { self.scheduleRelease() }
                }
                controls.onIcon = { [weak self] in self?.setOutline($0) }
                controls.onPower = { [weak self] phase in
                    guard let self, self.awake.phase == phase else { return }
                    self.awake.toggle()
                }
                controls.onClose = { [weak self] in self?.send("show") }
                self.tools = controls
            }
            self.tools?.show(from: button)
        }
    }

    @objc private func quick() { send("panel") }
    @objc private func window() { send("window") }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func login() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() }
            else if service.status != .requiresApproval { try service.register() }
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch { NSAlert(error: error).runModal() }
    }

    private func send(_ action: String) {
        releaseWork?.cancel()
        do {
            if session?.isRunning != true { try start() }
            let frame = item.button?.window?.frame ?? .zero
            let mouse = NSEvent.mouseLocation
            let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
            let top = screen?.frame.maxY ?? 0
            let onBar = NSApp.currentEvent?.type == .leftMouseDown && mouse.y > top - NSStatusBar.system.thickness - 20
            let usable = !frame.isEmpty && (screen?.frame.intersects(frame) == true) && frame.maxY >= top - 12
            let x = usable ? frame.midX : (onBar ? mouse.x : (screen?.visibleFrame.maxX ?? 0))
            let y = usable ? frame.minY : top - NSStatusBar.system.thickness
            let message = "\(action) \(x) \(y)\n"
            try input?.write(contentsOf: Data(message.utf8))
        } catch {
            releaseSession()
            NSAlert(error: error).runModal()
        }
    }

    // Only fixed UI actions, window placement and power status travel over these pipes.
    private func start() throws {
        let child = Process(), commands = Pipe(), events = Pipe()
        child.executableURL = Bundle.main.bundleURL.appendingPathComponent(
            "Contents/Helpers/MiniChat.app/Contents/MacOS/MiniChat")
        #if TESTING
        if CommandLine.arguments.contains("--preview") { child.arguments = ["--preview"] }
        #endif
        child.standardInput = commands
        child.standardOutput = events
        child.terminationHandler = { [weak self] task in
            DispatchQueue.main.async {
                if self?.session === task { self?.releaseSession() }
            }
        }
        try child.run()
        session = child
        input = commands.fileHandleForWriting
        output = events.fileHandleForReading
        output?.readabilityHandler = { [weak self, weak child] file in
            let data = file.availableData
            if data.isEmpty { file.readabilityHandler = nil; return }
            DispatchQueue.main.async {
                guard let self, let child, self.session === child else { return }
                for byte in data { self.receive(byte) }
            }
        }
    }

    #if TESTING
    private func debug(_ message: String) {
        let url = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("launcher.log")
        let previous = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (previous + "\(Date()) \(message)\n").write(to: url, atomically: true, encoding: .utf8)
    }
    #endif

    private func receive(_ byte: UInt8) {
        #if TESTING
        debug("Event \(byte)")
        #endif
        guard let event = ChatEvent(rawValue: byte) else { return }
        switch event {
        case .openTools:
            inlineTools = true
            awake.setVisible(true)
            powerChanged()
        case .closeTools:
            inlineTools = false
            awake.setVisible(standaloneTools)
        case .blueIcon, .outlineIcon:
            guard inlineTools, visibleChat != nil else { return }
            setOutline(event == .outlineIcon)
        case .startAwake, .stopAwake, .restoreSleep:
            guard inlineTools, visibleChat != nil else { return }
            switch (event, awake.phase) {
            case (.startAwake, .off), (.stopAwake, .on), (.restoreSleep, .recovery): awake.toggle()
            default: powerChanged()
            }
        case .panel, .window:
            releaseWork?.cancel()
            releaseWork = nil
            visibleChat = event
        case .hidden:
            visibleChat = nil
            inlineTools = false
            awake.setVisible(standaloneTools)
            scheduleRelease()
        case .quit: quit()
        #if TESTING
        case .passed:
            debug("Navigation passed, status item width \(item.button?.window?.frame.width ?? 0)")
            quit()
        #endif
        }
    }

    private func scheduleRelease() {
        releaseWork?.cancel()
        guard session != nil, visibleChat == nil, !standaloneTools else { return }
        let work = DispatchWorkItem { [weak self] in self?.releaseSession() }
        releaseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 45, execute: work)
    }

    @objc private func releaseSession() {
        #if TESTING
        debug("Releasing")
        #endif
        releaseWork?.cancel()
        releaseWork = nil
        visibleChat = nil
        inlineTools = false
        awake.setVisible(standaloneTools)
        output?.readabilityHandler = nil
        output = nil
        try? input?.close()   // EOF shuts down the helper, even if the launcher crashes.
        input = nil
        session = nil
    }
    func applicationWillTerminate(_ notification: Notification) { releaseSession(); awake.shutdown() }
}
