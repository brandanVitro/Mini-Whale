import AppKit
import IOKit.ps

@MainActor
final class Awake {
    typealias Phase = PanelState.Phase
    var snapshot: PanelState { PanelState(phase: phase, message: message, battery: battery) }
    private static let pendingKey = "MiniWhaleSleepOverridePending"
    private(set) var phase: Phase = .off
    private(set) var message: String?
    private(set) var battery: Battery?
    var changed: (() -> Void)?
    private var watcher: CFRunLoopSource?
    private var visible = false
    private var session: PowerSession?
    private var task: Process?
    private var startup: Timer?
    private var batteryLost = false

    init() {
        if UserDefaults.standard.bool(forKey: Self.pendingKey) { checkForRecovery() }
    }

    func setVisible(_ value: Bool) {
        visible = value
        watchIfNeeded()
        if visible { refresh() }
    }

    private func watchIfNeeded() {
        let needed = visible || phase == .on || phase == .starting
        if needed && watcher == nil {
            let context = Unmanaged.passUnretained(self).toOpaque()
            watcher = IOPSNotificationCreateRunLoopSource({ context in
                guard let context else { return }
                let instance = Unmanaged<Awake>.fromOpaque(context).takeUnretainedValue()
                DispatchQueue.main.async { instance.refresh() }
            }, context)?.takeRetainedValue()
            if let watcher { CFRunLoopAddSource(CFRunLoopGetMain(), watcher, .commonModes) }
        } else if !needed, let watcher {
            CFRunLoopSourceInvalidate(watcher)
            self.watcher = nil
        }
    }

    private func refresh() {
        let previous = battery
        battery = Battery.read()
        if phase == .on || phase == .starting, battery?.safeToStart != true {
            batteryLost = battery == nil
            stop()
        } else if battery != previous { changed?() }
    }

    func toggle() {
        switch phase {
        case .on: stop()
        case .off:
            refresh()
            guard battery?.safeToStart == true else { return }
            authorize(repair: false)
        case .recovery: authorize(repair: true)
        default: break
        }
    }

    private func authorize(repair: Bool) {
        let guardSession = PowerSession()
        let process = Process()
        let results = Pipe()
        guard repair || mkdir(guardSession.lease, 0o700) == 0 else {
            message = "Couldn’t start the battery monitor."
            changed?()
            return
        }
        session = guardSession
        phase = repair ? .repairing : .starting
        batteryLost = false
        message = nil
        watchIfNeeded()
        changed?()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", guardSession.appleScript(repair: repair)]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = results
        process.standardError = results
        process.terminationHandler = { [weak self] proc in
            let data = results.fileHandleForReading.readDataToEndOfFile()
            let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            DispatchQueue.main.async { self?.finished(text, repair: repair, success: proc.terminationStatus == 0) }
        }
        do {
            task = process
            try process.run()
            if !repair {
                let timer = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.checkReady() }
                }
                startup = timer
                RunLoop.main.add(timer, forMode: .common)
            }
        } catch {
            finished("failed", repair: repair, success: false)
        }
    }

    private func checkReady() {
        guard let session, phase == .starting, FileManager.default.fileExists(atPath: session.ready) else { return }
        startup?.invalidate()
        startup = nil
        UserDefaults.standard.set(true, forKey: Self.pendingKey)
        phase = .on
        refresh()
        changed?()
    }

    private func stop() {
        guard let session, phase == .on || phase == .starting else { return }
        startup?.invalidate()
        startup = nil
        if rmdir(session.lease) != 0 && errno != ENOENT {
            message = "Couldn’t stop. Quit Mini to release sleep."
            changed?()
            return
        }
        phase = .stopping
        watchIfNeeded()
        changed?()
    }

    private func checkForRecovery() {
        let check = Process()
        let output = Pipe()
        check.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        check.arguments = ["-g"]
        check.standardOutput = output
        guard (try? check.run()) != nil else { phase = .recovery; return }
        let settings = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        check.waitUntilExit()
        let override = settings.split(separator: "\n").contains { line in
            let parts = line.split(whereSeparator: { $0.isWhitespace })
            return parts.first == "SleepDisabled" && parts.last == "1"
        }
        if override || check.terminationStatus != 0 || !settings.contains("System-wide power settings") {
            phase = .recovery
            message = "Check the system sleep setting."
        } else {
            phase = .off
            UserDefaults.standard.removeObject(forKey: Self.pendingKey)
        }
    }

    private func finished(_ result: String, repair: Bool, success: Bool) {
        startup?.invalidate()
        startup = nil
        if let session { rmdir(session.lease) }
        session = nil
        task = nil
        phase = .off
        switch result {
        case "reserve": message = "Ended at the 15% reserve."
        case "low": message = "Charge above 15% to start."
        case "unknown": message = "Stopped. Battery data unavailable."
        case "changed": message = "The system sleep setting changed."
        case "conflict": message = "Sleep is already disabled elsewhere."
        case "stopped": message = batteryLost ? "Stopped. Battery data unavailable." : nil
        case "restored": message = "Normal sleep restored."
        case "sleepFailed": message = "Sleep was restored, but macOS declined sleep."
        case "denied", "unreadable": message = "macOS couldn’t verify the sleep setting."
        default:
            message = result.contains("-128") ? "Permission canceled." : "Couldn’t confirm the sleep setting."
        }
        if !success || result.contains("restoreFailed") || (repair && result != "restored") {
            if UserDefaults.standard.bool(forKey: Self.pendingKey) || result.contains("restoreFailed") || repair {
                checkForRecovery()
            }
        } else {
            UserDefaults.standard.removeObject(forKey: Self.pendingKey)
        }
        battery = Battery.read()
        watchIfNeeded()
        changed?()
    }

    func shutdown() {
        if let session { rmdir(session.lease) }
        if let watcher { CFRunLoopSourceInvalidate(watcher) }
    }
}
