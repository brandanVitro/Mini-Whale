import Foundation

// Units are points and seconds. Only the visible toolbar drives this model.
struct Sea {
    struct Drop { var x, y, vx, vy, size: Double }
    struct Column {
        var height = 0.0
        var speed = 0.0
        var foam = 0.0
    }
    enum Stroke { case glide, dive, breach, display, passage }
    enum Trick: CaseIterable {
        case spout, backflip, bellyFlop, spray, roll, backSplash, tailSlap
        var airborne: Bool {
            switch self {
            case .backflip, .bellyFlop, .roll, .backSplash: return true
            default: return false
            }
        }
    }

    static let surface = 14.0
    static let spacing = 3.0
    private(set) var water: [Column] = []
    private(set) var spray: [Drop] = []
    private(set) var x = 0.0, y = 0.0, width = 0.0
    private(set) var left = 0.0, right = 0.0 // interactive area, excluding controls
    private(set) var direction = -1.0
    private(set) var pitch = 0.0, beat = 0.0, arch = 0.0
    private(set) var spin = 0.0, roll = 0.0
    private(set) var time = 0.0, diveDepth = 0.0
    private(set) var stroke = Stroke.glide
    private(set) var following = false
    private(set) var trick: Trick?
    private(set) var pending: Trick?
    private var deck: [Trick] = []
    private var previous: Trick?
    private var aim = 0.0, aimHeight = 0.0, lastMove = -10.0
    private var target = 0.0, speed = 0.0, nextDive = 0.0
    private var startX = 0.0, startY = 0.0, length = 0.0, rise = 0.0
    private var progress = 0.0, duration = 1.0, landing = -10.0
    private var swimOffset = 0.0
    private var turning = false, jumping = false, jetTimer = 0.0
    private var seed: UInt64
    var hasRoom: Bool { right - left >= 70 }
    var submerged: Double { min(1, max(0, (Self.surface - y) / 27)) }
    var behindControls: Bool { x < left || x >= right }
    var visible: Bool { stroke != .passage && submerged < 1 }
    var power: Double { min(1, max(0, (diveDepth - 20)/32)) }
    var angle: Double { pitch + spin }

    init(seed: UInt64 = .random(in: 1...UInt64.max)) {
        self.seed = seed
        spray.reserveCapacity(80)
    }

    private mutating func random() -> Double {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Double(seed >> 32) / 4294967296
    }

    private func ease(_ v: Double) -> Double {
        let u = min(1, max(0, v))
        return u*u*(3-2*u)
    }

    mutating func resize(width: Double, from: Double, to: Double) {
        let count = max(3, Int(ceil(width / Self.spacing)) + 1)
        if water.count != count { water = Array(repeating: Column(), count: count) }
        guard self.width != width || left != from || right != to else { return }
        let scale = width/max(1, self.width)
        let wasReady = hasRoom
        self.width = width
        left = from
        right = max(from, to)
        guard wasReady else { open(); return }
        x = min(width+25, max(-25, x*scale))
        startX *= scale
        if stroke == .dive || stroke == .breach {
            length *= scale
            swimOffset *= scale
        }
        target = x
        leave()
    }

    mutating func open(still: Bool = false) {
        leave()
        landing = -10
        for i in water.indices { water[i] = Column() }
        spray.removeAll(keepingCapacity: true)
        direction = -1
        beat = 0
        pitch = 0
        spin = 0
        roll = 0
        arch = 0
        speed = 36
        trick = nil
        pending = nil
        stroke = .glide
        let span = right-left
        x = still ? left + span*0.69 : min(right-25, left + span*0.57 + 67)
        y = still ? 25 : Self.surface-3
        target = x
        nextDive = time + 3
        if !still && hasRoom {
            diveDepth = 46 + random()*6
            launch(opening: true)
        }
    }

    func inPlayArea(_ px: Double, _ py: Double) -> Bool {
        hasRoom && px >= left && px < right && py >= 0 && py < 50
    }

    mutating func point(x px: Double, y py: Double) {
        guard inPlayArea(px,py), !behindControls, stroke != .passage else { leave(); return }
        aim = min(right-17, max(left+17,px))
        aimHeight = py / 50
        lastMove = time
        if !following { target = x }
        following = true
    }

    mutating func leave() {
        following = false
        lastMove = -10
    }

