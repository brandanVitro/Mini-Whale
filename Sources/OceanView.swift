import AppKit
import QuartzCore

// Only the chat helper links this view. The menu bar launcher never owns a
// frame clock. A single transparent layer keeps the native controls separate.
final class OceanView: NSView {
    #if TESTING
    var sea = Sea(seed: 1847)
    var simCost = 0.0, drawCost = 0.0
    var ticks = 0, draws = 0
    func beginMeasurement() {
        simCost = 0
        drawCost = 0
        ticks = 0
        draws = 0
    }
    #else
    private var sea = Sea()
    #endif
    private var clock: CADisplayLink?
    private var title = CGRect.zero
    private var lastFrame = 0.0
    private var frequency = 0
    private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    private var highlights = [CGRect]()
    private var buckets = Array(repeating: [CGRect](), count: 9)
    private var still: Bool { !enabled || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    var enabled = !UserDefaults.standard.bool(forKey: "PauseOcean") {
        didSet {
            UserDefaults.standard.set(!enabled, forKey: "PauseOcean")
            motionChanged()
        }
    }
    var running: Bool { clock != nil }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        setAccessibilityElement(false)
        NotificationCenter.default.addObserver(self, selector: #selector(powerChanged),
            name: .NSProcessInfoPowerStateDidChange, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(motionChanged),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewWillMove(toWindow next: NSWindow?) {
        stop()
        if let window { NotificationCenter.default.removeObserver(self, name: nil, object: window) }
        super.viewWillMove(toWindow: next)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        for note in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
                     NSWindow.didChangeOcclusionStateNotification, NSWindow.didDeminiaturizeNotification,
                     NSWindow.didMiniaturizeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(syncClock), name: note, object: window)
        }
        motionChanged()
    }

    func track(_ event: NSEvent) {
        guard running else { return }
        let p = convert(event.locationInWindow, from: nil)
        if bounds.contains(p) { sea.point(x: p.x, y: p.y) } else if sea.following { sea.leave() }
    }
    func tap(_ event: NSEvent) -> Bool {
        guard running, event.modifierFlags.intersection([.control,.command,.option]).isEmpty else { return false }
        let p = convert(event.locationInWindow, from: nil)
        return bounds.contains(p) && sea.click(x:p.x, y:p.y)
    }

    override var mouseDownCanMoveWindow: Bool { true }

    func setLane(after start: CGFloat, before button: CGFloat, behind label: CGRect) {
        title = label
        let wasReady = sea.hasRoom
        sea.resize(width: bounds.width, from: start, to: button)
        if wasReady != sea.hasRoom { motionChanged() }
        needsDisplay = true
    }

    @objc private func motionChanged() {
        sea.open(still: still)
        needsDisplay = true
        syncClock()
    }

    private func stop() {
        clock?.invalidate()
        clock = nil
        frequency = 0
        lastFrame = 0
        sea.leave()
    }

