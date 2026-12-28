import Foundation

struct ChargeLimit: Decodable, Equatable {
    let values: [Int]
    let limit: Int
    let mode: Int
    static let supported = [80, 85, 90, 95, 100]

    static func verified(_ data: Data, requested: Int?) -> ChargeLimit? {
        guard let result = try? JSONDecoder().decode(Self.self, from: data),
              result.values.count > 1, result.values.last == 100,
              result.values == supported.filter({ result.values.contains($0) }),
              result.values.contains(result.limit),
              requested == nil || (requested == result.limit && (result.mode == 1 || result.limit == 100)) else {
            return nil
        }
        return result
    }

    var description: String {
        if mode == 3 { return "Temporarily overridden in macOS." }
        if limit == 100 { return "No manual limit. Optimized charging may still pause charging." }
        if mode != 1 { return "Limit paused. Check Battery Settings." }
        return "macOS may occasionally charge to 100% to keep battery readings accurate."
    }

    // Called on demand, off the UI thread. No timer, login service or resident charge manager.
    static func request(_ target: Int?, completion: @escaping @MainActor (ChargeLimit?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let result = fetch(target)
            DispatchQueue.main.async { completion(result) }
        }
    }

    static func fetch(_ target: Int?) -> ChargeLimit? {
        guard target.map(supported.contains) ?? true else { return nil }
        let tool = Process()
        #if CHAT_HELPER
        tool.executableURL = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("ChargeControl")
        #else
        tool.executableURL = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/ChargeControl")
        #endif
        tool.arguments = [target.map(String.init) ?? "read"]
        let output = Pipe()
        tool.standardOutput = output
        tool.standardInput = FileHandle.nullDevice
        tool.standardError = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        tool.terminationHandler = { _ in finished.signal() }
        do { try tool.run() } catch { return nil }
        guard finished.wait(timeout: .now() + 6) == .success else {
            if tool.isRunning { tool.terminate() }
            return nil
        }
        guard tool.terminationStatus == 0 else { return nil }
        return verified(output.fileHandleForReading.readDataToEndOfFile(), requested: target)
    }
}
