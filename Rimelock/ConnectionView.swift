import SwiftUI
import AppKit

struct ConnectionView: View {
    @ObservedObject var controller: RimelockController
    @ObservedObject private var bridge = LocalProxyBridge.shared
    @State private var showProxyURL = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connection")
                        .font(.system(size: 26, weight: .bold))
                    Text("Choose protection method")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                statusCard
                modeCard
                proxyCard
                bridgeCard
            }
            .padding(24)
            .frame(maxWidth: 620, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var proxyVisibilityHelp: LocalizedStringKey {
        showProxyURL ? "Hide proxy URL" : "Show proxy URL"
    }

    private var statusCard: some View {
        let enabled = controller.enabled
        let color = statusColor(enabled: enabled)

        return HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.14))
                    .frame(width: 50, height: 50)
                Image(systemName: statusIcon(enabled: enabled))
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(color)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(statusTitle(enabled: enabled))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(enabled ? .primary : .secondary)
                Text(statusSubtitle(enabled: enabled))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Toggle("", isOn: $controller.enabled)
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(color.opacity(0.15))
        )
    }

    private var modeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Mode")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                modeOption(
                    .tun,
                    title: "TUN",
                    subtitle: "VPN interface",
                    icon: "lock.shield.fill"
                )
                modeOption(
                    .proxy,
                    title: "Proxy",
                    subtitle: "Local proxy bridge",
                    icon: "network"
                )
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.05))
        )
    }

    private func modeOption(_ mode: RimelockMode, title: LocalizedStringKey, subtitle: LocalizedStringKey, icon: String) -> some View {
        let selected = controller.mode == mode
        return Button {
            controller.mode = mode
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(selected ? .white : .accentColor)

                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(selected ? .white : .primary)

                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(selected ? .white.opacity(0.8) : .secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected ? Color.accentColor : Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(selected ? Color.clear : Color.primary.opacity(0.06))
            )
        }
        .buttonStyle(.plain)
    }

    private var proxyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Proxy server")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Image(systemName: "link")
                    .foregroundStyle(.secondary)

                Group {
                    if showProxyURL {
                        TextField("http://user:pass@127.0.0.1:10808", text: $controller.proxyURL)
                    } else {
                        SecureField("http://user:pass@127.0.0.1:10808", text: $controller.proxyURL)
                    }
                }
                .textFieldStyle(.plain)
                .font(.system(size: 13, design: .monospaced))
                .disabled(controller.mode == .tun)

                Button {
                    showProxyURL.toggle()
                } label: {
                    Image(systemName: showProxyURL ? "eye.slash" : "eye")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .disabled(controller.mode == .tun)
                .help(proxyVisibilityHelp)

                Button("Check") {
                    controller.recheckConnection()
                }
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
                .buttonStyle(.plain)
                .disabled(controller.mode == .tun)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .textBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06))
            )
            .opacity(controller.mode == .tun ? 0.5 : 1)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.05))
        )
    }

    private var bridgeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Bridge state")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                if bridge.stats.isRunning {
                    Label("Running", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.green)
                } else {
                    Label("Disabled", systemImage: "circle")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }

            VStack(spacing: 8) {
                bridgeRow("HTTP proxy", value: bridge.stats.isRunning ? "127.0.0.1:\(bridge.stats.httpPort)" : "—")
                Divider()
                bridgeRow("SOCKS5", value: bridge.stats.isRunning ? "127.0.0.1:\(bridge.stats.socksPort)" : "—")
                Divider()
                bridgeRow("Connections established", value: "\(bridge.stats.totalConnections)")
                Divider()
                bridgeRow("Failures", value: "\(bridge.stats.failures)")
            }

            if let err = bridge.stats.lastError {
                Text(err)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
            }

            Text("The bridge listens on localhost only (127.0.0.1). Only selected apps go through the proxy; the rest of the system connects directly. If an app is launched from the Dock, Rimelock relaunches it through the bridge.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.05))
        )
    }

    private func bridgeRow(_ title: LocalizedStringKey, value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(.primary)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
        }
    }

    private func statusColor(enabled: Bool) -> Color {
        guard enabled else { return .secondary }
        switch controller.status {
        case .up: return .green
        case .down: return .red
        case .unknown: return .orange
        }
    }

    private func statusIcon(enabled: Bool) -> String {
        guard enabled else { return "shield.slash" }
        switch controller.status {
        case .up: return "checkmark.shield.fill"
        case .down: return "xmark.shield.fill"
        case .unknown: return "shield"
        }
    }

    private func statusTitle(enabled: Bool) -> LocalizedStringKey {
        guard enabled else { return "Protection off" }
        switch controller.status {
        case .up: return controller.mode == .tun ? "VPN active" : "Proxy available"
        case .down: return controller.mode == .tun ? "VPN disconnected" : "Proxy unavailable"
        case .unknown: return "Checking…"
        }
    }

    private func statusSubtitle(enabled: Bool) -> LocalizedStringKey {
        guard enabled else { return "Enable the switch to activate protection" }
        if controller.mode == .tun {
            return "Traffic goes through utun"
        }
        return LocalizedStringKey(maskedProxyURL(controller.proxyURL))
    }

    private func maskedProxyURL(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: trimmed),
              components.user != nil || components.password != nil,
              let host = components.host else {
            return trimmed
        }
        let scheme = components.scheme.map { "\($0)://" } ?? ""
        let port = components.port.map { ":\($0)" } ?? ""
        return "\(scheme)***@\(host)\(port)"
    }
}
