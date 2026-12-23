import Foundation

enum RimelockMode: String, Codable { case tun, proxy }
enum ConnectionStatus: Equatable { case up, down, unknown }

struct ProtectedApp: Codable, Identifiable, Hashable {
    var id: String { bundleID }
    var bundleID: String
    var name: String
}
