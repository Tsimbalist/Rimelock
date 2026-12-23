import SwiftUI
import AppKit
import ServiceManagement

struct SettingsView: View {
    @ObservedObject var controller: RimelockController

    @State private var launchAtLogin = false
    @State private var launchError: String?
    @StateObject private var updater = UpdateChecker()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Settings")
                        .font(.system(size: 26, weight: .bold))
                    Text("App behavior")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                card {
                    settingRow(
                        title: "Freeze timeout",
                        subtitle: "Seconds before closing the app if VPN doesn't return"
                    ) {
                        Picker("", selection: $controller.freezeTimeout) {
                            Text("30 sec").tag(TimeInterval(30))
                            Text("60 sec").tag(TimeInterval(60))
                            Text("120 sec").tag(TimeInterval(120))
                            Text("300 sec").tag(TimeInterval(300))
                        }
                        .labelsHidden()
                        .frame(width: 100)
                    }

                    Divider().padding(.vertical, 4)

                    settingRow(
                        title: "Launch at login",
                        subtitle: "Run Rimelock when signing in"
                    ) {
                        Toggle("", isOn: Binding(
                            get: { launchAtLogin },
                            set: { newValue in
                                launchAtLogin = newValue
                                updateLaunchAtLogin(newValue)
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    }

                    if let launchError {
                        Text(launchError)
                            .font(.system(size: 11))
                            .foregroundStyle(.red)
                            .padding(.top, 2)
                    }
                }

                card {
                    settingRow(
                        title: "Updates",
                        subtitle: "Current version: \(updater.currentVersion)"
                    ) {
                        Button {
                            Task { await updater.check(repo: AppConfig.githubRepo) }
                        } label: {
                            if updater.state == .checking {
                                ProgressView().controlSize(.small)
                            } else {
                                Text("Check")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                        }
                        .controlSize(.small)
                        .disabled(updater.state == .checking)
                    }

                    switch updater.state {
                    case .idle, .checking:
                        EmptyView()

                    case .upToDate:
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Text("You're on the latest version")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.top, 2)

                    case .available(let release):
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.down.circle.fill")
                                    .foregroundStyle(.blue)
                                Text("Release \(release.version) available")
                                    .font(.system(size: 12, weight: .semibold))
                            }

                            if let notes = release.notes, !notes.isEmpty {
                                Text(notes)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(4)
                            }

                            Button("Download update") {
                                NSWorkspace.shared.open(release.url)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        .padding(.top, 4)

                    case .error(let message):
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text(message)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.top, 2)
                    }
                }

                card {
                    infoRow("Mode", controller.mode == .tun ? String(localized: "TUN") : String(localized: "Proxy"))
                    Divider()
                    infoRow("Protected apps", "\(controller.protectedApps.count)")
                    Divider()

                    Button {
                        if let url = URL(string: "https://github.com/\(AppConfig.githubRepo)") {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        HStack {
                            Text("Repository on GitHub")
                                .font(.system(size: 12, weight: .medium))
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)

                    Divider()

                    Button {
                        NSApp.terminate(nil)
                    } label: {
                        Text("Quit Rimelock")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(24)
            .frame(maxWidth: 620, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
        .task {
            await updater.check(repo: AppConfig.githubRepo)
        }
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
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

    private func settingRow<Trailing: View>(
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            trailing()
        }
    }

    private func infoRow(_ title: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchError = nil
        } catch {
            launchError = String(localized: "Could not change launch at login")
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
