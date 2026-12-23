import Foundation

final class Settings {
    static let shared = Settings()
    private let d = UserDefaults.standard
    
    var enabled: Bool {
        get { d.object(forKey: "enabled") as? Bool ?? true }
        set { d.set(newValue, forKey: "enabled") }
    }
    var mode: RimelockMode {
        get { RimelockMode(rawValue: d.string(forKey: "mode") ?? "tun") ?? .tun }
        set { d.set(newValue.rawValue, forKey: "mode") }
    }
    var proxyURL: String {
        get { d.string(forKey: "proxyURL") ?? "socks5://127.0.0.1:1080" }
        set { d.set(newValue, forKey: "proxyURL") }
    }
    var freezeTimeout: TimeInterval {
        get { d.object(forKey: "freezeTimeout") as? TimeInterval ?? 60 }
        set { d.set(newValue, forKey: "freezeTimeout") }
    }
    var protectedApps: [ProtectedApp] {
        get {
            guard let data = d.data(forKey: "protectedApps"),
                  let apps = try? JSONDecoder().decode([ProtectedApp].self, from: data) else { return [] }
            return apps
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) { d.set(data, forKey: "protectedApps") }
        }
    }
}
