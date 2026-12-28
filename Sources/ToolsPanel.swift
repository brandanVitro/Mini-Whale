import AppKit

private final class ControlsBackground: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        (dark ? NSColor(white: 0.12, alpha: 1) : NSColor(srgbRed: 0.93, green: 0.94, blue: 0.96, alpha: 1)).setFill()
        dirtyRect.fill()
    }
}

@MainActor
final class ChargeBar: NSView {
    var percent: Int? { didSet { needsDisplay = true } }
    var target: Int? { didSet { needsDisplay = true } }
    override func draw(_ dirtyRect: NSRect) {
        func fill(_ rect: NSRect, _ color: NSColor) {
            color.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 3, yRadius: 3).fill()
        }
        let bar = bounds.insetBy(dx: 0, dy: 3)
        fill(bar, .quaternaryLabelColor)
        if let percent, percent > 0 {
            var charge = bar
            charge.size.width *= CGFloat(percent) / 100
            fill(charge, percent > Battery.reserve ? .systemGreen : .systemOrange)
        }
        guard let target, target < 100 else { return }
        let marker = bar.width * CGFloat(target) / 100
        fill(NSRect(x: marker - 2, y: 0, width: 4, height: bounds.height), .windowBackgroundColor)
        fill(NSRect(x: marker - 1, y: 0, width: 2, height: bounds.height), .systemBlue)
    }
}

@MainActor
final class ToolsPanel: NSViewController, NSPopoverDelegate {
    private var awake: PanelState = .empty
    var onClose: (() -> Void)?
    var onIcon: ((Bool) -> Void)?
    var onPower: ((PanelState.Phase) -> Void)?
    var onVisibility: ((Bool) -> Void)?
    private(set) var embedded = false
    var isShown: Bool { embedded || popover.isShown }
    private let close = NSButton()
    private let popover = NSPopover()
    private let style = NSSegmentedControl(labels: ["Blue", "Outline"], trackingMode: .selectOne,
                                           target: nil, action: nil)
    private let power = NSSwitch()
    private let state = NSTextField(labelWithString: "")
    private let charge = NSTextField(labelWithString: "")
    private let source = NSTextField(labelWithString: "")
    private let bar = ChargeBar()
    private let repair = NSButton(title: "Restore Sleep…", target: nil, action: nil)
    private let icon = NSImageView()
    private let limits = NSSegmentedControl(labels: ChargeLimit.supported.map { "\($0)%" },
                                             trackingMode: .selectOne, target: nil, action: nil)
    private let limitNote = NSTextField(wrappingLabelWithString: "")
    private let settings = NSButton()
    private var current: ChargeLimit?
    private var pending = false
    private let hint = NSTextField(wrappingLabelWithString: "")

    init() {
        super.init(nibName: nil, bundle: nil)
        popover.behavior = .transient
        popover.delegate = self
        popover.animates = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        view = ControlsBackground(frame: NSRect(x: 0, y: 0, width: 360, height: 400))
        func label(_ title: String, _ rect: NSRect, _ size: CGFloat, _ weight: NSFont.Weight,
                   _ color: NSColor = .labelColor, using custom: NSTextField? = nil) {
            let field = custom ?? NSTextField(labelWithString: "")
            field.stringValue = title
            field.font = .systemFont(ofSize: size, weight: weight)
            field.textColor = color
            field.frame = rect
            view.addSubview(field)
        }
        label("Control Panel", NSRect(x: 20, y: 355, width: 215, height: 26), 19, .bold)
        close.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Close Control Panel")
        close.imagePosition = .imageOnly
        close.target = self
        close.action = #selector(dismissPanel)
        close.toolTip = "Close Control Panel (Esc)"
        close.frame = NSRect(x: 314, y: 356, width: 27, height: 27)
        close.isBordered = false
        close.focusRingType = .none
        close.symbolConfiguration = .init(pointSize: 17, weight: .medium)
        close.contentTintColor = .secondaryLabelColor
        view.addSubview(close)

        func card(_ y: CGFloat, _ height: CGFloat) {
            let card = NSBox(frame: NSRect(x: 15, y: y, width: 330, height: height))
            card.boxType = .custom
            card.cornerRadius = 16
            card.borderWidth = 1
            card.borderColor = .labelColor.withAlphaComponent(0.09)
            card.fillColor = NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? NSColor(white: 0.2, alpha: 0.95) : NSColor(white: 1, alpha: 0.92)
            }
            view.addSubview(card)
        }
        card(186, 158)
        let batteryIcon = NSImageView(frame: NSRect(x: 30, y: 300, width: 34, height: 36))
        batteryIcon.image = NSImage(systemSymbolName: "battery.75percent", accessibilityDescription: nil)
        batteryIcon.symbolConfiguration = .init(pointSize: 21, weight: .medium)
        batteryIcon.contentTintColor = .systemGreen
        view.addSubview(batteryIcon)
        label("Charge Limit", NSRect(x: 73, y: 315, width: 185, height: 20), 15, .semibold)
        label("", NSRect(x: 73, y: 298, width: 185, height: 17), 12, .regular, .secondaryLabelColor, using: source)
        label("", NSRect(x: 255, y: 300, width: 74, height: 30), 23, .semibold, using: charge)
        charge.alignment = .right
        charge.font = .monospacedDigitSystemFont(ofSize: 23, weight: .semibold)
        charge.toolTip = "Current battery charge"
        bar.frame = NSRect(x: 32, y: 280, width: 296, height: 14)
        view.addSubview(bar)
        limits.frame = NSRect(x: 28, y: 241, width: 304, height: 34)
        limits.segmentStyle = .rounded
        limits.segmentDistribution = .fillEqually
        limits.selectedSegment = -1
        limits.isEnabled = false
        limits.setAccessibilityLabel("Maximum battery charge")
        limits.target = self
        limits.action = #selector(selectLimit)
        view.addSubview(limits)
        label("Reading charge limit…", NSRect(x: 31, y: 195, width: 262, height: 38), 12, .regular,
              .secondaryLabelColor, using: limitNote)
        settings.frame = NSRect(x: 298, y: 199, width: 30, height: 30)
        settings.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Battery Settings")
        settings.imagePosition = .imageOnly
        settings.isBordered = false
        settings.contentTintColor = .secondaryLabelColor
        settings.toolTip = "Open Battery Settings"
        settings.target = self
        settings.action = #selector(openSettings)
        view.addSubview(settings)

