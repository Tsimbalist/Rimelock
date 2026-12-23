import SwiftUI
import AppKit

struct MenuBarView: View {
    @ObservedObject var controller: RimelockController
    @ObservedObject private var ipService = IPInfoService.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            ipCard
            Divider()
            appsSection
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 320)
        .onAppear {
            if controller.enabled && controller.status == .up {
                controller.refreshIPNow()
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(statusColor.opacity(0.15))
                    .frame(width: 34, height: 34)
                Image(systemName: statusIcon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(statusColor)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(headerTitle)
                    .font(.system(size: 13, weight: .semibold))
                Text(controller.mode == .tun ? "TUN" : "Proxy")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Toggle("", isOn: $controller.enabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
    }

    @ViewBuilder
    private var ipCard: some View {
        if !controller.enabled {
            ipPlaceholder(
                icon: "shield.slash",
                title: "Protection off",
                subtitle: "IP is not tracked",
                color: .secondary
            )
        } else {
            switch controller.status {
            case .down:
                ipPlaceholder(
                    icon: "wifi.slash",
                    title: "Connection lost",
                    subtitle: "Traffic blocked",
                    color: .red
                )
            case .unknown:
                ipPlaceholder(
                    icon: "arrow.triangle.2.circlepath",
                    title: "Checking connection…",
                    subtitle: "Detecting IP",
                    color: .orange
                )
            case .up:
                if let info = ipService.info {
                    ipContent(info)
                } else if ipService.isLoading {
                    ipPlaceholder(
                        icon: "globe",
                        title: "Detecting IP…",
                        subtitle: requestModeSubtitle,
                        color: .accentColor
                    )
                } else {
                    ipPlaceholder(
                        icon: "exclamationmark.triangle.fill",
                        title: "IP unavailable",
                        subtitle: ipUnavailableSubtitle,
                        color: .orange
                    )
                }
            }
        }
    }

    private var requestModeSubtitle: LocalizedStringKey {
        controller.mode == .tun ? "Request via VPN" : "Request via proxy"
    }

    private var ipUnavailableSubtitle: LocalizedStringKey {
        if let err = ipService.lastError {
            return LocalizedStringKey(err)
        }
        return "Could not determine"
    }

    private func ipContent(_ info: IPInfo) -> some View {
        let color: Color = controller.mode == .tun ? .green : .blue
        return HStack(spacing: 12) {
            Text(info.flag)
                .font(.system(size: 28))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(info.countryName ?? info.countryCode ?? String(localized: "Unknown"))
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    if let code = info.countryCode {
                        Text(code)
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(color)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(color.opacity(0.15)))
                    }
                }

                Text(info.ip)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 4)

            Button {
                controller.refreshIPNow()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .disabled(ipService.isLoading)
            .help("Update IP")
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(color.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(color.opacity(0.18))
        )
    }

    private func ipPlaceholder(
        icon: String,
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        color: Color
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(controller.enabled ? .primary : .secondary)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(color.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(color.opacity(0.18))
        )
    }

    private var appsSection: some View {
        Group {
            if controller.protectedApps.isEmpty {
                Text("No protected apps")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(spacing: 6) {
                    ForEach(controller.protectedApps.prefix(5)) { app in
                        HStack(spacing: 8) {
                            Image(nsImage: controller.appIcon(for: app.bundleID))
                                .resizable()
                                .frame(width: 18, height: 18)

                            Text(app.name)
                                .font(.system(size: 11, weight: .medium))
                                .lineLimit(1)

                            Spacer()

                            appActionButton(for: app)
                        }
                    }
                    if controller.protectedApps.count > 5 {
                        Text("and \(controller.protectedApps.count - 5) more…")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func appActionButton(for app: ProtectedApp) -> some View {
        if controller.isFrozen(app.bundleID) {
            Button("Unfreeze") {
                controller.unfreeze(app.bundleID)
            }
            .buttonStyle(.plain)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.orange)
        } else if controller.isRunning(app.bundleID) {
            Button("Freeze") {
                controller.forceFreeze(app.bundleID)
            }
            .buttonStyle(.plain)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.orange)
        } else {
            Button("Launch") {
                controller.launchApp(app)
            }
            .buttonStyle(.plain)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Color.accentColor)
        }
    }

    private var footer: some View {
        HStack {
            Button {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            } label: {
                Label("Open", systemImage: "macwindow")
                    .font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(.plain)

            Spacer()

            Button("Quit") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
        }
    }

    private var statusColor: Color {
        guard controller.enabled else { return .secondary }
        switch controller.status {
        case .up: return .green
        case .down: return .red
        case .unknown: return .orange
        }
    }

    private var statusIcon: String {
        guard controller.enabled else { return "shield.slash.fill" }
        switch controller.status {
        case .up: return "checkmark.shield.fill"
        case .down: return "xmark.shield.fill"
        case .unknown: return "shield"
        }
    }

    private var headerTitle: LocalizedStringKey {
        guard controller.enabled else { return "Protection off" }
        switch controller.status {
        case .up: return controller.mode == .tun ? "VPN active" : "Proxy active"
        case .down: return "Connection lost"
        case .unknown: return "Checking…"
        }
    }
}
