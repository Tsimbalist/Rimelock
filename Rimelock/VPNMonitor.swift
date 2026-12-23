import Foundation
import SystemConfiguration

final class VPNMonitor {
    private var store: SCDynamicStore?
    private var source: CFRunLoopSource?
    private let onChange: (Bool) -> Void
    private var last: Bool?
    private let checkQueue = DispatchQueue(label: "local.rimelock.vpn-monitor", qos: .utility)

    init(onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
    }

    func start() {
        var ctx = SCDynamicStoreContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        let cb: SCDynamicStoreCallBack = { _, _, info in
            guard let info else { return }
            let monitor = Unmanaged<VPNMonitor>.fromOpaque(info).takeUnretainedValue()
            monitor.scheduleCheck()
        }

        if let store = SCDynamicStoreCreate(nil, "RimelockVPNMonitor" as CFString, cb, &ctx) {
            self.store = store
            let keys = [
                "State:/Network/Global/IPv4",
                "State:/Network/Global/IPv6"
            ] as CFArray
            SCDynamicStoreSetNotificationKeys(store, keys, nil)

            if let source = SCDynamicStoreCreateRunLoopSource(nil, store, 0) {
                self.source = source
                CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
            }
        }

        scheduleCheck()
    }

    func stop() {
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .defaultMode)
        }
        source = nil
        store = nil
    }

    func recheck() {
        scheduleCheck()
    }

    private func scheduleCheck() {
        checkQueue.async { [weak self] in
            guard let self else { return }
            let up = self.isDefaultRouteThroughTun()
            if up != self.last {
                self.last = up
                DispatchQueue.main.async {
                    self.onChange(up)
                }
            }
        }
    }

    private func isDefaultRouteThroughTun() -> Bool {
        // Primary check: which interface is used by the default route
        if let iface = defaultRouteInterface(), iface.hasPrefix("utun") {
            return true
        }

        // Fallback check via SCDynamicStore
        if let store = SCDynamicStoreCreate(nil, "ks-check" as CFString, nil, nil),
           let dict = SCDynamicStoreCopyValue(store, "State:/Network/Global/IPv4" as CFString) as? [String: Any],
           let iface = dict["PrimaryInterface"] as? String,
           iface.hasPrefix("utun") {
            return true
        }

        return false
    }

    private func defaultRouteInterface() -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/sbin/route")
        process.arguments = ["-n", "get", "default"]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()

        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let output = String(data: data, encoding: .utf8) else { return nil }

            for line in output.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("interface:") {
                    return trimmed
                        .replacingOccurrences(of: "interface:", with: "")
                        .trimmingCharacters(in: .whitespaces)
                }
            }
        } catch {
            NSLog("Rimelock: route check failed: \(error)")
        }
        return nil
    }
}