    // Test the body and flukes in local coordinates, with a small allowance
    // for the distance a swimming whale can move between two frames.
    func hit(_ px: Double, _ py: Double) -> Bool {
        guard inPlayArea(px,py), !behindControls, visible, y > -7 else { return false }
        let dx = (px-x) * -direction
        let dy = py-y
        let u = dx*cos(angle) - dy*sin(angle)
        let v = dy*cos(angle) + dx*sin(angle)
        let size = 1 - submerged*0.24
        return hypot((u/size+3)/18, (v/size-1)/10.5) <= 1 ||
            hypot((u/size-14)/8, (v/size-4)/9) <= 1
    }

    @discardableResult mutating func click(x px: Double, y py: Double) -> Bool {
        guard hit(px, py) else { return false }
        // Play each trick once per shuffle, with no repeat at the seam.
        if deck.isEmpty {
            var pool = Trick.allCases
            while !pool.isEmpty {
                deck.append(pool.remove(at: Int(random()*Double(pool.count))))
            }
            if previous == nil, let i = deck.firstIndex(of:.spout) { deck.swapAt(i, deck.count-1) }
            if deck.last == previous { deck.swapAt(0,deck.count-1) }
        }
        pending = deck.removeLast()
        previous = pending
        // A quick, visible response even if we need to finish a landing first.
        for _ in 0..<6 where spray.count < 80 {
            let vx = (random()-0.5)*48
            let vy = 22+random()*30
            spray.append(Drop(x:px, y:py, vx:vx, vy:vy, size:1.4))
        }
        if stroke == .glide { startTrick() }
        return true
    }

    private mutating func startTrick() {
        guard let choice = pending else { return }
        pending = nil
        trick = choice
        landing = -10
        if choice.airborne {
            // Turn out of sight if there isn't room for a leap on this side.
            let room = direction > 0 ? right-x : x-left
            let depth = choice == .roll ? 34+random()*8 : 43+random()*9
            dive(depth:depth, reverse:room < 128, jump:true)
        } else {
            startX = x
            startY = y
            progress = 0
            duration = choice == .tailSlap ? 1.24 : 1.65
            jetTimer = 0
            stroke = .display
        }
    }

    private mutating func dive(depth: Double, reverse: Bool, jump: Bool) {
        stroke = .dive
        turning = reverse
        jumping = jump
        diveDepth = depth
        landing = -10
        progress = 0
        startX = x
        startY = y
        duration = 1.04 + depth*0.023
        if following && !jump { duration *= 0.78 }
        // A turn describes an arc underneath the surface. A launch dive
        // carries forward into the jump, gaining speed on the way back up.
        length = reverse ? 15 : (jump ? 22+power*12 : 52)
        swimOffset = 0
        if jump, trick != nil {
            // Let the whale swim into clear space while submerged so a
            // somersault starting below the name is still easy to see.
            let heading = reverse ? -direction : direction
            let end = startX + (reverse ? 0 : direction*length)
            let room = right-left
            let margin = min(110,room*0.46)
            let runway = min(76,room-margin-26)
            let lo = left + margin + (heading < 0 ? runway : 0)
            let hi = right - 24 - (heading > 0 ? runway : 0)
            swimOffset = min(hi,max(lo,end))-end
        }
        splash(x+direction*10, strength:0.33+power*0.14)
    }

    private mutating func launch(opening: Bool = false) {
        let room = direction > 0 ? right-x : x-left
        let desire = opening ? 84 + random()*22 : (trick == nil ? 46 + power*55 : 54 + power*24)
        length = min(max(34,room-14), desire)
        duration = 1.13 + 0.40*power
        let apex = 23.0 + power*11.0
        rise = (trick == .backflip ? min(29.0,apex) : apex) - y
        startX = x
        startY = y
        stroke = .breach
        progress = 0
        splash(x, strength:0.4+power*0.39)
    }

    private mutating func finish() {
        stroke = .glide
        trick = nil
        spin = 0
        roll = 0
        nextDive = time + 2.45 + random()*3.45
        if pending != nil { startTrick() }
    }

    // Substep the wave equation below its stability limit, even after a slow frame.
    mutating func advance(_ elapsed: Double) {
        guard hasRoom else { return }
        var remaining = min(0.1, elapsed)
        while remaining > 0.000001 {
            let dt = min(1.0 / 90, remaining)
            swim(dt)
            ripple(dt)
            remaining -= dt
        }
    }

