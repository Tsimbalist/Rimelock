import Foundation

enum TerminateSource {
    case timeout
    case manual
}

final class FreezeManager {
    private var frozen: [String: pid_t] = [:]
    private var timers: [String: DispatchWorkItem] = [:]
    private var timeout: TimeInterval
    private let lock = NSLock()
    var onTerminate: ((String, TerminateSource) -> Void)?

    init(timeout: TimeInterval) {
        self.timeout = timeout
    }

    func updateTimeout(_ newTimeout: TimeInterval) {
        lock.lock()
        timeout = newTimeout
        lock.unlock()
    }

    @discardableResult
    func freeze(bundleID: String, pid: pid_t) -> Bool {
        lock.lock()
        if frozen[bundleID] != nil {
            lock.unlock()
            return true
        }
        let currentTimeout = timeout
        lock.unlock()

        guard kill(pid, 0) == 0 || errno == EPERM else {
            NSLog("Rimelock: process \(pid) for \(bundleID) not found")
            return false
        }

        if kill(pid, SIGSTOP) != 0 {
            NSLog("Rimelock: SIGSTOP failed for \(bundleID): errno=\(errno)")
            return false
        }

        lock.lock()
        frozen[bundleID] = pid
        let work = DispatchWorkItem { [weak self] in
            self?.terminate(bundleID: bundleID, pid: pid, source: .timeout)
        }
        timers[bundleID]?.cancel()
        timers[bundleID] = work
        lock.unlock()

        DispatchQueue.main.asyncAfter(deadline: .now() + currentTimeout, execute: work)
        return true
    }

    func unfreeze(bundleID: String) {
        lock.lock()
        guard let pid = frozen[bundleID] else {
            lock.unlock()
            return
        }
        timers[bundleID]?.cancel()
        timers[bundleID] = nil
        frozen[bundleID] = nil
        lock.unlock()

        if kill(pid, SIGCONT) != 0 {
            NSLog("Rimelock: SIGCONT failed for \(bundleID): errno=\(errno)")
        }
    }

    func terminate(bundleID: String, pid: pid_t, source: TerminateSource = .manual) {
        lock.lock()
        timers[bundleID]?.cancel()
        timers[bundleID] = nil
        let wasFrozen = frozen.removeValue(forKey: bundleID) != nil
        lock.unlock()

        if wasFrozen || kill(pid, 0) == 0 || errno == EPERM {
            kill(pid, SIGCONT)
            kill(pid, SIGTERM)

            DispatchQueue.global().asyncAfter(deadline: .now() + 1.5) {
                if kill(pid, 0) == 0 {
                    kill(pid, SIGKILL)
                }
            }
        }

        DispatchQueue.main.async { [weak self] in
            self?.onTerminate?(bundleID, source)
        }
    }

    func isFrozen(_ bundleID: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return frozen[bundleID] != nil
    }

    func frozenPID(for bundleID: String) -> pid_t? {
        lock.lock()
        defer { lock.unlock() }
        return frozen[bundleID]
    }
}
