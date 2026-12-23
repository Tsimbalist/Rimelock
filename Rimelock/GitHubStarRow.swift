import SwiftUI
import AppKit

struct GitHubMark: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 12, y: 0.297))
        p.addCurve(to: CGPoint(x: 0, y: 12.297),
                   control1: CGPoint(x: 5.37, y: 0.297),
                   control2: CGPoint(x: 0, y: 5.67))
        p.addCurve(to: CGPoint(x: 8.205, y: 23.682),
                   control1: CGPoint(x: 0, y: 17.6),
                   control2: CGPoint(x: 3.438, y: 22.097))
        p.addCurve(to: CGPoint(x: 9.025, y: 23.105),
                   control1: CGPoint(x: 8.805, y: 23.795),
                   control2: CGPoint(x: 9.025, y: 23.424))
        p.addCurve(to: CGPoint(x: 9.01, y: 21.065),
                   control1: CGPoint(x: 9.025, y: 22.82),
                   control2: CGPoint(x: 9.015, y: 22.065))
        p.addCurve(to: CGPoint(x: 4.968, y: 19.455),
                   control1: CGPoint(x: 5.672, y: 21.789),
                   control2: CGPoint(x: 4.968, y: 19.455))
        p.addCurve(to: CGPoint(x: 3.633, y: 17.7),
                   control1: CGPoint(x: 4.422, y: 18.07),
                   control2: CGPoint(x: 3.633, y: 17.7))
        p.addCurve(to: CGPoint(x: 3.717, y: 16.971),
                   control1: CGPoint(x: 2.546, y: 16.956),
                   control2: CGPoint(x: 3.717, y: 16.971))
        p.addCurve(to: CGPoint(x: 5.555, y: 18.207),
                   control1: CGPoint(x: 4.922, y: 17.055),
                   control2: CGPoint(x: 5.555, y: 18.207))
        p.addCurve(to: CGPoint(x: 9.05, y: 19.205),
                   control1: CGPoint(x: 6.625, y: 20.042),
                   control2: CGPoint(x: 8.364, y: 19.512))
        p.addCurve(to: CGPoint(x: 9.81, y: 17.6),
                   control1: CGPoint(x: 9.158, y: 18.429),
                   control2: CGPoint(x: 9.467, y: 17.9))
        p.addCurve(to: CGPoint(x: 4.344, y: 11.67),
                   control1: CGPoint(x: 7.145, y: 17.3),
                   control2: CGPoint(x: 4.344, y: 16.268))
        p.addCurve(to: CGPoint(x: 5.579, y: 8.45),
                   control1: CGPoint(x: 4.344, y: 10.36),
                   control2: CGPoint(x: 4.809, y: 9.29))
        p.addCurve(to: CGPoint(x: 5.684, y: 5.274),
                   control1: CGPoint(x: 5.444, y: 8.147),
                   control2: CGPoint(x: 5.039, y: 6.927))
        p.addCurve(to: CGPoint(x: 8.984, y: 6.504),
                   control1: CGPoint(x: 5.684, y: 5.274),
                   control2: CGPoint(x: 6.689, y: 4.952))
        p.addCurve(to: CGPoint(x: 11.984, y: 6.099),
                   control1: CGPoint(x: 9.944, y: 6.237),
                   control2: CGPoint(x: 10.964, y: 6.105))
        p.addCurve(to: CGPoint(x: 14.984, y: 6.504),
                   control1: CGPoint(x: 13.004, y: 6.105),
                   control2: CGPoint(x: 14.024, y: 6.237))
        p.addCurve(to: CGPoint(x: 18.269, y: 5.274),
                   control1: CGPoint(x: 17.264, y: 4.952),
                   control2: CGPoint(x: 18.269, y: 5.274))
        p.addCurve(to: CGPoint(x: 18.389, y: 8.45),
                   control1: CGPoint(x: 18.914, y: 6.927),
                   control2: CGPoint(x: 18.509, y: 8.147))
        p.addCurve(to: CGPoint(x: 19.619, y: 11.67),
                   control1: CGPoint(x: 19.154, y: 9.29),
                   control2: CGPoint(x: 19.619, y: 10.36))
        p.addCurve(to: CGPoint(x: 14.144, y: 17.59),
                   control1: CGPoint(x: 19.619, y: 16.28),
                   control2: CGPoint(x: 16.814, y: 17.295))
        p.addCurve(to: CGPoint(x: 14.954, y: 19.81),
                   control1: CGPoint(x: 14.564, y: 17.95),
                   control2: CGPoint(x: 14.954, y: 18.686))
        p.addCurve(to: CGPoint(x: 14.939, y: 23.096),
                   control1: CGPoint(x: 14.954, y: 21.416),
                   control2: CGPoint(x: 14.939, y: 22.706))
        p.addCurve(to: CGPoint(x: 15.764, y: 23.666),
                   control1: CGPoint(x: 14.939, y: 23.411),
                   control2: CGPoint(x: 15.149, y: 23.786))
        p.addCurve(to: CGPoint(x: 24, y: 12.297),
                   control1: CGPoint(x: 20.565, y: 22.092),
                   control2: CGPoint(x: 24, y: 17.592))
        p.addCurve(to: CGPoint(x: 12, y: 0.297),
                   control1: CGPoint(x: 24, y: 5.67),
                   control2: CGPoint(x: 18.627, y: 0.297))
        p.closeSubpath()

        let scale = min(rect.width, rect.height) / 24
        let transform = CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: scale, y: scale)
        return p.applying(transform)
    }
}

struct GitHubStarRow: View {
    @AppStorage("githubCachedStars") private var cachedStars = 0

    @State private var stars: Int?

    private static var didFetchOnLaunch = false

    private var repo: String { AppConfig.githubRepo }

    private var repoShortName: String {
        repo.split(separator: "/").last.map(String.init) ?? repo
    }

    private var repoURL: URL? {
        URL(string: "https://github.com/\(repo)")
    }

    var body: some View {
        HStack(spacing: 8) {
            Button {
                if let url = repoURL { NSWorkspace.shared.open(url) }
            } label: {
                HStack(spacing: 6) {
                    GitHubMark()
                        .fill(Color.primary.opacity(0.85))
                        .frame(width: 14, height: 14)
                    Text(repoShortName.isEmpty ? "GitHub" : repoShortName)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
            }
            .buttonStyle(.plain)
            .help("Open repository on GitHub")

            Spacer()

            Button {
                if let url = repoURL { NSWorkspace.shared.open(url) }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "star")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.secondary)
                    Text(starsText)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.primary.opacity(0.06)))
            }
            .buttonStyle(.plain)
            .help("Star on GitHub")
        }
        .task {
            if stars == nil, cachedStars > 0 {
                stars = cachedStars
            }
            if !Self.didFetchOnLaunch {
                Self.didFetchOnLaunch = true
                await fetchRepo()
            }
        }
    }

    private var starsText: String {
        let value = stars ?? (cachedStars > 0 ? cachedStars : nil)
        guard let value else { return "—" }
        if value >= 1000 {
            return String(format: "%.1fk", Double(value) / 1000.0)
        }
        return "\(value)"
    }

    @MainActor
    private func fetchRepo() async {
        guard let url = URL(string: "https://api.github.com/repos/\(repo)") else { return }

        var req = URLRequest(url: url)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let count = json["stargazers_count"] as? Int else {
            return
        }

        stars = count
        cachedStars = count
    }
}