    private mutating func swim(_ dt: Double) {
        time += dt
        if time-lastMove > 2.55 || behindControls { leave() }
        if following { target += (aim-target) * (1-exp(-dt*3.3)) }
        let old = progress
        progress = min(1,progress + dt/duration)
        let u = progress
        var inclination = 0.0
        var bend = 0.0
        switch stroke {
        case .glide:
            let distance = (target-x)*direction
            let cruise = (behindControls ? 53.0 : 37.0) + 7*sin(time*1.27) + 5*sin(time*0.58+0.4)
            let chase = min(58+min(32, width*0.014), max(0,distance*1.2))
            let desired = (following ? chase : cruise) * (1+0.14*sin(beat-0.8))
            speed += (desired-speed)*(1-exp(-dt*2.85))
            x += direction*speed*dt
            let bob = 4.4*sin(time*2.25) + 2.5*sin(beat-0.7)
            let center = following ? Self.surface-3 + (aimHeight-0.5)*9 : Self.surface-3
            // Undulate past the bottom of the visible strip on longer swims.
            let phase = time*1.24+0.38*sin(time*0.77)
            let dip = max(0, sin(phase))
            let surfaceY = center + bob - (behindControls ? 2 : 0) - 18*dip*dip*dip*dip
            y += (surfaceY-y)*(1-exp(-dt*5.6))
            inclination = 0.16*sin(beat) + 0.18*cos(time*2.25) - 0.81*dip*dip*cos(phase)
            let recovery = (time-landing)/1.08
            if recovery < 1 {
                // The head follows through below the bottom of the strip.
                y = startY + recovery*(surfaceY-startY) - (12+power*7)*sin(.pi*recovery)
                inclination = -0.55*cos(.pi*recovery)
            }
            if following && distance < -14 && recovery > 0.63 {
                dive(depth:30, reverse:true, jump:false)
            } else if time > nextDive && !behindControls && x > left+18 && x < right-18 {
                let room = direction > 0 ? right-x : x-left
                if !following || (distance > 75 && aimHeight > 0.55) {
                    let depth = 29+random()*23
                    let otherSide = right-left-room
                    let reverse = !following && otherSide > 110 && random() < (room < 110 ? 0.50 : 0.18)
                    if reverse || room >= 110 {
                        dive(depth:depth, reverse:reverse, jump:true)
                    } else {
                        // Continue past the edge rather than always doubling back.
                        nextDive = time + 2.7
                    }
                }
            }
            if speed > 4 && y > 3 && x > 0 && x < width {
                disturb(x+direction*14, 36*dt)
                disturb(x-direction*13, (26*sin(beat)-14)*dt)
            }
            if x < -25 || x > width+25 {
                stroke = .passage
                progress = 0
                duration = 0.68+random()*0.67
                leave()
            }
        case .passage:
            if u == 1 {
                x = direction > 0 ? -25 : width+25
                y = 5
                nextDive = time + 2.1+random()*1.6
                stroke = .glide
            }
        case .dive:
            if turning && old < 0.5 && u >= 0.5 { direction *= -1 }
            let side = turning && u >= 0.5 ? -direction : direction
            x = startX + side*length*(turning ? sin(.pi*u) : (0.63*u + 0.37*u*u*u))
            x += swimOffset * ease((u-0.20)/0.60)
            let exit = jumping ? Self.surface-3 : Self.surface-4
            let low = Self.surface-diveDepth
            // Spend the middle of the dive out of sight. The ascent has
            // a nonzero exit velocity so a deep dive flows into its breach.
            if u < 0.5 {
                y = startY + (low-startY)*sin(.pi*u)
                inclination = -0.8*cos(.pi*u)
            } else {
                let ascent = (u-0.5)*2
                y = low + (exit-low)*pow(ascent,1.8)
                inclination = (jumping ? 0.92 : 0.5)*ascent
            }
            if trick == .backSplash && !jumping { roll = .pi*(1+ease((u-0.22)/0.53)) }
            if u == 1 {
                if pending != nil && trick == nil { startTrick() }
                else if jumping { launch() }
                else {
                    splash(x+direction*9, strength:0.49)
                    speed = 24
                    finish()
                }
            }
        case .breach:
            x = startX+direction*length*u
            y = startY+rise*4*u*(1-u)
            inclination = atan2(4*rise*(1-2*u),length)*0.92
            bend = sin(.pi*u)
            if trick == .backflip {
                spin = 2*Double.pi*ease((u-0.04)/0.92)
                bend *= 1.4
            } else if trick == .roll {
                roll = 2*Double.pi*ease((u-0.04)/0.91)
            } else if trick == .bellyFlop || trick == .backSplash {
                inclination *= 1-ease((u-0.3)/0.42)
                if trick == .backSplash { roll = .pi*ease((u-0.12)/0.56) }
            }
            if old < 0.2 && u >= 0.2 { splash(x-direction*13, strength:0.34+power*0.52) }
            let flat = trick == .bellyFlop || trick == .backSplash
            let hit = flat ? 0.92 : 0.87
            if old < hit && u >= hit {
                if flat {
                    splash(x-11, strength:1.09)
                    splash(x+11, strength:1.09)
                } else { splash(x+direction*11, strength:0.60+power*0.58) }
            }
            if u == 1 {
                speed = length/duration
                landing = time
                if trick == .backSplash {
                    // Right the whale below the splash after landing on its back.
                    dive(depth:31, reverse:false, jump:false)
                } else { finish() }
            }
        case .display:
            let slap = trick == .tailSlap
            let fan = trick == .spray
            let lift = ease(u/0.29)*(1-ease((u-0.68)/0.32))
            x = startX + direction*(slap ? 7 : 12)*u
            y = startY + (Self.surface-startY)*ease(u/0.31)
            if slap {
                inclination = -1.0*lift + 0.36*ease((u-0.58)/0.1)
                y -= 6*ease((u-0.57)/0.12)
                if old < 0.69 && u >= 0.69 { splash(x-direction*14, strength:1.23) }
            } else {
                y += (fan ? 0 : 2)*lift
                inclination = (fan ? 0.39 : 0.06)*lift
                jetTimer -= dt
                if u > 0.24 && u < 0.66 && jetTimer <= 0 {
                    jetTimer = 0.021
                    jet(fan:fan)
                }
            }
            if u == 1 { speed = 14; finish() }
        }
        pitch += (inclination-pitch)*(1-exp(-dt*14))
        arch += (bend-arch)*(1-exp(-dt*12))
        beat += dt*(4.6+min(speed,80)*0.044+0.7*sin(time*0.9))*(1-0.42*arch)
    }