    @objc private func syncClock() {
        guard let window, window.isKeyWindow, window.occlusionState.contains(.visible),
              !window.isMiniaturized, sea.hasRoom, !still else { stop(); return }
        guard clock == nil else { return }
        let link = displayLink(target: self, selector: #selector(frameTick(_:)))
        clock = link
        tune()
        link.add(to: .main, forMode: .common)
    }

    @objc private func powerChanged() {
        lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        if running { tune() }
    }

    private func tune() {
        let active = sea.stroke != .glide || sea.following || !sea.spray.isEmpty
        let hz = lowPower ? 15 : (active ? 30 : 20)
        guard hz != frequency else { return }
        frequency = hz
        clock?.preferredFrameRateRange = CAFrameRateRange(minimum: 12, maximum: Float(hz), preferred: Float(hz))
    }

    @objc private func frameTick(_ link: CADisplayLink) {
        #if TESTING
        let start = CACurrentMediaTime()
        defer { ticks += 1; simCost += CACurrentMediaTime() - start }
        #endif
        let t = link.targetTimestamp
        let dt = lastFrame > 0 ? t - lastFrame : link.duration
        lastFrame = t
        sea.advance(dt)
        tune()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext, sea.hasRoom else { return }
        #if TESTING
        let start = CACurrentMediaTime()
        defer { draws += 1; drawCost += CACurrentMediaTime() - start }
        #endif
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua,.aqua]) == .darkAqua
        let depth = sea.submerged
        if sea.visible {
            c.saveGState()
            c.clip(to: bounds)
            c.translateBy(x: sea.x, y: sea.y)
            c.scaleBy(x: -sea.direction, y: 1)
            c.rotate(by: -sea.angle)
            let scale = 1 - depth*0.29
            c.scaleBy(x: scale, y: scale)
            let dx = max(0, title.minX-sea.x, sea.x-title.maxX)
            let dy = max(0, title.minY-sea.y, sea.y-title.maxY)
            let behindTitle = max(0, 1 - dx/25) * max(0, 1 - dy/12)
            let toButtons = min(sea.x-sea.left, sea.right-sea.x)
            let belowControls = min(1, max(0, (22-toButtons)/30))
            let attenuation = max(behindTitle*0.58, belowControls*0.55)
            c.setAlpha((1-depth*depth) * (1-attenuation))
            Whale.drawSymbol(in: NSRect(x:-17, y:-12.5, width:37, height:22.5), dark:dark,
                             pose: Whale.Pose(phase:sea.beat, arch:sea.arch, roll:sea.roll))
            c.restoreGState()
        }
        drawWater(c, dark: dark)
    }

    private func drawWater(_ c: CGContext, dark: Bool) {
        // Build a few batches of tiles by brightness, with brighter faces at
        // the water line and a quieter continuation underneath the buttons.
        for i in buckets.indices { buckets[i].removeAll(keepingCapacity: true) }
        highlights.removeAll(keepingCapacity: true)
        let t = sea.time
        for (i,column) in sea.water.enumerated() {
            let x = CGFloat(i)*Sea.spacing
            let swell = sin(x*0.055 - t*2.2) + 0.57*sin(x*0.109 + t*1.8) + 0.45*cos(x*0.028 - t)
            let y = Sea.surface + 1.65*swell + column.height
            let edge = min(1, max(0.46, min(x-sea.left+45, sea.right+45-x)/54))
            let crest = min(1, abs(column.speed)*0.019 + column.foam)
            let shimmer = 0.49*sin(x*1.32+t*2.5)
            let light = (4.15 + shimmer + 0.96*swell + 4.5*crest) * edge
            let dx = 0.37*sin(x*0.08 - t*1.6)
            for row in 0..<7 {
                let level = y - Double(row)*Sea.spacing
                if level < 1 { break }
                let size = row == 0 ? 2.1 + 0.52*crest : 1.95
                let intensity = Int(light - Double(row)*0.77 + (row == 0 ? 0.6 : 0))
                if intensity < 0 { break }
                let tile = CGRect(x:x+dx-size/2,y:level-size/2,width:size,height:size)
                buckets[min(8,intensity)].append(tile)
                if row == 0 && intensity > 3 {
                    highlights.append(CGRect(x:tile.minX, y:tile.maxY-0.6, width:size, height:0.6))
                }
            }
        }
        for drop in sea.spray {
            let size = drop.size
            let light = min(8,Int(size*2.6 + 1))
            let tile = CGRect(x:drop.x-size/2,y:drop.y-size/2,width:size,height:size)
            buckets[light].append(tile)
            highlights.append(CGRect(x:tile.minX, y:tile.maxY-0.65, width:size, height:0.65))
        }
        for i in buckets.indices where !buckets[i].isEmpty {
            c.setFillColor(gray: dark ? 0.95 : 0.07, alpha: (0.052 + Double(i*i)*0.0088) * (dark ? 1 : 0.90))
            c.fill(buckets[i])
        }
        c.setFillColor(gray: dark ? 1 : 0, alpha: dark ? 0.22 : 0.14)
        c.fill(highlights)
    }
}
