import AppKit
import WebKit

final class QuickPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class Header: NSVisualEffectView {
    let ocean = OceanView()
    let nameLabel = NSTextField(labelWithString: "Mini Whale")
    let controls = NSStackView()
    let line = NSBox()
    var expanded = false { didSet { needsLayout = true } }
    var pin: NSButton!
    var expand: NSButton!
    var more: NSButton!
    var compose: NSButton!
    var sliders: NSButton!

    init(target: Chat) {
        super.init(frame: .zero)
        material = .headerView
        blendingMode = .withinWindow
        state = .active
        nameLabel.font = NSFont.systemFont(ofSize: 15, weight: .semibold)
        nameLabel.sizeToFit()
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 2
        shadow.shadowOffset = .zero
        shadow.shadowColor = NSColor.windowBackgroundColor
        nameLabel.shadow = shadow
        controls.orientation = .horizontal
        controls.spacing = 5
        controls.alignment = .centerY
        func add(_ icon: String, _ label: String, _ action: Selector) -> NSButton {
            let symbol = NSImage(systemSymbolName: icon, accessibilityDescription: label)!
            let b = NSButton(image: symbol, target: target, action: action)
            b.bezelStyle = .accessoryBarAction
            b.isBordered = true
            b.showsBorderOnlyWhileMouseInside = true
            b.imagePosition = .imageOnly
            b.symbolConfiguration = .init(pointSize: 14, weight: .medium)
            b.contentTintColor = .secondaryLabelColor
            b.toolTip = label
            b.setAccessibilityLabel(label)
            controls.addArrangedSubview(b)
            b.widthAnchor.constraint(equalToConstant: 31).isActive = true
            b.heightAnchor.constraint(equalToConstant: 30).isActive = true
            return b
        }
        compose = add("square.and.pencil", "New Chat (⌘N)", #selector(Chat.newChat))
        pin = add("pin", "Keep Panel Open", #selector(Chat.togglePin))
        sliders = add("slider.horizontal.3", "Control Panel", #selector(Chat.showTools))
        more = add("ellipsis", "More Options", #selector(Chat.more))
        expand = add("arrow.up.left.and.arrow.down.right", "Open in Window (⇧⌘↩)", #selector(Chat.switchMode))
        line.boxType = .separator
        for view in [ocean, nameLabel, controls, line] as [NSView] { addSubview(view) }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        let x: CGFloat = expanded ? 88 : 17
        let width = controls.fittingSize.width
        let nameWidth = min(ceil(nameLabel.intrinsicContentSize.width) + 9, max(0, bounds.width - width - x - 88))
        nameLabel.frame = NSRect(x: x, y: round(bounds.midY - 8), width: nameWidth, height: 20)
        nameLabel.lineBreakMode = .byTruncatingMiddle
        controls.frame = .init(x: bounds.maxX - 12 - width, y: bounds.midY - 14, width: width, height: 32)
        ocean.frame = bounds
        ocean.setLane(after: expanded ? 77 : 0, before: controls.frame.minX, behind: nameLabel.frame)
        line.frame = .init(x: 0, y: 0, width: bounds.width, height: 1)
    }

    func update(expanded: Bool, pinned: Bool) {
        self.expanded = expanded
        pin.isHidden = expanded
        pin.contentTintColor = pinned ? .systemBlue : .secondaryLabelColor
        pin.image = NSImage(systemSymbolName: pinned ? "pin.fill" : "pin", accessibilityDescription: nil)
        pin.toolTip = pinned ? "Unpin Panel" : "Keep Panel Open"
        pin.setAccessibilityLabel(pin.toolTip)
        let label = expanded ? "Return to Menu Bar (⇧⌘↩)" : "Open in Window (⇧⌘↩)"
        expand.toolTip = label
        expand.setAccessibilityLabel(label)
        expand.image = NSImage(systemSymbolName: expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", accessibilityDescription: label)
        expand.contentTintColor = .controlAccentColor
        needsLayout = true
    }
}

// Keep the same window and web view alive while inspecting controls. Clicking
// the surrounding area returns to the draft without sending a click to the site.
final class ToolsBackdrop: NSView {
    var dismiss: (() -> Void)?
    override var acceptsFirstResponder: Bool { true }
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if subviews.first?.frame.contains(point) != true { dismiss?() }
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.22).setFill()
        dirtyRect.fill()
    }
    override func layout() {
        super.layout()
        guard let card = subviews.first else { return }
        let width = card.frame.width
        let x = bounds.width > 600 ? bounds.width - width - 16 : (bounds.width - width) / 2
        let y = bounds.height - card.frame.height - (bounds.width > 600 ? 16 : 24)
        card.setFrameOrigin(NSPoint(x: round(x), y: round(max(0, y))))
    }
}

final class Canvas: NSView {
    private var backdrop: ToolsBackdrop?

    func showControls(_ controls: ToolsPanel) {
        let overlay = ToolsBackdrop()
        backdrop = overlay
        overlay.dismiss = controls.onClose
        overlay.frame = overlayFrame
        addSubview(overlay)
        overlay.wantsLayer = true
        window?.makeFirstResponder(overlay)
        web.setAccessibilityHidden(true)
        controls.mount(in: overlay)
        header.sliders.contentTintColor = .controlAccentColor
        header.sliders.toolTip = "Return to Chat (Esc)"
        header.sliders.setAccessibilityLabel("Return to Chat")
    }

    func hideControls() {
        backdrop?.removeFromSuperview()
        backdrop = nil
        web.setAccessibilityHidden(false)
        header.sliders.contentTintColor = .secondaryLabelColor
        header.sliders.toolTip = "Control Panel"
        header.sliders.setAccessibilityLabel("Control Panel")
    }

    private var overlayFrame: NSRect {
        NSRect(x: 0, y: 0, width: bounds.width, height: min(bounds.height, max(410, bounds.height - 50)))
    }
    let header: Header
    #if TESTING
    let web: WKWebView = {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        return WKWebView(frame: .zero, configuration: config)
    }()
    #else
    let web = WKWebView(frame: .zero)
    #endif
    let cover = NSView()
    let message = NSTextField(wrappingLabelWithString: "")
    let retry: NSButton
    let spinner = NSProgressIndicator()
    let symbol = NSImageView(image: Whale.image(menu: false))

    init(target: Chat) {
        header = Header(target: target)
        retry = NSButton(title: "Try Again", target: target, action: #selector(Chat.reloadPage))
        super.init(frame: NSRect(x: 0, y: 0, width: 464, height: 658))
        web.allowsBackForwardNavigationGestures = true
        web.underPageBackgroundColor = .windowBackgroundColor
        symbol.imageScaling = .scaleProportionallyUpOrDown
        spinner.style = .spinning
        spinner.controlSize = .small
        message.alignment = .center
        message.font = .systemFont(ofSize: 13, weight: .medium)
        message.textColor = .secondaryLabelColor
        retry.bezelStyle = .rounded
        for subview in [web, cover, header] { addSubview(subview) }
        for subview in [symbol, message, retry, spinner] as [NSView] { cover.addSubview(subview) }
        status("Opening chat…")
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        let h: CGFloat = 50
        header.frame = NSRect(x: 0, y: bounds.height - h, width: bounds.width, height: h)
        web.frame = NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height - h)
        cover.frame = web.frame
        backdrop?.frame = overlayFrame
        let x = cover.bounds.midX, y = cover.bounds.midY
        symbol.frame = NSRect(x: x-27, y: y+20, width: 54, height: 45)
        message.frame = NSRect(x: x-155, y: y-64, width: 310, height: 64)
        retry.frame = NSRect(x: x-55, y: y-99, width: 110, height: 34)
        spinner.frame = NSRect(x: x-8, y: y-48, width: 16, height: 16)
    }

    func status(_ text: String? = nil, error: Bool = false) {
        cover.isHidden = text == nil
        web.isHidden = text != nil
        message.stringValue = text ?? ""
        retry.isHidden = !error
        spinner.isHidden = error || text == nil
        if spinner.isHidden { spinner.stopAnimation(nil) } else { spinner.startAnimation(nil) }
    }
}
