import Foundation
import Darwin
import SwiftUI
import Combine

struct BridgeStats: Equatable {
    var isRunning: Bool = false
    var httpPort: UInt16 = 0
    var socksPort: UInt16 = 0
    var totalConnections: Int = 0
    var failures: Int = 0
    var lastError: String?
}

struct UpstreamConfig {
    enum Kind { case http, socks5 }

    let kind: Kind
    let host: String
    let port: UInt16
    let username: String?
    let password: String?

    init?(urlString: String) {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let comps = URLComponents(string: trimmed),
              let host = comps.host,
              let port = comps.port,
              port > 0, port <= 65535 else { return nil }

        let scheme = (comps.scheme ?? "http").lowercased()
        self.kind = scheme.hasPrefix("socks") ? .socks5 : .http
        self.host = (host == "0.0.0.0" || host == "::") ? "127.0.0.1" : host
        self.port = UInt16(port)
        self.username = comps.user?.removingPercentEncoding
        self.password = comps.password?.removingPercentEncoding
    }

    var basicAuthHeader: String? {
        guard let username, let password else { return nil }
        let raw = "\(username):\(password)"
        let b64 = Data(raw.utf8).base64EncodedString()
        return "Basic \(b64)"
    }
}

@MainActor
final class LocalProxyBridge: ObservableObject {
    static let shared = LocalProxyBridge()

    @Published private(set) var stats = BridgeStats()

    private var core: BridgeCore?
    private var activeURL: String?

    private init() {}

    func start(upstreamURL: String) {
        if stats.isRunning, activeURL == upstreamURL {
            return
        }

        guard let config = UpstreamConfig(urlString: upstreamURL) else {
            stats = BridgeStats(
                isRunning: false,
                totalConnections: stats.totalConnections,
                failures: stats.failures,
                lastError: String(localized: "Invalid proxy URL")
            )
            return
        }

        stop(clearError: false)
        activeURL = upstreamURL

        let core = BridgeCore(config: config) { [weak self] newStats in
            Task { @MainActor in
                self?.stats = newStats
            }
        }

        if core.start() {
            self.core = core
            stats = core.currentStats
        } else {
            stats = BridgeStats(
                isRunning: false,
                totalConnections: 0,
                failures: 0,
                lastError: core.lastError ?? String(localized: "Failed to start bridge")
            )
        }
    }

    func stop(clearError: Bool = true) {
        core?.stop()
        core = nil
        activeURL = nil
        stats.isRunning = false
        if clearError {
            stats.lastError = nil
        }
    }
}

// MARK: - Core (socket layer)

private final class BridgeCore {
    private let config: UpstreamConfig
    private let onStats: (BridgeStats) -> Void

    private let lock = NSLock()
    private let queue = DispatchQueue(
        label: "local.rimelock.bridge",
        qos: .utility,
        attributes: .concurrent
    )

    private var httpListener: Int32 = -1
    private var socksListener: Int32 = -1
    private var httpPort: UInt16 = 0
    private var socksPort: UInt16 = 0

    private var isStopped = false
    private var totalConnections = 0
    private var failures = 0
    private var activeFDs = Set<Int32>()

    private(set) var lastError: String?

    init(config: UpstreamConfig, onStats: @escaping (BridgeStats) -> Void) {
        self.config = config
        self.onStats = onStats
    }

    var currentStats: BridgeStats {
        lock.lock()
        defer { lock.unlock() }
        return BridgeStats(
            isRunning: !isStopped && httpListener >= 0 && socksListener >= 0,
            httpPort: httpPort,
            socksPort: socksPort,
            totalConnections: totalConnections,
            failures: failures,
            lastError: lastError
        )
    }

