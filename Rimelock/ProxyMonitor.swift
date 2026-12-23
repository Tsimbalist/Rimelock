import Foundation
import Network

final class ProxyMonitor {
    private var timer: Timer?
    private let interval: TimeInterval = 0.5
    private let connectTimeout: TimeInterval = 0.5
    private let threshold = 2
    private let onChange: (Bool) -> Void

    private let stateQueue = DispatchQueue(label: "local.rimelock.proxy-monitor")
    private var fails = 0
    private var last: Bool?
    private var inFlight = false
    private var generation = 0

    init(onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
    }

    func start(url: String) {
        stop()

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.timer = Timer.scheduledTimer(
                withTimeInterval: self.interval,
                repeats: true
            ) { [weak self] _ in
                self?.check(url: url)
            }
        }

        check(url: url)
    }

    func stop() {
        DispatchQueue.main.async { [weak self] in
            self?.timer?.invalidate()
            self?.timer = nil
        }

        stateQueue.async { [weak self] in
            guard let self else { return }
            self.fails = 0
            self.last = nil
            self.inFlight = false
            self.generation += 1
        }
    }

    private func check(url: String) {
        stateQueue.async { [weak self] in
            guard let self else { return }
            guard !self.inFlight else { return }
            self.inFlight = true
            let gen = self.generation

            guard let (host, port) = self.parse(url) else {
                self.inFlight = false
                self.handleResult(alive: false, generation: gen)
                return
            }

            let conn = NWConnection(
                host: NWEndpoint.Host(host),
                port: NWEndpoint.Port(integerLiteral: UInt16(port)),
                using: .tcp
            )

            let once = OnceFlag()
            let finish: (Bool) -> Void = { [weak self] alive in
                guard once.trySet() else { return }
                conn.cancel()
                guard let self else { return }
                self.stateQueue.async {
                    self.inFlight = false
                    self.handleResult(alive: alive, generation: gen)
                }
            }

            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    finish(true)
                case .failed, .waiting:
                    finish(false)
                default:
                    break
                }
            }

            conn.start(queue: .global(qos: .utility))

            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + self.connectTimeout) {
                finish(false)
            }
        }
    }

    // Called only on stateQueue
    private func handleResult(alive: Bool, generation: Int) {
        guard generation == self.generation else { return }

        if alive {
            fails = 0
        } else {
            fails += 1
        }

        let up = fails < threshold
        guard up != last else { return }
        last = up

        DispatchQueue.main.async { [weak self] in
            self?.onChange(up)
        }
    }

    private func parse(_ url: String) -> (String, Int)? {
        guard let u = URL(string: url), var h = u.host else { return nil }
        if h == "0.0.0.0" || h == "::" { h = "127.0.0.1" }
        let p = u.port ?? (u.scheme == "socks5" ? 1080 : 8080)
        return (h, p)
    }
}

private final class OnceFlag {
    private let lock = NSLock()
    private var value = false

    func trySet() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if value { return false }
        value = true
        return true
    }
}
