import AppKit

// Paths share a 100 × 60 artboard with the origin at the top left.
// The flukes and flipper are thicker on the small, menu-sized mark.
enum Whale {
    static func ink(_ rgb: Int, _ alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: alpha)
    }

    static func path(_ start: (CGFloat, CGFloat), _ curves: [[CGFloat]], closed: Bool = true) -> NSBezierPath {
        Pose().curve(start, curves, closed: closed)
    }

    // A traveling vertical stroke along the caudal peduncle. Bend the
    // flukes a little later than the spine and let the pectoral fin bank.
    struct Pose {
        var side = 1.0, spread = 0.0
        var tail = 0.0, tip = 0.0, arch = 0.0, bank = 0.0

        init() {}
        init(phase: Double, arch: Double, roll: Double = 0) {
            side = cos(roll)
            spread = sin(roll)
            self.arch = arch
            tail = (12 - 9 * arch) * sin(phase)
            tip = (8 - 5 * arch) * sin(phase - 1.1)
            bank = 5 * cos(phase - 0.9) + arch*4
        }

        func point(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
            let u = min(1, max(0, (x-37) / 45))
            let v = max(0, (x-81) / 19)
            let curl = (x-35) / 46
            let bow = arch * (14*curl*curl - 3)
            let wave = tail * u*u*(2-u) + v*tip
            let roll = min(1, max(0, (x-70)/10)) * (tip/23 + arch*0.31)
            return NSPoint(x: x - (y-20)*roll, y: y + wave + bow)
        }

        func curve(_ start: (CGFloat, CGFloat), _ curves: [[CGFloat]], closed: Bool = true) -> NSBezierPath {
            let p = NSBezierPath()
            p.move(to: point(start.0, start.1))
            for c in curves {
                p.curve(to: point(c[4],c[5]), controlPoint1: point(c[0],c[1]), controlPoint2: point(c[2],c[3]))
            }
            if closed { p.close() }
            p.lineJoinStyle = .round
            p.lineCapStyle = .round
            return p
        }
    }

    static func body(small: Bool, pose: Pose = Pose()) -> NSBezierPath {
        let dorsal = max(0, pose.side)
        let fluke = 1 - 0.64*abs(pose.spread)
        return pose.curve((0.6, 20), [
            [2, 15, 15, 12, 29, 15.8],
            small ? [36, 15, 38, 6, 51, 5] : [35, 15, 40, 16-10*dorsal, 49, 16-10.8*dorsal],
            small ? [48, 8, 45, 13, 47, 16] : [48, 16-8*dorsal, 44, 16-2.5*dorsal, 48, 16],
            [56, 17.7, 70, 19.5, 79, 17],
            small ? [75, 8, 79, 3, 86, 0.3] : [76, 17-5*fluke, 78, 17-14*fluke, 84.3, 17-16.5*fluke],
            small ? [85, 7, 88, 10, 86, 17] : [82, 17-10*fluke, 86.3, 17-5*fluke, 84, 17.5],
            small ? [94, 18, 97, 24, 99.6, 31] : [91, 18, 96, 22+5*fluke, 99.6, 22+7.5*fluke],
            small ? [92, 30, 85, 28, 82, 23] : [93, 22+8.5*fluke, 85, 22+4*fluke, 82, 21.5],
            [75, 29, 63, 40, 48, 43.5],
            [33, 48, 17, 40, 6, 29],
            [2, 25.5, -0.3, 23, 0.6, 20]
        ])
    }

    static var flipper: NSBezierPath {
        path((37, 34), [[48, 34, 50, 46, 61, 55.5], [67, 61, 49, 58.4, 42, 49], [38, 44, 36, 37, 37, 34]])
    }
    static var farFin: NSBezierPath {
        path((21, 37), [[22, 45, 25, 50, 31, 51], [29, 46, 30, 43, 32, 39]])
    }
    static func begin(_ rect: NSRect) {
        let transform = NSAffineTransform()
        transform.translateX(by: rect.minX, yBy: rect.maxY)
        transform.scaleX(by: rect.width / 100, yBy: -rect.height / 60)
        transform.concat()
    }

    private static let blue = NSGradient(colors: [0x38EAFF,0x00C2FD,0x036AD4,0x032B66,0x006FD8].map { ink($0) })!
    private static let belly = NSGradient(colors: [ink(0x208BDC), ink(0x8CF6FF), ink(0x186BCD)])!
    private static let fin = NSGradient(colors: [ink(0x007DC5),ink(0x052859),ink(0x007DED)])!
    private static let aura = NSGradient(colors: [ink(0x00CEFF,0.58),ink(0x009AFF,0.24),ink(0x0085FF,0)])!

    static func drawSymbol(in rect: NSRect, dark: Bool, pose: Pose = Pose()) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        begin(rect)
        let tiny = rect.width <= 20
        let shape = body(small: tiny, pose: pose)
        // Project the paired pectoral fins on opposite sides of the torso
        // as it rolls. The torso keeps its volume even when viewed belly-on.
        let side = pose.side, spread = pose.spread
        let root = 29 + 5*side - 12*spread
        let tip = 29 + (27-pose.bank)*side - 30*spread
        let near = path((37,root), [[48,root,50,(tip+root)/2,61+pose.bank,tip],
            [67+pose.bank,tip+5*side,49,tip+3*side,42,root+(tip-root)*0.7],[38,root+8*side,36,root,37,root]])
        let rim = dark ? ink(0x70F6FF) : ink(0x0271B5)
        func line(_ p: NSBezierPath, _ color: NSColor, _ width: CGFloat) {
            color.setStroke()
            p.lineWidth = width
            p.stroke()
        }
        if !tiny {
            NSGraphicsContext.saveGraphicsState()
            let scale = NSAffineTransform()
            scale.translateX(by: 45, yBy: 25)
            scale.scaleX(by: 1.55, yBy: 1)
            scale.concat()
            aura.draw(fromCenter: .zero, radius: 0, toCenter: .zero, radius: 45, options: [])
            NSGraphicsContext.restoreGraphicsState()
        }
        let farTip = 29 + 22*side + 29*spread
        let far = path((21,29+8*side), [[22,29+16*side,25,farTip,31,farTip],
                                         [29,farTip-5*side,30,29+14*side,32,29+10*side]])
        ink(0x005B9D).setFill()
        far.fill()
        line(far, rim, 1.6)
        if side < 0 {
            let dorsal = pose.curve((32,43), [[39,43,42,44-10*side,50,44-11*side],[46,44-4*side,48,44,50,42]])
            dorsal.fill()
            line(dorsal, rim, 1.2)
        }
        blue.draw(in: shape, angle: side >= 0 ? 90 : -90)
        if spread > 0 {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.cgContext.setAlpha(spread*0.84)
            belly.draw(in:shape, angle:90)
            NSGraphicsContext.restoreGraphicsState()
        }
        line(shape, rim, tiny ? 3.1 : 1.45)

        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        let grid = NSBezierPath()
        let step: CGFloat = tiny ? 10 : 6
        for x in stride(from: CGFloat(-5), to: 100, by: step) {
            let lean = 14 - x*0.29
            grid.move(to: pose.point(x,1))
            grid.curve(to: pose.point(x+lean,48), controlPoint1: pose.point(x-1,15),
                       controlPoint2: pose.point(x+lean,36))
        }
        for t in stride(from: CGFloat(0), to: 1, by: tiny ? 0.31 : 0.17) {
            let y = 15 + 29*t
            grid.move(to: pose.point(0,20+t*2))
            grid.curve(to: pose.point(42,y), controlPoint1: pose.point(12,4+t*35), controlPoint2: pose.point(26,y+3))
            grid.curve(to: pose.point(85,17+t*4), controlPoint1: pose.point(56,y-0.6), controlPoint2: pose.point(71,19+t*13))
        }
        line(grid, ink(0x80EFFF,0.58), tiny ? 1.3 : 0.8)
        let crest = pose.curve((0,22-2*side),[[13,24-12*side,23,28-11*side,35,29-12*side],
            [50,29-12*side,70,24-side,83,20-2*side]],closed:false)
        line(crest,ink(0x00FBFF,0.50),tiny ? 7 : 4.2)
        line(crest,ink(0xE7FFFF),tiny ? 3.9 : 1.95)
        line(pose.curve((0,22-2*side),[[10,24-5*side,20,27-4*side,30,29-11*spread]],closed:false),ink(0x001536),tiny ? 3.1 : 1.85)
        line(pose.curve((32,30),[[45,25,66,33,82,19]],closed:false),ink(0x66F5FF),tiny ? 2.3 : 1.45)
        NSGraphicsContext.restoreGraphicsState()
        fin.draw(in: near, angle: 70)
        line(near, rim, tiny ? 2.5 : 1.35)
        let eye = pose.point(26,27-11*spread)
        let r: CGFloat = tiny ? 2.75 : 1.95
        ink(0xD6FFFF).setFill()
        NSBezierPath(ovalIn: NSRect(x:eye.x-r,y:eye.y-r,width:2*r,height:2*r)).fill()
    }

    static func menuImage(outline: Bool) -> NSImage {
        guard outline else { return image(menu: true) }
        let mark = NSImage(size: NSSize(width: 18, height: 13), flipped: false) { rect in
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            begin(rect.insetBy(dx: 0.82, dy: 0.9))
            // At menu size the negative space between the fins matters more than texture.
            let silhouette = path((1,22), [
                [4,12,20,11,32,15], [39,14,41,7,50,6], [47,11,47,13,48,16],
                [62,19,70,19,78,16], [75,10,79,4,87,1], [84,8,88,11,85,17],
                [93,19,96,25,99,31], [90,30,84,28,80,24], [72,32,66,38,55,41],
                [56,48,60,52,64,57], [51,56,45,49,41,43],
                [23,43,4,32,1,22]
            ])
            NSColor.black.setStroke()
            silhouette.lineWidth = 6.3
            silhouette.stroke()
            NSColor.black.setFill()
            NSBezierPath(ovalIn: NSRect(x:21, y:23, width:8, height:7)).fill()
            return true
        }
        mark.isTemplate = true
        return mark
    }

    static func image(menu: Bool) -> NSImage {
        let size = menu ? NSSize(width: 18, height: 13) : NSSize(width: 54, height: 34)
        return NSImage(size: size, flipped: false) { rect in
            let dark = NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            drawSymbol(in: rect.insetBy(dx: 0.45, dy: 0.5), dark: dark)
            return true
        }
    }
}
