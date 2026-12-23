import Foundation
import Combine
import SwiftUI

struct ReleaseInfo: Equatable {
    let version: String
    let url: URL
    let notes: String?
}

@MainActor
final class UpdateChecker: ObservableObject {
    enum State: Equatable {
        case idle
        case checking
        case upToDate(current: String)
        case available(ReleaseInfo)
        case error(String)
    }

    @Published var state: State = .idle

    var currentVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0"
    }

    func check(repo: String) async {
        let trimmed = repo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.contains("/") else {
            state = .error(String(localized: "Specify a repository in owner/repo format"))
            return
        }

        state = .checking

        guard let url = URL(string: "https://api.github.com/repos/\(trimmed)/releases/latest") else {
            state = .error(String(localized: "Invalid URL"))
            return
        }

        var req = URLRequest(url: url)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                state = .error(String(localized: "No response from GitHub"))
                return
            }
            if http.statusCode == 404 {
                state = .error(String(localized: "Releases not published yet"))
                return
            }
            guard (200...299).contains(http.statusCode) else {
                state = .error(String(localized: "GitHub returned error \(http.statusCode)"))
                return
            }

            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String,
                  let html = json["html_url"] as? String,
                  let releaseURL = URL(string: html) else {
                state = .error(String(localized: "Failed to parse response"))
                return
            }

            let latest = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            let notes = json["body"] as? String

            if Self.isNewer(latest, than: currentVersion) {
                state = .available(ReleaseInfo(version: latest, url: releaseURL, notes: notes))
            } else {
                state = .upToDate(current: currentVersion)
            }
        } catch {
            state = .error(String(localized: "Network error"))
        }
    }

    nonisolated static func isNewer(_ lhs: String, than rhs: String) -> Bool {
        let a = lhs.split(separator: ".").map { Int($0) ?? 0 }
        let b = rhs.split(separator: ".").map { Int($0) ?? 0 }
        let count = max(a.count, b.count)
        for i in 0..<count {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}
