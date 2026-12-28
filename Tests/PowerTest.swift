import Foundation
@main
enum PowerTest {
    static func main() throws {
        for level in 0...100 {
            for ac in [true, false] {
                precondition(Battery(percent: level, pluggedIn: ac).safeToStart == (level > 15))
            }
        }
        print("Battery", Battery.read() as Any)
        let session = PowerSession()
        for (name, contents) in [("guard.sh", session.guardScript), ("guard.applescript", session.appleScript(repair: false)), ("repair.applescript", session.appleScript(repair: true)), ("inspect.sh", PowerSession.functions + "\npower_state && battery")] {
            try contents.write(toFile: ".build/" + name, atomically: true, encoding: .utf8)
        }
    }
}
