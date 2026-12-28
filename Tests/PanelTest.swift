import AppKit
import WebKit
import ImageIO

// Only linked into the test bundle. Use an offline draft in a nonpersistent
// store so running the suite never signs in or sends a question.
extension Chat {
    func checkPanel() async {
        let directory = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        func log(_ s: String) {
            let url = directory.appendingPathComponent("check.log")
            let previous = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            try! (previous + s + "\n").write(to: url, atomically: true, encoding: .utf8)
        }
        func render(_ view: NSView, _ key: String) {
            view.layoutSubtreeIfNeeded()
            let bmp = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bmp)
            try! bmp.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(key + ".png"))
        }
        func settle(_ ms: Int = 180) async {
            try? await Task.sleep(for: .milliseconds(ms))
        }
        func require(_ condition: Bool, _ label: String) {
            guard condition else {
                log("FAIL " + label)
                report(.quit)
                exit(1)
            }
            log("PASS " + label)
        }
        let first = web
        web.loadHTMLString("<textarea>Draft question</textarea><p>Sample reply</p>", baseURL: Rules.home)
        for _ in 0..<50 {
            if current != nil && !web.isLoading && !web.isHidden { break }
            await settle(100)
        }
        await settle(350)
        for _ in 0..<15 where !panel.isKeyWindow { await settle(100) }
        require(current === panel && panel.isVisible, "panel visible")
        let js = """
            let editor = document.querySelector('textarea')
            editor.focus()
            editor.setSelectionRange(2, 8)
            window.draftTracker = 42
            """
        _ = try? await web.evaluateJavaScript(js)
        for large in [false, true] {
            let name = large ? "window" : "panel"
            let expected: NSWindow = large ? big : panel
            if large { switchMode(); await settle(350) }
            expected.appearance = NSAppearance(named: large ? .aqua : .darkAqua)
            await settle()
            render(canvas.header, name + "-header")
            let ocean = canvas.header.ocean
            require(canvas.header.nameLabel.stringValue == "Mini Whale", name + " title")
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && ocean.enabled {
                let time = ocean.sea.time
                await settle()
                require(ocean.running && ocean.sea.time > time, name + " animation advances")
                let location = ocean.convert(NSPoint(x:ocean.sea.left+9, y:26), to:nil)
                let move = NSEvent.mouseEvent(with:.mouseMoved, location:location, modifierFlags:[], timestamp:0,
                    windowNumber:expected.windowNumber, context:nil, eventNumber:0, clickCount:0, pressure:0)!
                NSApp.sendEvent(move)
                require(ocean.sea.following, name + " mouse follows inside toolbar")
                let outside = NSEvent.mouseEvent(with:.mouseMoved, location:.init(x:160,y:100), modifierFlags:[], timestamp:0,
                    windowNumber:expected.windowNumber, context:nil, eventNumber:0, clickCount:0, pressure:0)!
                NSApp.sendEvent(outside)
                require(!ocean.sea.following, name + " mouse ignored over chat")
                let overButton = ocean.convert(NSPoint(x:ocean.sea.right+12, y:25), to:nil)
                let buttonMove = NSEvent.mouseEvent(with:.mouseMoved, location:overButton, modifierFlags:[], timestamp:0,
                    windowNumber:expected.windowNumber, context:nil, eventNumber:0, clickCount:0, pressure:0)!
                NSApp.sendEvent(buttonMove)
                require(!ocean.sea.following, name + " no chasing behind controls")
                let click = NSEvent.mouseEvent(with:.leftMouseDown, location:overButton, modifierFlags:[], timestamp:0,
                    windowNumber:expected.windowNumber, context:nil, eventNumber:1, clickCount:1, pressure:1)!
                require(!ocean.tap(click), name + " button click passes through")
                let center = ocean.convert(NSPoint(x:ocean.sea.x, y:ocean.sea.y),to:nil)
                let touch = NSEvent.mouseEvent(with:.leftMouseDown, location:center, modifierFlags:[], timestamp:0,
                    windowNumber:expected.windowNumber, context:nil, eventNumber:2, clickCount:1, pressure:1)!
                NSApp.sendEvent(touch)
                require(ocean.sea.pending != nil || ocean.sea.trick != nil, name + " whale click reaches animation")
                if !large && CommandLine.arguments.contains("--preview") {
                    preview(directory, log)
                }
            }
            ocean.beginMeasurement()
            let startTime = CACurrentMediaTime()
            for method in ["Close", "Escape", "Sliders", "Command-W"] {
                let title = name + " / " + method
                canvas.header.sliders.performClick(nil)
                await settle(method == "Close" ? 650 : 180)
                if !expected.isKeyWindow {
                    log("Window focus diagnostic: open=\(toolsOpen), visible=\(expected.isVisible), appActive=\(NSApp.isActive), key=\(String(describing:NSApp.keyWindow))")
                }
                require(toolsOpen && current === expected && expected.isVisible && expected.isKeyWindow, title + " controls in same window")
                guard let tools else { return }
                if method == "Close" {
                    for _ in 0..<65 where tools.testPending { await settle(100) }
                    tools.testIcon(true)
                    for _ in 0..<30 where !tools.statusForTest.outline { await settle(50) }
                    require(tools.statusForTest.outline, name + " outline acknowledged by launcher")
                    tools.testIcon(false)
                    for _ in 0..<30 where tools.statusForTest.outline { await settle(50) }
                    require(!tools.statusForTest.outline, name + " color restored")
                    require(tools.renderTest(name + "-tools"), "Control Panel ready")
                    render(canvas, name + "-overlay")
                    require(tools.statusForTest.battery != nil, title + " received power status")
                }
                switch method {
                case "Command-W": closeFront()
                case "Close": tools.testCloseButton()
                case "Escape": cancelOperation(nil)
                default: canvas.header.sliders.performClick(nil)
                }
                await settle()
                require(!toolsOpen && current === expected && expected.isKeyWindow && first === web, title + " returns")
                let result = try? await web.evaluateJavaScript("""
                    window.draftTracker === 42 && editor.value === 'Draft question' &&
                    document.querySelector('p').textContent === 'Sample reply' &&
                    document.activeElement === editor && editor.selectionStart === 2 && editor.selectionEnd === 8
                    """)
                require(result as? Bool == true, title + " draft, selection and focus preserved")
            }
            let hz = Double(ocean.ticks) / (CACurrentMediaTime() - startTime)
            let mean = (ocean.drawCost + ocean.simCost)*1000/Double(max(1, ocean.draws))
            log("\(name) animation: \(hz) Hz, average simulation and drawing \(mean) ms/frame")
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && ocean.enabled {
                toggleOcean()
                require(!ocean.running && ocean.sea.spray.isEmpty, name + " paused still")
                toggleOcean()
                require(ocean.running, name + " resume")
            }
        }
        switchMode()
        await settle()
        showTools()
        await settle()
        hide()
        await settle()
        require(!canvas.header.ocean.running, "clock stopped on hide")
        command("show \(anchor.x) \(anchor.y)")
        await settle()
        require(!toolsOpen && current === panel && panel.isKeyWindow && first === web, "hide and reopen")
        log("PASS all navigation tests")
        report(.passed)
    }
}

