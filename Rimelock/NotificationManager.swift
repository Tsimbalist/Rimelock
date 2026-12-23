import Foundation
import SwiftUI
import Combine

enum NotificationKind: String, CaseIterable, Identifiable {
    case connectionLost
    case connectionRestored
    case instability
    case appFrozen
    case appUnfrozen
    case appKilled
    case launchBlocked
    case proxyRelaunch

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .connectionLost: return "Connection lost"
        case .connectionRestored: return "Connection restored"
        case .instability: return "Unstable connection"
        case .appFrozen: return "App frozen"
        case .appUnfrozen: return "App unfrozen"
        case .appKilled: return "App closed"
        case .launchBlocked: return "Launch blocked"
        case .proxyRelaunch: return "Relaunched via proxy"
        }
    }

    var subtitle: LocalizedStringResource {
        switch self {
        case .connectionLost:
            return "VPN or proxy dropped — protection triggered"
        case .connectionRestored:
            return "VPN or proxy is active again"
        case .instability:
            return "Connection drops frequently (3+ drops in 5 min)"
        case .appFrozen:
            return "Protected app stopped due to connection drop"
        case .appUnfrozen:
            return "Frozen app is running again"
        case .appKilled:
            return "Frozen app was closed after timeout"
        case .launchBlocked:
            return "App was launched without VPN and frozen immediately"
        case .proxyRelaunch:
            return "App was relaunched through the proxy bridge"
        }
    }

    var defaultEnabled: Bool {
        switch self {
        case .connectionLost: return true
        case .connectionRestored: return false
        case .instability: return true
        case .appFrozen: return true
        case .appUnfrozen: return false
        case .appKilled: return true
        case .launchBlocked: return true
        case .proxyRelaunch: return true
        }
    }

    var toastIcon: String {
        switch self {
        case .connectionLost: return "wifi.slash"
        case .connectionRestored: return "wifi"
        case .instability: return "exclamationmark.triangle.fill"
        case .appFrozen: return "pause.circle.fill"
        case .appUnfrozen: return "play.circle.fill"
        case .appKilled: return "xmark.circle.fill"
        case .launchBlocked: return "shield.slash.fill"
        case .proxyRelaunch: return "arrow.triangle.2.circlepath"
        }
    }

    var toastTint: Color {
        switch self {
        case .connectionLost: return .red
        case .connectionRestored: return .green
        case .instability: return .orange
        case .appFrozen: return .orange
        case .appUnfrozen: return .green
        case .appKilled: return .red
        case .launchBlocked: return .orange
        case .proxyRelaunch: return .blue
        }
    }
}

@MainActor
final class NotificationManager: ObservableObject {
    static let shared = NotificationManager()

    @Published private(set) var enabledKinds: Set<NotificationKind> = []

    private let defaults = UserDefaults.standard

    private var recentDrops: [Date] = []
    private let instabilityWindow: TimeInterval = 5 * 60
    private let instabilityThreshold = 3
    private var lastInstabilityNotification = Date.distantPast

    private init() {
        loadEnabledKinds()
    }

    // MARK: - Toggles

    func isEnabled(_ kind: NotificationKind) -> Bool {
        enabledKinds.contains(kind)
    }

    func setEnabled(_ enabled: Bool, for kind: NotificationKind) {
        if enabled {
            enabledKinds.insert(kind)
        } else {
            enabledKinds.remove(kind)
        }
        saveEnabledKinds()
    }

    private func loadEnabledKinds() {
        if let stored = defaults.array(forKey: "notificationEnabledKinds") as? [String] {
            enabledKinds = Set(stored.compactMap { NotificationKind(rawValue: $0) })
        } else {
            enabledKinds = Set(NotificationKind.allCases.filter { $0.defaultEnabled })
            saveEnabledKinds()
        }
    }

    private func saveEnabledKinds() {
        defaults.set(enabledKinds.map(\.rawValue), forKey: "notificationEnabledKinds")
    }

    // MARK: - Sending

    func notify(_ kind: NotificationKind, appName: String? = nil, detail: String? = nil) {
        guard isEnabled(kind) else { return }
        let body = buildBody(kind: kind, appName: appName, detail: detail)
        ToastManager.shared.present(
            title: String(localized: kind.title),
            message: body,
            systemImage: kind.toastIcon,
            tint: kind.toastTint
        )
    }

    func sendTestToast() {
        ToastManager.shared.present(
            title: String(localized: "Test notification"),
            message: String(localized: "This is how a notification looks in the top-left corner"),
            systemImage: "bell.fill",
            tint: .accentColor
        )
    }

    private func buildBody(kind: NotificationKind, appName: String?, detail: String?) -> String {
        switch kind {
        case .connectionLost:
            return String(localized: "VPN or proxy dropped. Protected apps are frozen.")
        case .connectionRestored:
            return String(localized: "VPN or proxy is active again. Frozen apps are resumed.")
        case .instability:
            return detail ?? String(localized: "Connection drops frequently (3+ drops in 5 min)")
        case .appFrozen:
            if let appName {
                return String(localized: "\(appName) frozen due to connection drop.")
            }
            return String(localized: "Protected app is frozen.")
        case .appUnfrozen:
            if let appName {
                return String(localized: "\(appName) is running again.")
            }
            return String(localized: "Protected app is unfrozen.")
        case .appKilled:
            if let appName {
                return String(localized: "\(appName) was closed after freeze timeout.")
            }
            return String(localized: "Frozen app was closed.")
        case .launchBlocked:
            if let appName {
                return String(localized: "\(appName) was launched without VPN and frozen.")
            }
            return String(localized: "App launch blocked.")
        case .proxyRelaunch:
            if let appName {
                return String(localized: "\(appName) was relaunched via proxy.")
            }
            return String(localized: "App was relaunched via proxy.")
        }
    }

    // MARK: - Instability

    func registerConnectionDrop() {
        let now = Date()
        recentDrops.append(now)
        recentDrops.removeAll { now.timeIntervalSince($0) > instabilityWindow }

        if recentDrops.count >= instabilityThreshold,
           now.timeIntervalSince(lastInstabilityNotification) > instabilityWindow {
            lastInstabilityNotification = now
            let minutes = Int(instabilityWindow / 60)
            notify(.instability, detail: String(localized: "\(recentDrops.count) drops in \(minutes) min"))
        }
    }
}
