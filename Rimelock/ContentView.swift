import SwiftUI
import AppKit

enum SidebarItem: String, CaseIterable, Identifiable {
    case apps, connection, notifications, settings
    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .apps: return "Applications"
        case .connection: return "Connection"
        case .notifications: return "Notifications"
        case .settings: return "Settings"
        }
    }

    var icon: String {
        switch self {
        case .apps: return "square.grid.2x2"
        case .connection: return "network"
        case .notifications: return "bell"
        case .settings: return "gearshape"
        }
    }
}

struct ContentView: View {
    @ObservedObject var controller: RimelockController
    @State private var selection: SidebarItem? = .apps

    var body: some View {
        NavigationSplitView {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Management")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.top, 14)
                        .padding(.bottom, 6)

                    VStack(spacing: 2) {
                        ForEach(SidebarItem.allCases) { item in
                            SidebarRow(
                                item: item,
                                isSelected: selection == item
                            ) {
                                selection = item
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 260)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    Divider()
                    GitHubStarRow()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                    Divider()
                    sidebarFooter
                }
                .background(.bar)
            }
        } detail: {
            Group {
                switch selection ?? .apps {
                case .apps:
                    AppsView(controller: controller)
                case .connection:
                    ConnectionView(controller: controller)
                case .notifications:
                    NotificationsView(controller: controller)
                case .settings:
                    SettingsView(controller: controller)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 840, minHeight: 560)
        .background(
            WindowAccessor { window in
                window.titlebarSeparatorStyle = .none
            }
        )
    }

    private var sidebarFooter: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(sidebarStatusColor)
                .frame(width: 9, height: 9)
                .shadow(
                    color: controller.enabled ? sidebarStatusColor.opacity(0.5) : .clear,
                    radius: 3
                )

            VStack(alignment: .leading, spacing: 1) {
                Text(sidebarStatusTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(controller.enabled ? .primary : .secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(controller.mode == .tun ? "TUN" : "Proxy")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Toggle("", isOn: $controller.enabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var sidebarStatusTitle: LocalizedStringKey {
        guard controller.enabled else { return "Protection off" }
        switch controller.status {
        case .up: return controller.mode == .tun ? "VPN active" : "Proxy active"
        case .down: return controller.mode == .tun ? "VPN disconnected" : "Proxy unavailable"
        case .unknown: return "Checking…"
        }
    }

    private var sidebarStatusColor: Color {
        guard controller.enabled else { return .secondary }
        switch controller.status {
        case .up: return .green
        case .down: return .red
        case .unknown: return .orange
        }
    }
}

private struct SidebarRow: View {
    let item: SidebarItem
    let isSelected: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: item.icon)
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 20, alignment: .center)
                    .foregroundStyle(isSelected ? Color.white : Color.accentColor)

                Text(item.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? Color.white : Color.primary)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        isSelected
                        ? Color.accentColor
                        : (hovered ? Color.primary.opacity(0.06) : Color.clear)
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.12), value: hovered)
        .animation(.easeOut(duration: 0.12), value: isSelected)
    }
}

private final class WindowProbeView: NSView {
    var onWindow: ((NSWindow) -> Void)?

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window {
            onWindow?(window)
        }
    }
}

private struct WindowAccessor: NSViewRepresentable {
    var onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> WindowProbeView {
        let view = WindowProbeView()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ nsView: WindowProbeView, context: Context) {
        nsView.onWindow = onWindow
        if let window = nsView.window {
            onWindow(window)
        }
    }
}

extension View {
    @ViewBuilder
    func hideTopScrollEdge() -> some View {
        if #available(macOS 26.0, *) {
            self.scrollEdgeEffectHidden(true, for: .top)
        } else {
            self
        }
    }
}
