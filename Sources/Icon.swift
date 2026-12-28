import AppKit

@main
enum Icon {
    private static func artwork(_ n: Int) {
        let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 190, yRadius: 190)
        let colors = [0x030C20, 0x062455, 0x02122F].map { Whale.ink($0) }
        NSGradient(colors: colors)!.draw(in: tile, angle: 48)
        Whale.ink(0x69C8FF, 0.38).setStroke()
        tile.lineWidth = 5
        tile.stroke()
        tile.addClip()
        let rect = NSRect(x: 156, y: 288, width: 710, height: 445)
        if n <= 64 {
            Whale.drawSymbol(in: rect, dark: true)
            return
        }
        Whale.begin(rect)
        let path = Whale.path
        func stroke(_ curve: NSBezierPath, _ color: NSColor, _ width: CGFloat) {
            color.setStroke()
            curve.lineWidth = width
            curve.stroke()
        }
        func glow(_ p: NSBezierPath, _ color: Int, _ radius: CGFloat, _ alpha: CGFloat) {
            for i in (1...65).reversed() {
                let ratio = CGFloat(i) / 65
                stroke(p, Whale.ink(color, alpha * pow(1 - ratio, 1.7) * 0.11), radius * ratio)
            }
        }
        let body = Whale.body(small: false)
        let fin = Whale.flipper
        let far = Whale.farFin
        let cyan = Whale.ink(0x65F6FF)
        let rim = Whale.ink(0xC0FFFF)
        glow(body, 0x00A6FF, 32, 0.26)
        glow(fin, 0x008BFF, 18, 0.24)
        let density: CGFloat = n >= 512 ? 1 : 1.6
        func mesh(_ shape: NSBezierPath, _ colors: [Int], _ angle: CGFloat, _ lines: () -> Void) {
            NSGraphicsContext.saveGraphicsState()
            shape.addClip()
            NSGradient(colors: colors.map { Whale.ink($0) })!.draw(in: shape, angle: angle)
            lines()
            NSGraphicsContext.restoreGraphicsState()
            stroke(shape, cyan, 0.4 * density)
        }
        mesh(far, [0x03346A,0x087FC3], 60) {
            for x in stride(from: 19.0, through: 34, by: 1.2 * density) {
                stroke(path((x,36),[[x-1,44,x+2,48,x+7,53]],false), Whale.ink(0x76E4FF,0.64), 0.15*density)
            }
        }
        mesh(body,[0x0D9FD0,0x03C7F5,0x084EAA,0x042458,0x0058AD], 88) {
            for t in stride(from: CGFloat(0), through: 1.01, by: 0.046*density) {
                let y = 15 + t*29
                let rib = path((-2,20+t*2), [[12,4+t*35, 26,y+3, 42,y],
                    [56,y-0.6,71,19+t*13,84,17+t*4]],false)
                stroke(rib, Whale.ink(0x76F5FF, 0.56),0.15*density)
            }
            for x in stride(from: CGFloat(-9), through: 100, by: 2.1*density) {
                let offset = 11 - x*0.23
                let rib = path((x,9), [[x+offset*0.45,16, x+offset*0.82,25, x+offset,31],
                    [x+offset*1.3,39,x+offset*1.8,46,x+offset*2,50]],false)
                stroke(rib, Whale.ink(0x63D9FF, 0.60),0.15*density)
            }
            for i in 0...13 {
                let v = CGFloat(i)
                stroke(path((29+v,20), [[41+v*0.48,13,40+v*0.85,8,50,4]],false),Whale.ink(0xBEFCFF,0.62),0.15*density)
                stroke(path((84,0), [[74+v,10,78+v*0.55,16,81+v*0.25,19],[82+v*0.4,20,88+v*0.65,31-v*0.8,101,30]],false),Whale.ink(0xB5FCFF,0.63),0.15*density)
            }
            for i in 0...10 {
                let v = CGFloat(i)
                stroke(path((75,3+v*1.5),[[78,0+v*1.6,83,6+v*1.3,88,4+v*1.45]],false),Whale.ink(0x86E7FF,0.42),0.14*density)
                stroke(path((79+v*1.1,26+v*0.7),[[85+v,23+v*0.8,87+v,21+v*0.52,88+v,17+v]],false),Whale.ink(0x86E7FF,0.42),0.14*density)
            }
            for i in 0...8 {
                let v = CGFloat(i)
                stroke(path((0.5,21+v*0.56),[[16,23+v*1.55,18,34+v*1.8,44,44+v*0.55]],false),Whale.ink(0x52D5FF,0.75),0.21*density)
            }
            let arc = path((0,20),[[13,12,23,17,35,17],[50,17,70,23,83,18]],false)
            glow(arc, 0x26ECFF, 9, 0.63)
            stroke(arc,rim,0.58*density)
            stroke(path((0,20),[[10,19,20,23,30,29]],false), Whale.ink(0x00143D),0.8)
            stroke(path((32,30),[[45,25,66,33,82,19]],false),Whale.ink(0x5EF2FF,0.92),0.46*density)
        }
        mesh(fin,[0x07589F,0x021A4C,0x057ED7],64) {
            for i in 0...14 {
                let v = CGFloat(i)
                stroke(path((36,33),[[41+v,34+v*0.7,37+v,58-v,64,59]],false),Whale.ink(0x6BE4FF,0.55),0.16*density)
                stroke(path((34+v,37+v*1.6),[[37+v,36+v*1.5,44+v,36+v*1.1,50+v,36+v*1.15]],false),Whale.ink(0x87DDFF,0.62),0.13*density)
            }
        }
        let eye = NSBezierPath(ovalIn: NSRect(x: 26.2, y: 27.4, width: 1.4, height: 1.1))
        glow(eye, 0x00EFFF, 6, 0.5)
        rim.setFill()
        eye.fill()
        // A sparse wake of light, baked into the large icon only.
        var seed: UInt32 = 42
        func random() -> CGFloat {
            seed = seed &* 1664525 &+ 1013904223
            return CGFloat(seed >> 8) / 16777216
        }
        for _ in 0..<75 {
            let x = 47 + random() * 48
            let y = 9 - (x - 47) * 0.29 + (random() - 0.5) * 17
            let r = 0.065 + pow(random(), 4) * 0.3
            let particle = NSBezierPath(ovalIn: NSRect(x: x-r,y: y-r,width:2*r,height:2*r))
            if r > 0.24 { glow(particle,0x00AEFF,2.7,0.6) }
            Whale.ink(0x79F6FF,0.85).setFill()
            particle.fill()
        }
    }

    private static func render(_ n: Int) -> Data {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let transform = NSAffineTransform()
        transform.scale(by: CGFloat(n) / 1024)
        transform.concat()
        artwork(n)
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: .png, properties: [:])!
    }

    static func main() throws {
        let args = CommandLine.arguments
        if args.dropFirst().first == "--png" {
            guard args.count == 4, let size = Int(args[2]), (16...4096).contains(size) else {
                FileHandle.standardError.write(Data("Use --png <16...4096> <file.png>\n".utf8))
                exit(2)
            }
            try render(size).write(to: URL(fileURLWithPath: args[3]), options: .atomic)
            return
        }
        guard args.count >= 2 else { exit(2) }
        let tags = ["icp4", "ic11", "icp5", "ic12", "ic07", "ic13", "ic08", "ic14", "ic09", "ic10"]
        var entries = Data()
        var compact = Data()
        func chunk(_ tag: String, _ body: Data) -> Data {
            var length = UInt32(body.count + 8).bigEndian
            return Data(tag.utf8) + Data(bytes: &length, count: 4) + body
        }
        var index = 0
        for size in [16,32,128,256,512] {
            for scale in [1,2] {
                let n = size * scale
                let png = render(n)
                if size == 256 && scale == 2 && CommandLine.arguments.count > 2 {
                    try png.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
                }
                let entry = chunk(tags[index], png)
                entries += entry
                if size <= 128 { compact += entry }
                index += 1
            }
        }
        if CommandLine.arguments.count > 3 {
            try chunk("icns", compact).write(to: URL(fileURLWithPath: CommandLine.arguments[3]))
        }
        try chunk("icns", entries).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
    }
}
