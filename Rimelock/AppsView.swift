import SwiftUI
import AppKit

struct AppsView: View {
    @ObservedObject var controller: RimelockController
    @State private var availableApps: [InstalledAppInfo] = []
    @State private var searchText = ""
    @State private var isLoading = true

    private var filteredAvailable: [InstalledAppInfo] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let protectedIDs = Set(controller.protectedApps.map(\.bundleID))
        let notProtected = availableApps.filter { !protectedIDs.contains($0.bundleID) }
        if q.isEmpty { return notProtected }
        return notProtected.filter {
            $0.name.lowercased().contains(q) || $0.bundleID.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    protectedSection
                    availableSection
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
        .toolbarBackground(.hidden, for: .windowToolbar)
        .background(AppsHeaderCleaner())
        .hideTopScrollEdge()
        .task {
            guard availableApps.isEmpty else { return }
            let apps = AppDiscovery.installedApps()
            availableApps = apps
            isLoading = false
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Applications")
                        .font(.system(size: 26, weight: .bold))
                    Text("Choose what to protect on VPN drop")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    controller.pickAndAddApps()
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.accentColor)
                        )
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 13))
                TextField("Search apps", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06))
            )
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 16)
    }

    private var protectedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Protected", count: controller.protectedApps.count)

            if controller.protectedApps.isEmpty {
                emptyProtected
            } else {
                VStack(spacing: 8) {
                    ForEach(controller.protectedApps) { app in
                        ProtectedAppRow(app: app, controller: controller)
                    }
                }
            }
        }
    }

    private var emptyProtected: some View {
        VStack(spacing: 12) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(.secondary.opacity(0.7))
            Text("Nothing is protected")
                .font(.system(size: 14, weight: .semibold))
            Text("Add an app — it will be frozen if the connection drops.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.6))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5]))
                .foregroundStyle(Color.primary.opacity(0.1))
        )
    }

    private var availableSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Available", count: filteredAvailable.count)

            if isLoading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Scanning…")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)
            } else if filteredAvailable.isEmpty {
                let emptyKey: LocalizedStringKey = searchText.isEmpty
                    ? "All apps are already added"
                    : "Nothing found"
                Text(emptyKey)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                VStack(spacing: 6) {
                    ForEach(filteredAvailable.prefix(40)) { item in
                        AvailableAppRow(item: item, controller: controller)
                    }
                }
            }
        }
    }

    private func sectionTitle(_ title: LocalizedStringKey, count: Int) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            Text("\(count)")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule().fill(Color.primary.opacity(0.06))
                )
        }
    }
}

private struct AppsHeaderCleaner: NSViewRepresentable {
    final class ProbeView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply(to: window)
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow == nil {
                restore(on: window)
            }
            super.viewWillMove(toWindow: newWindow)
        }

        func apply(to window: NSWindow?) {
            guard let window else { return }
            window.titlebarSeparatorStyle = .none
        }

        private func restore(on window: NSWindow?) {
            guard let window else { return }
            window.titlebarSeparatorStyle = .automatic
        }
    }

    func makeNSView(context: Context) -> ProbeView {
        ProbeView()
    }

    func updateNSView(_ nsView: ProbeView, context: Context) {
        nsView.apply(to: nsView.window)
        DispatchQueue.main.async {
            nsView.apply(to: nsView.window)
        }
    }
}

struct ProtectedAppRow: View {
    let app: ProtectedApp
    @ObservedObject var controller: RimelockController

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: controller.appIcon(for: app.bundleID))
                .resizable()
                .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 1) {
                Text(app.name)
                    .font(.system(size: 13, weight: .semibold))
                Text(app.bundleID)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            statusBadge
            actions

            Menu {
                if controller.isFrozen(app.bundleID) {
                    Button("Unfreeze") { controller.unfreeze(app.bundleID) }
                }
                if controller.isRunning(app.bundleID) {
                    Button("Freeze") { controller.forceFreeze(app.bundleID) }
                    Button("Kill process", role: .destructive) { controller.forceKill(app.bundleID) }
                }
                Divider()
                Button("Remove", role: .destructive) { controller.removeApp(app.bundleID) }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .background(
                        Circle().fill(Color.primary.opacity(0.05))
                    )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.05))
        )
    }

    @ViewBuilder
    private var statusBadge: some View {
        if controller.isFrozen(app.bundleID) {
            badge("Frozen", color: .orange)
        } else if controller.isRunning(app.bundleID) {
            badge("Running", color: .green)
        } else {
            badge("Not running", color: .secondary)
        }
    }

    private func badge(_ text: LocalizedStringKey, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(color.opacity(0.12))
            )
    }

    @ViewBuilder
    private var actions: some View {
        if controller.isFrozen(app.bundleID) {
            compactButton("Unfreeze", primary: false) { controller.unfreeze(app.bundleID) }
        } else if controller.isRunning(app.bundleID) {
            compactButton("Freeze", primary: false) { controller.forceFreeze(app.bundleID) }
        } else {
            compactButton("Launch", primary: true) { controller.launchApp(app) }
        }
    }

    private func compactButton(_ title: LocalizedStringKey, primary: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(primary ? Color.accentColor : Color.primary.opacity(0.06))
                )
                .foregroundStyle(primary ? .white : .primary)
        }
        .buttonStyle(.plain)
    }
}

struct AvailableAppRow: View {
    let item: InstalledAppInfo
    @ObservedObject var controller: RimelockController
    @State private var hovered = false

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                .resizable()
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.name)
                    .font(.system(size: 13, weight: .medium))
                Text(item.bundleID)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Button {
                controller.addApp(from: item.url)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(
                        Circle().fill(Color.accentColor)
                    )
            }
            .buttonStyle(.plain)
            .opacity(hovered ? 1 : 0.75)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(hovered ? Color.primary.opacity(0.05) : Color.clear)
        )
        .onHover { hovered = $0 }
    }
}
