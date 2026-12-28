import Foundation
import CoreGraphics

enum Rules {
    static let home = URL(string: "https://chat.deepseek.com/")!

    static func chat(_ url: URL) -> Bool {
        url.scheme == "https" && url.host?.lowercased() == home.host && (url.port ?? 443) == 443
    }

    static func identity(_ url: URL) -> Bool {
        guard url.scheme == "https", (url.port ?? 443) == 443, let host = url.host?.lowercased() else { return false }
        return ["accounts.google.com", "appleid.apple.com", "account.apple.com", "idmsa.apple.com", "auth.deepseek.com"].contains(host)
    }

    static func panel(visible: CGRect, x: CGFloat, y: CGFloat) -> CGRect {
        let area = visible.insetBy(dx: 8, dy: 8)
        let width = min(area.width, 464)
        let height = min(area.height, 658)
        let left = min(max(x - width / 2, area.minX), area.maxX - width)
        let top = max(area.minY + height, min(y - 7, area.maxY))
        return CGRect(x: left, y: top - height, width: width, height: height).integral
    }
}