    private mutating func jet(fan: Bool) {
        for side in [-1.0,1.0] where spray.count < 80 {
            let drift = fan ? (16+random()*49)*direction : side*(3+random()*15)
            let lift = fan ? 38+random()*46 : 69+random()*29
            let source = x+direction*(fan ? 15 : 7)
            let size = 1.1+random()*1.25
            spray.append(Drop(x:source, y:y+(fan ? 7 : 5), vx:drift, vy:lift, size:size))
        }
    }

    private mutating func disturb(_ px: Double, _ power: Double) {
        let i = Int((px / Self.spacing).rounded())
        guard i > 0 && i+1 < water.count else { return }
        water[i].speed += power
        water[i-1].speed += power*0.62
        water[i+1].speed += power*0.62
        water[i].foam = min(1, water[i].foam + abs(power)*0.18)
    }

    private mutating func splash(_ px: Double, strength: Double) {
        disturb(px, -114*strength)
        for side in [-1.0,1.0] {
            disturb(px + side*8, 132*strength)
            for _ in 0..<Int(16*strength) where spray.count < 80 {
                let lift = (25 + 70*random()) * strength
                let drift = side * (9 + 54*random()) + direction*9
                let offset = side * (1 + 9*random())
                let size = 1.0 + random()*1.85
                spray.append(Drop(x: px+offset, y: Self.surface, vx: drift, vy: lift, size: size))
            }
        }
    }

    private mutating func ripple(_ dt: Double) {
        // Damped chain of coupled water columns. Droplets returning to the
        // water make secondary ripples instead of disappearing on a timer.
        for i in 1..<(water.count - 1) {
            let h = water[i].height
            let laplacian = water[i-1].height + water[i+1].height - 2*h
            water[i].speed += dt * (480*laplacian - 42*h - 4.6*water[i].speed)
        }
        for i in 1..<(water.count - 1) {
            water[i].height += water[i].speed * dt
            water[i].foam *= 1 - 3.5*dt
        }
        for i in spray.indices.reversed() {
            var p = spray[i]
            p.vy -= 212*dt
            p.y += p.vy*dt
            p.x += p.vx*dt
            let index = max(0, min(water.count-1, Int(p.x / Self.spacing)))
            if p.vy < 0 && p.y <= Self.surface + water[index].height {
                disturb(p.x, p.vy*0.038)
                spray[i] = spray[spray.count-1]
                spray.removeLast()
            } else { spray[i] = p }
        }
    }
}