extension Chat {
    // Sample the same native views at deterministic times for README previews.
    private func preview(_ directory: URL, _ log: (String) -> Void) {
        let header = canvas.header
        let ocean = header.ocean
        let original = ocean.sea
        ocean.sea = Sea(seed: 8)
        ocean.sea.resize(width:header.bounds.width, from:0, to:header.controls.frame.minX)
        var clicks = 0
        var when = 1.45
        let frames = 589
        let file = directory.appendingPathComponent("ocean.gif")
        let dest = CGImageDestinationCreateWithURL(file as CFURL, "com.compuserve.gif" as CFString, frames, nil)!
        CGImageDestinationSetProperties(dest,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
        let options = [kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:0.04]] as CFDictionary
        let bmp = header.bitmapImageRepForCachingDisplay(in:header.bounds)!
        var cost = 0.0
        for i in 0..<frames {
            autoreleasepool {
                if ocean.sea.trick == nil && ocean.sea.stroke == .glide &&
                   ocean.sea.time >= when && clicks < 7 && ocean.sea.y > 5 &&
                   ocean.sea.click(x:ocean.sea.x,y:ocean.sea.y) {
                    clicks += 1
                    when = ocean.sea.time + 1.95
                    log("Preview frame \(i) — \(String(describing:ocean.sea.trick))")
                }
                ocean.needsDisplay = true
                let start = CACurrentMediaTime()
                memset(bmp.bitmapData!, 0, bmp.bytesPerRow * bmp.pixelsHigh)
                header.cacheDisplay(in:header.bounds,to:bmp)
                ocean.sea.advance(0.04)
                cost += CACurrentMediaTime()-start
                CGImageDestinationAddImage(dest,bmp.cgImage!,options)
                if i.isMultiple(of:5) || i == 18 {
                    try! bmp.representation(using:.png,properties:[:])!.write(to:directory.appendingPathComponent("frame-\(i).png"))
                }
            }
        }
        precondition(CGImageDestinationFinalize(dest))
        log("Preview cost including whole header capture: \(cost*1000/Double(frames)) ms/frame")
        ocean.sea = original
    }
}
