import Foundation

@main
enum SeaTest {
    static func main() {
        for width in [440.0,464,1020,1920] {
            let start = width == 464 ? 0.0 : 77.0
            let buttons = width - 187
            var sea = Sea(seed:105)
            sea.resize(width:width, from:start, to:buttons)
            var behind = false, under = false, wake = false
            var hidden = 0.0, longestDive = 0.0, passage = 0.0, exits = 0
            var shallow = 100.0, high = 0.0, peak = 0.0
            for frame in 0..<8400 {
                let dt = frame%3 == 0 ? 0.05 : 0.025
                let previous = sea.stroke
                sea.advance(dt)
                if sea.stroke == .breach { peak = max(peak,sea.y) }
                if previous == .breach && sea.stroke == .glide {
                    shallow = min(shallow,peak)
                    high = max(high,peak)
                    peak = 0
                }
                if sea.stroke == .passage {
                    passage += dt
                    precondition(!sea.visible)
                } else if previous == .passage {
                    precondition(passage > 0.55 && passage < 1.5)
                    precondition(sea.direction > 0 ? sea.x < 0 : sea.x > width)
                    passage = 0
                    exits += 1
                }
                if !sea.visible && sea.stroke == .dive {
                    hidden += dt
                    longestDive = max(longestDive,hidden)
                } else { hidden = 0 }
                if sea.x > buttons+10 && sea.x < width-10 && sea.y > 6 {
                    behind = true
                    sea.point(x:buttons-10,y:23)
                    precondition(!sea.following && !sea.click(x:sea.x,y:sea.y))
                }
                under = under || (sea.stroke == .glide && sea.y < 0)
                precondition(sea.x >= -27 && sea.x <= width+27)
                precondition(sea.pitch.isFinite && sea.y < 36 && sea.y > -40)
                precondition(sea.spray.count <= 80)
                if frame%30 == 0 {
                    precondition(sea.water.allSatisfy { $0.height.isFinite && abs($0.height) < 21 })
                }
                wake = wake || sea.water.contains { abs($0.height) > 1 }
            }
            precondition(behind && under && wake && exits > 0 && longestDive > 0.85 && high-shallow > 3)
            print("PASS",Int(width),"pt,",exits,"wraps, peak range",Int(shallow),"-",Int(high),"longest dive",longestDive)
        }
        var sea = Sea(seed:1)
        sea.resize(width:464,from:0,to:277)
        sea.open(still:true)
        let x = sea.x
        sea.point(x:x-125,y:33)
        for i in 0..<90 {
            sea.advance(1/30)
            if i == 0 { precondition(abs(sea.x-x)<4) }
            if i == 29 { precondition(x-sea.x > 35 && x-sea.x < 74) }
            if i == 56 { precondition(sea.following && sea.x < x-70) }
        }
        precondition(!sea.following)
        sea.point(x:350,y:20)
        precondition(!sea.following)
        for w in [480.0,1080,305,220,720,464] {
            sea.resize(width:w,from:0,to:w-190)
            sea.advance(0.25)
            precondition(sea.x.isFinite)
        }
        print("PASS delayed pursuit, timeout, control exclusion and live resizing")
        var tricks = Set<Sea.Trick>()
        var last: Sea.Trick?
        for i in 0..<21 {
            sea.open(still:true)
            precondition(!sea.hit(sea.x-60,sea.y))
            precondition(sea.click(x:sea.x,y:sea.y))
            let action = sea.trick!
            precondition(last != action)
            last = action
            tricks.insert(action)
            var pitch = 0.0, roll = 0.0, drops = 0, depth = 0.0, height = 0.0
            for _ in 0..<440 where sea.trick != nil {
                sea.advance(1/60)
                pitch = max(pitch,sea.spin)
                roll = max(roll,sea.roll)
                drops = max(drops,sea.spray.count)
                height = max(height,sea.spray.map(\.y).max() ?? 0)
                depth = min(depth,sea.y)
            }
            precondition(sea.trick == nil && drops > 10 && drops <= 80)
            if action.airborne { precondition(depth < -16) }
            if action == .backflip { precondition(pitch > 6.2) }
            if action == .roll { precondition(roll > 6.2) }
            if action == .spout { precondition(height > 37) }
            if i%7 == 6 {
                precondition(tricks.count == 7)
                tricks.removeAll()
            }
        }
        print("PASS three non-repeating sets of seven reactions")
    }
}
