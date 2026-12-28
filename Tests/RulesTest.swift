import Foundation
import CoreGraphics

@main
enum RulesTest {
    static func main() {
        let displays = [CGRect(x: 0, y: 39, width: 1470, height: 885),
                        CGRect(x: -1800, y: -91, width: 1800, height: 1080),
                        CGRect(x: 0, y: 1000, width: 1024, height: 512)]
        for display in displays {
            for x in [display.minX, display.midX, display.maxX] {
                let panel = Rules.panel(visible: display, x: x, y: display.maxY)
                precondition(display.contains(panel))
                precondition(panel.maxY == display.maxY - 8)
                if x == display.midX { precondition(panel.midX == x) }
            }
        }
        precondition(Rules.chat(Rules.home))
        precondition(Rules.identity(URL(string: "https://accounts.google.com/o/oauth2")!))
        precondition(Rules.identity(URL(string: "https://appleid.apple.com/auth")!))
        for text in ["http://chat.deepseek.com", "https://chat.deepseek.com.example.com",
                     "https://accounts.google.com@example.org", "https://chat.deepseek.com:444/", "file:///etc/hosts"] {
            let url = URL(string: text)!
            precondition(!Rules.chat(url) && !Rules.identity(url))
        }
        print("Panel geometry and navigation tests passed")
    }
}