        card(74, 102)
        icon.frame = NSRect(x: 30, y: 132, width: 34, height: 36)
        icon.symbolConfiguration = .init(pointSize: 21, weight: .medium)
        view.addSubview(icon)
        label("Keep Awake", NSRect(x: 73, y: 149, width: 170, height: 20), 15, .semibold)
        label("", NSRect(x: 73, y: 131, width: 208, height: 17), 12, .regular, .secondaryLabelColor, using: state)
        power.frame = NSRect(x: 277, y: 137, width: 48, height: 26)
        power.setAccessibilityLabel("Keep Awake with lid closed")
        power.target = self
        power.action = #selector(toggleAwake)
        view.addSubview(power)
        repair.frame = NSRect(x: 198, y: 137, width: 130, height: 28)
        repair.target = self
        repair.action = #selector(toggleAwake)
        view.addSubview(repair)
        let rule = NSBox()
        rule.boxType = .separator
        rule.frame = NSRect(x: 31, y: 124, width: 298, height: 1)
        view.addSubview(rule)
        label("", NSRect(x: 30, y: 80, width: 298, height: 38), 12, .regular, .secondaryLabelColor, using: hint)
        card(15, 49)
        label("Menu Bar Icon", NSRect(x: 30, y: 28, width: 132, height: 22), 14, .semibold)
        style.frame = NSRect(x: 164, y: 23, width: 166, height: 34)
        style.segmentStyle = .rounded
        style.segmentDistribution = .fillEqually
        style.setAccessibilityLabel("Menu bar icon")
        style.toolTip = "Outline follows the menu bar appearance"
        style.target = self
        style.action = #selector(selectStyle)
        view.addSubview(style)
        update()
    }

    @objc private func selectStyle() { onIcon?(style.selectedSegment == 1) }

    func update(_ snapshot: PanelState) {
        awake = snapshot
        update()
    }

    private func update() {
        guard isViewLoaded else { return }
        style.selectedSegment = awake.outline ? 1 : 0
        let phase = awake.phase
        var description: String
        switch phase {
        case .off: description = "Off"
        case .starting: description = "Waiting for permission…"
        case .on: description = "On · Sleep at 15%"
        case .stopping: description = "Restoring sleep…"
        case .recovery: description = "Check sleep"
        case .repairing: description = "Restoring sleep…"
        }
        if phase == .off {
            if awake.battery == nil { description = "Battery unavailable" }
            else if awake.battery?.safeToStart == false { description = "Charge above 15%" }
            else { description = "Off · Auto-sleep at 15%" }
        }
        state.stringValue = description
        power.state = phase == .on || phase == .starting ? .on : .off
        power.isEnabled = phase == .on || (phase == .off && awake.battery?.safeToStart == true)
        power.isHidden = phase == .recovery
        repair.isHidden = !power.isHidden
        let active = phase == .on
        icon.image = NSImage(systemSymbolName: active ? "cup.and.saucer.fill" : "cup.and.saucer", accessibilityDescription: nil)
        icon.contentTintColor = active ? .systemGreen : .systemBlue
        state.textColor = active ? .systemGreen : .secondaryLabelColor
        bar.percent = awake.battery?.percent
        source.stringValue = awake.battery.map { battery in
            if battery.charging { return "Charging · Power adapter" }
            if !battery.pluggedIn { return "On battery" }
            if battery.percent == 100 { return "Fully charged" }
            if current?.mode == 1, let target = current?.limit, abs(target - battery.percent) <= 2 {
                return "At limit · Power adapter"
            }
            return "Plugged in · Not charging"
        } ?? "Battery unavailable"
        charge.stringValue = awake.battery.map { "\($0.percent)%" } ?? "—"
        hint.stringValue = awake.message ?? (active
            ? "Keep your Mac ventilated. Turn this off before putting it in a bag."
            : "Keep your Mac awake with the lid closed. Requires administrator approval.")
        hint.textColor = awake.message == nil ? .secondaryLabelColor : .labelColor
    }

    @objc private func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") else { return }
        if embedded { dismissPanel() } else { popover.close() }
        NSWorkspace.shared.open(url)
    }

    @objc private func selectLimit() {
        let index = limits.selectedSegment
        guard !pending, ChargeLimit.supported.indices.contains(index) else { return }
        let target = ChargeLimit.supported[index]
        guard let current, current.values.contains(target) else { return }
        if current.limit == target && current.mode == 1 { return }
        refreshLimit(target)
    }

    private func refreshLimit(_ target: Int? = nil) {
        guard !pending else { return }
        pending = true
        limits.isEnabled = false
        limitNote.stringValue = target.map { "Setting limit to \($0)%…" } ?? "Reading charge limit…"
        ChargeLimit.request(target) { [weak self] result in
            guard let self else { return }
            if target != nil && result == nil {
                ChargeLimit.request(nil) { [weak self] readback in
                    self?.displayLimit(readback, failed: true)
                }
            } else {
                self.displayLimit(result, failed: false)
            }
        }
    }

    private func displayLimit(_ result: ChargeLimit?, failed: Bool) {
        pending = false
        current = result
        update()
        for (index, value) in ChargeLimit.supported.enumerated() {
            limits.setEnabled(result?.values.contains(value) == true, forSegment: index)
        }
        limits.selectedSegment = result.flatMap { ChargeLimit.supported.firstIndex(of: $0.limit) } ?? -1
        limits.isEnabled = result != nil
        bar.target = result?.mode == 1 ? result?.limit : nil
        limitNote.stringValue = failed ? "Couldn’t confirm the change. Check Battery Settings." :
            (result?.description ?? "Limit unavailable. Open Battery Settings with the gear.")
    }

    #if TESTING
    func renderTest(_ name: String = "tools") -> Bool {
        guard isShown, view.window != nil, !pending,
              power.isHidden || power.state == (awake.phase == .on ? .on : .off) else { return false }
        if let current, !limits.isEnabled || !ChargeLimit.supported.indices.contains(limits.selectedSegment)
            || ChargeLimit.supported[limits.selectedSegment] != current.limit { return false }
        view.wantsLayer = true
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: bitmap)
        #if CHAT_HELPER
        let dir = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        #else
        let dir = Bundle.main.bundleURL.deletingLastPathComponent()
        #endif
        let file = dir.appendingPathComponent(name + ".png")
        try! bitmap.representation(using: .png, properties: [:])!.write(to: file)
        return true
    }
    #endif
    @objc private func toggleAwake() { onPower?(awake.phase) }

    @objc func dismissPanel() {
        if !embedded { popover.close() }
        onClose?()
    }

    func show(from button: NSStatusBarButton) {
        if popover.isShown { dismissPanel(); return }
        popover.contentViewController = self
        onVisibility?(true)
        refreshLimit()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    func mount(in parent: NSView) {
        embedded = true
        view.wantsLayer = true
        view.layer?.cornerRadius = 20
        view.layer?.borderWidth = 1
        view.layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.12).cgColor
        view.layer?.cornerCurve = .continuous
        view.layer?.masksToBounds = true
        parent.addSubview(view)
        parent.needsLayout = true
        refreshLimit()
    }

    func unmount() {
        embedded = false
        view.removeFromSuperview()
    }

    func popoverDidClose(_ notification: Notification) { onVisibility?(false) }

    #if TESTING
    var statusForTest: PanelState { awake }
    var testPending: Bool { pending }
    func testIcon(_ outline: Bool) {
        style.selectedSegment = outline ? 1 : 0
        style.sendAction(style.action, to: style.target)
    }
    func testCloseButton() { close.performClick(nil) }
    #endif
}
