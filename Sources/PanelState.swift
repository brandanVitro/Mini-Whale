import Foundation

// The launcher owns the sleep guard. The chat window only receives status
// while the user has the native controls open.
struct PanelState: Codable, Equatable {
    enum Phase: String, Codable { case off, starting, on, stopping, recovery, repairing }
    let phase: Phase
    let message: String?
    let battery: Battery?
    var outline = false

    static let empty = PanelState(phase: .off, message: nil, battery: nil)
}

enum ChatEvent: UInt8 {
    case panel = 80, window = 87, hidden = 72, quit = 81
    case blueIcon = 66, outlineIcon = 79
    case openTools = 84, closeTools = 68
    case startAwake = 65, stopAwake = 83, restoreSleep = 82
    #if TESTING
    case passed = 89
    #endif
}
