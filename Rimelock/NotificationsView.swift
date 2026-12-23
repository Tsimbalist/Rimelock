import SwiftUI
import AppKit

struct NotificationsView: View {
    @ObservedObject var controller: RimelockController
    @ObservedObject var manager = NotificationManager.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Notifications")
                        .font(.system(size: 26, weight: .bold))
                    Text("Floating cards in the top-left corner of the screen")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                card(title: "Connection") {
                    toggleRow(.connectionLost)
                    Divider()
                    toggleRow(.connectionRestored)
                }

                card(title: "Applications") {
                    toggleRow(.appFrozen)
                    Divider()
                    toggleRow(.appUnfrozen)
                    Divider()
                    toggleRow(.appKilled)
                    Divider()
                    toggleRow(.launchBlocked)
                    Divider()
                    toggleRow(.proxyRelaunch)
                }

                card(title: "Instability") {
                    toggleRow(.instability)
                }

                card(title: "Test") {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Test notification")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Show example card")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Show") {
                            manager.sendTestToast()
                        }
                        .controlSize(.small)
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 620, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func toggleRow(_ kind: NotificationKind) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.title)
                    .font(.system(size: 13, weight: .semibold))
                Text(kind.subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { manager.isEnabled(kind) },
                set: { manager.setEnabled($0, for: kind) }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
        }
    }

    private func card<Content: View>(title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            VStack(alignment: .leading, spacing: 10) {
                content()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.05))
        )
    }
}