    func start() -> Bool {
        signal(SIGPIPE, SIG_IGN)

        guard let http = bindListener(preferred: 8410) else {
            lastError = String(localized: "Failed to bind HTTP bridge port")
            return false
        }
        guard let socks = bindListener(preferred: 8411) else {
            close(http.fd)
            lastError = String(localized: "Failed to bind SOCKS5 bridge port")
            return false
        }

        lock.lock()
        httpListener = http.fd
        socksListener = socks.fd
        httpPort = http.port
        socksPort = socks.port
        isStopped = false
        lock.unlock()

        emitStats()

        let httpThread = Thread { [weak self] in
            self?.acceptLoop(listener: http.fd, isHTTP: true)
        }
        httpThread.name = "RimelockBridgeHTTP"
        httpThread.start()

        let socksThread = Thread { [weak self] in
            self?.acceptLoop(listener: socks.fd, isHTTP: false)
        }
        socksThread.name = "RimelockBridgeSOCKS"
        socksThread.start()

        return true
    }

    func stop() {
        lock.lock()
        if isStopped {
            lock.unlock()
            return
        }
        isStopped = true
        let h = httpListener
        let s = socksListener
        httpListener = -1
        socksListener = -1
        let fds = activeFDs
        activeFDs.removeAll()
        lock.unlock()

        if h >= 0 { shutdown(h, SHUT_RDWR); close(h) }
        if s >= 0 { shutdown(s, SHUT_RDWR); close(s) }
        for fd in fds {
            shutdown(fd, SHUT_RDWR)
            close(fd)
        }

        emitStats()
    }

    private func emitStats() {
        onStats(currentStats)
    }

    private func registerFD(_ fd: Int32) {
        lock.lock()
        activeFDs.insert(fd)
        lock.unlock()
    }

    private func unregisterFD(_ fd: Int32) {
        lock.lock()
        activeFDs.remove(fd)
        lock.unlock()
    }

