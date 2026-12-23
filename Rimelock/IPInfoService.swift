import Foundation
import CFNetwork
import Combine
import SwiftUI

struct IPInfo: Equatable {
    let ip: String
    let countryCode: String?

    var countryName: String? {
        guard let code = countryCode, code.count == 2 else { return nil }
        return Locale.current.localizedString(forRegionCode: code.uppercased())
    }

    var flag: String {
        guard let code = countryCode?.uppercased(), code.count == 2 else { return "🌐" }
        var result = ""
        for scalar in code.unicodeScalars {
            guard scalar.value >= 65, scalar.value <= 90 else { return "🌐" }
            let base: UInt32 = 0x1F1E6
            let value = base + (scalar.value - 65)
            guard let regional = UnicodeScalar(value) else { return "🌐" }
            result.unicodeScalars.append(regional)
        }
        return result
    }
}

@MainActor
final class IPInfoService: ObservableObject {
    static let shared = IPInfoService()

    @Published private(set) var info: IPInfo?
    @Published private(set) var isLoading = false
    @Published private(set) var lastError: String?

    private var currentTask: Task<Void, Never>?

    private init() {}

    func clear() {
        currentTask?.cancel()
        currentTask = nil
        info = nil
        isLoading = false
        lastError = nil
    }

    func refresh(mode: RimelockMode, proxyURL: String, bridgeHTTPPort: UInt16?) {
        currentTask?.cancel()
        currentTask = nil
        lastError = nil

        let session: URLSession
        if mode == .proxy {
            guard let port = bridgeHTTPPort, port > 0 else {
                info = nil
                isLoading = false
                lastError = String(localized: "Proxy bridge is not running")
                return
            }
            session = Self.makeProxySession(httpPort: port)
        } else {
            session = Self.makeDirectSession()
        }

        isLoading = true

        currentTask = Task { [weak self] in
            defer { session.invalidateAndCancel() }
            do {
                let result = try await Self.fetchIP(using: session)
                if Task.isCancelled { return }
                await MainActor.run {
                    guard let self else { return }
                    self.info = result
                    self.isLoading = false
                    self.lastError = nil
                }
            } catch {
                if Task.isCancelled { return }
                await MainActor.run {
                    guard let self else { return }
                    self.isLoading = false
                    self.lastError = String(localized: "Could not determine IP")
                }
            }
        }
    }

    // MARK: - Sessions

    private static func makeDirectSession() -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 6
        cfg.timeoutIntervalForResource = 8
        cfg.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        return URLSession(configuration: cfg)
    }

    private static func makeProxySession(httpPort: UInt16) -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 6
        cfg.timeoutIntervalForResource = 8
        cfg.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        cfg.connectionProxyDictionary = [
            kCFNetworkProxiesHTTPEnable as String: 1,
            kCFNetworkProxiesHTTPProxy as String: "127.0.0.1",
            kCFNetworkProxiesHTTPPort as String: Int(httpPort),
            kCFNetworkProxiesHTTPSEnable as String: 1,
            kCFNetworkProxiesHTTPSProxy as String: "127.0.0.1",
            kCFNetworkProxiesHTTPSPort as String: Int(httpPort)
        ]
        return URLSession(configuration: cfg)
    }

    // MARK: - Fetch

    private static func fetchIP(using session: URLSession) async throws -> IPInfo {
        if let info = try? await fetchCountryIs(session: session) {
            return info
        }
        return try await fetchIPWhoIs(session: session)
    }

    private static func fetchCountryIs(session: URLSession) async throws -> IPInfo {
        guard let url = URL(string: "https://api.country.is/") else {
            throw URLError(.badURL)
        }
        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ip = json["ip"] as? String else {
            throw URLError(.cannotParseResponse)
        }

        let country = (json["country"] as? String)?.uppercased()
        return IPInfo(ip: ip, countryCode: country)
    }

    private static func fetchIPWhoIs(session: URLSession) async throws -> IPInfo {
        guard let url = URL(string: "https://ipwho.is/") else {
            throw URLError(.badURL)
        }
        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw URLError(.cannotParseResponse)
        }

        if let success = json["success"] as? Bool, !success {
            throw URLError(.cannotParseResponse)
        }

        guard let ip = json["ip"] as? String else {
            throw URLError(.cannotParseResponse)
        }

        let code = (json["country_code"] as? String)?.uppercased()
        return IPInfo(ip: ip, countryCode: code)
    }
}
