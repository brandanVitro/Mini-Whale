import Foundation
import IOKit.ps

struct Battery: Codable, Equatable {
    let percent: Int
    let pluggedIn: Bool
    var charging = false
    static let reserve = 15
    var safeToStart: Bool { (Self.reserve + 1...100).contains(percent) }

    static func read() -> Battery? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let remaining = d[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = d[kIOPSMaxCapacityKey] as? Int, maximum > 0, remaining >= 0, remaining <= maximum,
                  let state = d[kIOPSPowerSourceStateKey] as? String else { continue }
            return Battery(percent: remaining * 100 / maximum, pluggedIn: state == kIOPSACPowerValue,
                           charging: d[kIOPSIsChargingKey] as? Bool ?? false)
        }
        return nil
    }
}