    private func isStopping() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return isStopped
    }

    private func bumpConnections() {
        lock.lock()
        totalConnections += 1
        lock.unlock()
    }

    private func bumpFailure() {
        lock.lock()
        failures += 1
        lock.unlock()
        emitStats()
    }

    // MARK: - Listen & Accept

    private func bindListener(preferred: UInt16) -> (fd: Int32, port: UInt16)? {
        for attempt in 0..<20 {
            let port: UInt16
            if preferred == 0 {
                port = 0
            } else {
                let candidate = Int(preferred) + attempt * 2
                if candidate > 65535 { break }
                port = UInt16(candidate)
            }

            let fd = socket(AF_INET, SOCK_STREAM, 0)
            guard fd >= 0 else { continue }

            var one: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, socklen_t(MemoryLayout<Int32>.size))

            var addr = sockaddr_in()
            addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = port.bigEndian
            inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr)

            let bindResult = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }

            if bindResult == 0 && listen(fd, 128) == 0 {
                var actualPort = port
                if actualPort == 0 {
                    var bound = sockaddr_in()
                    var len = socklen_t(MemoryLayout<sockaddr_in>.size)
                    let r = withUnsafeMutablePointer(to: &bound) {
                        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                            getsockname(fd, $0, &len)
                        }
                    }
                    if r == 0 {
                        actualPort = UInt16(bigEndian: bound.sin_port)
                    }
                }
                return (fd, actualPort)
            }
            close(fd)
        }
        return nil
    }

    private func acceptLoop(listener: Int32, isHTTP: Bool) {
        while !isStopping() {
            var addr = sockaddr()
            var len = socklen_t(MemoryLayout<sockaddr>.size)
            let client = accept(listener, &addr, &len)
            if client < 0 {
                if isStopping() { break }
                if errno == EINTR { continue }
                break
            }

            configureSocket(client)
            registerFD(client)
            bumpConnections()
            emitStats()

            queue.async { [weak self] in
                guard let self else {
                    close(client)
                    return
                }
                if isHTTP {
                    self.handleHTTPClient(client)
                } else {
                    self.handleSOCKS5Client(client)
                }
                self.unregisterFD(client)
                close(client)
            }
        }
    }

    // MARK: - HTTP Server

    private func handleHTTPClient(_ client: Int32) {
        guard let headerData = readHTTPHeaders(client),
              let headerText = String(data: headerData, encoding: .utf8) else {
            bumpFailure()
            return
        }

        let lines = headerText.components(separatedBy: "\r\n")
        guard let firstLine = lines.first else {
            bumpFailure()
            return
        }
        let parts = firstLine.split(separator: " ").map(String.init)
        guard parts.count >= 2 else {
            bumpFailure()
            return
        }

        if parts[0] == "CONNECT" {
            handleHTTPConnect(client: client, target: parts[1])
        } else {
            handlePlainHTTP(client: client, method: parts[0], urlString: parts[1], httpVersion: parts.count >= 3 ? parts[2] : "HTTP/1.1", headerText: headerText)
        }
    }

    private func handleHTTPConnect(client: Int32, target: String) {
        guard let (host, port) = parseHostPort(target) else {
            bumpFailure()
            return
        }

        guard let upstream = connectUpstream() else {
            bumpFailure()
            return
        }
        defer { unregisterFD(upstream); close(upstream) }

        switch config.kind {
        case .http:
            var req = "CONNECT \(host):\(port) HTTP/1.1\r\nHost: \(host):\(port)\r\n"
            if let auth = config.basicAuthHeader {
                req += "Proxy-Authorization: \(auth)\r\n"
            }
            req += "\r\n"

            guard writeAll(upstream, Data(req.utf8)),
                  let resp = readHTTPHeaders(upstream),
                  isHTTP200(resp) else {
                bumpFailure()
                return
            }

        case .socks5:
            guard socks5Connect(fd: upstream, host: host, port: port, username: config.username, password: config.password) else {
                bumpFailure()
                return
            }
        }

        let ok = Data("HTTP/1.1 200 Connection Established\r\n\r\n".utf8)
        guard writeAll(client, ok) else {
            bumpFailure()
            return
        }

        pump(client, upstream)
    }

    private func handlePlainHTTP(client: Int32, method: String, urlString: String, httpVersion: String, headerText: String) {
        guard let url = URL(string: urlString),
              let host = url.host else {
            bumpFailure()
            return
        }

        let port = UInt16(url.port ?? (url.scheme == "https" ? 443 : 80))

        guard let upstream = connectUpstream() else {
            bumpFailure()
            return
        }
        defer { unregisterFD(upstream); close(upstream) }

        switch config.kind {
        case .http:
            var modified = headerText
            if let auth = config.basicAuthHeader,
               !modified.lowercased().contains("proxy-authorization:") {
                if let range = modified.range(of: "\r\n\r\n", options: .backwards) {
                    modified.insert(contentsOf: "Proxy-Authorization: \(auth)\r\n", at: range.lowerBound)
                }
            }
            guard writeAll(upstream, Data(modified.utf8)) else {
                bumpFailure()
                return
            }

        case .socks5:
            guard socks5Connect(fd: upstream, host: host, port: port, username: config.username, password: config.password) else {
                bumpFailure()
                return
            }

            let path = url.path.isEmpty ? "/" : url.path
            let fullPath = url.query.map { "\(path)?\($0)" } ?? path
            let newFirstLine = "\(method) \(fullPath) \(httpVersion)"

            if let firstCRLF = headerText.range(of: "\r\n") {
                let rewritten = newFirstLine + "\r\n" + headerText[firstCRLF.upperBound...]
                guard writeAll(upstream, Data(rewritten.utf8)) else {
                    bumpFailure()
                    return
                }
            } else {
                bumpFailure()
                return
            }
        }

        pump(client, upstream)
    }

    // MARK: - SOCKS5 Server

    private func handleSOCKS5Client(_ client: Int32) {
        guard let greeting = readExact(client, 2), greeting[0] == 0x05 else {
            bumpFailure()
            return
        }

        let nMethods = Int(greeting[1])
        guard readExact(client, nMethods) != nil else {
            bumpFailure()
            return
        }

        // No auth
        guard writeAll(client, Data([0x05, 0x00])) else {
            bumpFailure()
            return
        }

        guard let reqHead = readExact(client, 4), reqHead[0] == 0x05, reqHead[1] == 0x01 else {
            bumpFailure()
            return
        }

        let atyp = reqHead[3]
        let host: String

        switch atyp {
        case 0x01:
            guard let ip = readExact(client, 4) else { bumpFailure(); return }
            host = "\(ip[0]).\(ip[1]).\(ip[2]).\(ip[3])"
        case 0x03:
            guard let lenByte = readExact(client, 1) else { bumpFailure(); return }
            let len = Int(lenByte[0])
            guard let dom = readExact(client, len), let s = String(bytes: dom, encoding: .utf8) else {
                bumpFailure()
                return
            }
            host = s
        case 0x04:
            guard let ip6 = readExact(client, 16) else { bumpFailure(); return }
            var addr = in6_addr()
            _ = withUnsafeMutableBytes(of: &addr) { dest in
                ip6.withUnsafeBytes { src in
                    memcpy(dest.baseAddress, src.baseAddress, 16)
                }
            }
            var buf = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
            inet_ntop(AF_INET6, &addr, &buf, socklen_t(INET6_ADDRSTRLEN))
            host = String(cString: buf)
        default:
            bumpFailure()
            return
        }

        guard let portBytes = readExact(client, 2) else {
            bumpFailure()
            return
        }
        let port = UInt16(portBytes[0]) << 8 | UInt16(portBytes[1])

        guard let upstream = connectUpstream() else {
            bumpFailure()
            return
        }
        defer { unregisterFD(upstream); close(upstream) }

        switch config.kind {
        case .socks5:
            guard socks5Connect(fd: upstream, host: host, port: port, username: config.username, password: config.password) else {
                bumpFailure()
                return
            }

        case .http:
            var req = "CONNECT \(host):\(port) HTTP/1.1\r\nHost: \(host):\(port)\r\n"
            if let auth = config.basicAuthHeader {
                req += "Proxy-Authorization: \(auth)\r\n"
            }
            req += "\r\n"

            guard writeAll(upstream, Data(req.utf8)),
                  let resp = readHTTPHeaders(upstream),
                  isHTTP200(resp) else {
                bumpFailure()
                return
            }
        }

        // SOCKS5 success reply
        let reply: [UInt8] = [0x05, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00]
        guard writeAll(client, Data(reply)) else {
            bumpFailure()
            return
        }

        pump(client, upstream)
    }

    // MARK: - Upstream Connect & SOCKS5 Client

    private func connectUpstream() -> Int32? {
        let fd = connectWithTimeout(host: config.host, port: config.port, timeoutSec: 3)
        guard fd >= 0 else { return nil }
        configureSocket(fd)
        registerFD(fd)
        return fd
    }

    private func connectWithTimeout(host: String, port: UInt16, timeoutSec: Int) -> Int32 {
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM

        var res: UnsafeMutablePointer<addrinfo>?
        let status = getaddrinfo(host, String(port), &hints, &res)
        guard status == 0, let first = res else { return -1 }
        defer { freeaddrinfo(res) }

        var ptr: UnsafeMutablePointer<addrinfo>? = first
        while let ai = ptr {
            let fd = socket(ai.pointee.ai_family, ai.pointee.ai_socktype, ai.pointee.ai_protocol)
            if fd >= 0 {
                var one: Int32 = 1
                setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))

                let flags = fcntl(fd, F_GETFL, 0)
                _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)

                let r = connect(fd, ai.pointee.ai_addr, ai.pointee.ai_addrlen)
                if r == 0 {
                    _ = fcntl(fd, F_SETFL, flags)
                    return fd
                }

                if errno == EINPROGRESS {
                    var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
                    let pr = poll(&pfd, 1, Int32(timeoutSec * 1000))
                    if pr > 0 {
                        var soErr: Int32 = 0
                        var len = socklen_t(MemoryLayout<Int32>.size)
                        getsockopt(fd, SOL_SOCKET, SO_ERROR, &soErr, &len)
                        if soErr == 0 {
                            _ = fcntl(fd, F_SETFL, flags)
                            return fd
                        }
                    }
                }
                close(fd)
            }
            ptr = ai.pointee.ai_next
        }
        return -1
    }

    private func socks5Connect(fd: Int32, host: String, port: UInt16, username: String?, password: String?) -> Bool {
        let hasAuth = (username != nil && password != nil)
        let greeting: [UInt8] = hasAuth ? [0x05, 0x02, 0x00, 0x02] : [0x05, 0x01, 0x00]
        guard writeAll(fd, Data(greeting)) else { return false }

        guard let resp = readExact(fd, 2), resp[0] == 0x05 else { return false }
        let method = resp[1]

        if method == 0x02 {
            guard let u = username, let p = password else { return false }
            let uBytes = Array(u.utf8)
            let pBytes = Array(p.utf8)
            guard uBytes.count <= 255, pBytes.count <= 255 else { return false }

            var authReq: [UInt8] = [0x01, UInt8(uBytes.count)]
            authReq.append(contentsOf: uBytes)
            authReq.append(UInt8(pBytes.count))
            authReq.append(contentsOf: pBytes)

            guard writeAll(fd, Data(authReq)) else { return false }
            guard let authResp = readExact(fd, 2), authResp[0] == 0x01, authResp[1] == 0x00 else { return false }
        } else if method == 0xFF {
            return false
        } else if method != 0x00 {
            return false
        }

        var req: [UInt8] = [0x05, 0x01, 0x00]

        var ipv4 = in_addr()
        var ipv6 = in6_addr()

        if inet_pton(AF_INET, host, &ipv4) == 1 {
            req.append(0x01)
            withUnsafeBytes(of: &ipv4) { req.append(contentsOf: $0) }
        } else if inet_pton(AF_INET6, host, &ipv6) == 1 {
            req.append(0x04)
            withUnsafeBytes(of: &ipv6) { req.append(contentsOf: $0) }
        } else {
            let hBytes = Array(host.utf8)
            guard hBytes.count <= 255 else { return false }
            req.append(0x03)
            req.append(UInt8(hBytes.count))
            req.append(contentsOf: hBytes)
        }

        req.append(UInt8(port >> 8))
        req.append(UInt8(port & 0xff))

        guard writeAll(fd, Data(req)) else { return false }

        guard let rep = readExact(fd, 4), rep[0] == 0x05, rep[1] == 0x00 else { return false }
        let atyp = rep[3]

        let addrLen: Int
        switch atyp {
        case 0x01:
            addrLen = 4
        case 0x03:
            guard let lenByte = readExact(fd, 1) else { return false }
            addrLen = Int(lenByte[0])
        case 0x04:
            addrLen = 16
        default:
            return false
        }

        guard readExact(fd, addrLen + 2) != nil else { return false }
        return true
    }

    // MARK: - Pump & Helpers

    private func pump(_ fdA: Int32, _ fdB: Int32) {
        var buf = [UInt8](repeating: 0, count: 16384)
        var aOpen = true
        var bOpen = true

        while aOpen || bOpen {
            var fds: [pollfd] = []
            var idxA: Int?
            var idxB: Int?

            if aOpen {
                idxA = fds.count
                fds.append(pollfd(fd: fdA, events: Int16(POLLIN), revents: 0))
            }
            if bOpen {
                idxB = fds.count
                fds.append(pollfd(fd: fdB, events: Int16(POLLIN), revents: 0))
            }
            if fds.isEmpty { break }

            let r = poll(&fds, nfds_t(fds.count), 120000)
            if r < 0 {
                if errno == EINTR { continue }
                break
            }
            if r == 0 { break }

            if let i = idxA {
                let rev = fds[i].revents
                if (rev & Int16(POLLIN)) != 0 {
                    let n = recv(fdA, &buf, buf.count, 0)
                    if n > 0 {
                        if !writeAll(fdB, Data(buf[0..<n])) { break }
                    } else if n == 0 {
                        shutdown(fdB, SHUT_WR)
                        aOpen = false
                    } else if errno != EINTR {
                        break
                    }
                } else if (rev & Int16(POLLERR | POLLHUP | POLLNVAL)) != 0 {
                    break
                }
            }

            if let i = idxB {
                let rev = fds[i].revents
                if (rev & Int16(POLLIN)) != 0 {
                    let n = recv(fdB, &buf, buf.count, 0)
                    if n > 0 {
                        if !writeAll(fdA, Data(buf[0..<n])) { break }
                    } else if n == 0 {
                        shutdown(fdA, SHUT_WR)
                        bOpen = false
                    } else if errno != EINTR {
                        break
                    }
                } else if (rev & Int16(POLLERR | POLLHUP | POLLNVAL)) != 0 {
                    break
                }
            }
        }
    }

    private func configureSocket(_ fd: Int32) {
        var one: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))

        var tv = timeval(tv_sec: 15, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
    }

    private func readHTTPHeaders(_ fd: Int32) -> Data? {
        var data = Data()
        var byte: UInt8 = 0

        while data.count < 65536 {
            let n = recv(fd, &byte, 1, 0)
            if n == 1 {
                data.append(byte)
                if data.count >= 4 && data.suffix(4) == Data([13, 10, 13, 10]) {
                    return data
                }
            } else if n < 0 && errno == EINTR {
                continue
            } else {
                return nil
            }
        }
        return nil
    }

    private func readExact(_ fd: Int32, _ count: Int) -> [UInt8]? {
        guard count > 0 else { return [] }
        var buf = [UInt8](repeating: 0, count: count)
        var got = 0

        while got < count {
            let n = buf.withUnsafeMutableBytes { raw -> Int in
                recv(fd, raw.baseAddress!.advanced(by: got), count - got, 0)
            }
            if n > 0 {
                got += n
            } else if n < 0 && errno == EINTR {
                continue
            } else {
                return nil
            }
        }
        return buf
    }

    private func writeAll(_ fd: Int32, _ data: Data) -> Bool {
        data.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.baseAddress else { return true }
            var sent = 0
            let total = rawBuf.count

            while sent < total {
                let n = send(fd, base.advanced(by: sent), total - sent, 0)
                if n > 0 {
                    sent += n
                } else if n < 0 && errno == EINTR {
                    continue
                } else {
                    return false
                }
            }
            return true
        }
    }

    private func isHTTP200(_ data: Data) -> Bool {
        guard let str = String(data: data, encoding: .utf8),
              let firstLine = str.components(separatedBy: "\r\n").first else { return false }
        return firstLine.contains(" 200")
    }

    private func parseHostPort(_ target: String) -> (String, UInt16)? {
        if target.hasPrefix("[") {
            guard let closeIdx = target.firstIndex(of: "]") else { return nil }
            let host = String(target[target.index(after: target.startIndex)..<closeIdx])
            let rest = target[target.index(after: closeIdx)...]
            guard rest.hasPrefix(":") else { return nil }
            let portStr = rest.dropFirst()
            guard let port = UInt16(portStr), port > 0 else { return nil }
            return (host, port)
        }

        guard let colon = target.lastIndex(of: ":") else { return nil }
        let host = String(target[..<colon])
        let portStr = target[target.index(after: colon)...]
        guard !host.isEmpty, let port = UInt16(portStr), port > 0 else { return nil }
        return (host, port)
    }
}
