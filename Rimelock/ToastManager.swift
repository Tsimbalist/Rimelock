import SwiftUI
import AppKit
import Combine

struct Toast: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let message: String
    let systemImage: String
    let tint: Color
}

private enum ToastLayout {
    static let cardWidth: CGFloat = 340
    static let spacing: CGFloat = 8
    static let padH: CGFloat = 36
    static let padTop: CGFloat = 32
    static let padBottom: CGFloat = 40
    static let screenMargin: CGFloat = 2
}

@MainActor
final class ToastManager: ObservableObject {
    static let shared = ToastManager()

    @Published private(set) var toasts: [Toast] = []

    private var panel: ToastPanel?
    private var timers: [UUID: DispatchWorkItem] = [:]
    private let lifetime: TimeInterval = 5.0
    private let maxVisible = 3

    private init() {}

    func present(title: String, message: String, systemImage: String, tint: Color) {
        let toast = Toast(
            title: title,
            message: message,
            systemImage: systemImage,
            tint: tint
        )

        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            toasts.insert(toast, at: 0)
            while toasts.count > maxVisible {
                let old = toasts.removeLast()
                timers[old.id]?.cancel()
                timers[old.id] = nil
            }
        }

        ensurePanel()
        refreshFrameAndShow()
        scheduleRetries()
        scheduleDismiss(toast.id)
    }

    func dismiss(_ id: UUID) {
        timers[id]?.cancel()
        timers[id] = nil

        withAnimation(.easeOut(duration: 0.2)) {
            toasts.removeAll { $0.id == id }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self else { return }
            if self.toasts.isEmpty {
                self.hidePanel()
            } else {
                _ = self.updatePanelFrame()
            }
        }
    }

    private func scheduleDismiss(_ id: UUID) {
        let work = DispatchWorkItem { [weak self] in
            self?.dismiss(id)
        }
        timers[id] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + lifetime, execute: work)
    }

    private func scheduleRetries() {
        for delay in [0.05, 0.12, 0.25] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.refreshFrameAndShow()
            }
        }
    }

    // MARK: - Panel

    private func ensurePanel() {
        guard panel == nil else { return }

        let p = ToastPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.isFloatingPanel = true
        p.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .ignoresCycle
        ]
        p.hidesOnDeactivate = false
        p.isMovableByWindowBackground = false
        p.becomesKeyOnlyIfNeeded = true
        p.ignoresMouseEvents = false

        let hosting = NSHostingView(rootView: ToastStackView(manager: self))
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        hosting.layer?.masksToBounds = false

        p.contentView = hosting
        p.contentView?.wantsLayer = true
        p.contentView?.layer?.masksToBounds = false

        panel = p
    }

    private func refreshFrameAndShow() {
        guard let panel else { return }
        guard updatePanelFrame() else { return }
        if !panel.isVisible {
            panel.alphaValue = 1
            panel.orderFrontRegardless()
        }
    }

    private func hidePanel() {
        panel?.orderOut(nil)
    }

    @discardableResult
    private func updatePanelFrame() -> Bool {
        guard let panel,
              let hosting = panel.contentView as? NSHostingView<ToastStackView> else { return false }

        hosting.needsLayout = true
        hosting.layoutSubtreeIfNeeded()
        let size = hosting.fittingSize
        guard size.width > 0, size.height > 0 else { return false }

        hosting.frame = NSRect(origin: .zero, size: size)

        guard let visibleFrame = targetScreen?.visibleFrame else { return false }

        let x = visibleFrame.minX + ToastLayout.screenMargin
        let topY = visibleFrame.maxY - ToastLayout.screenMargin
        let frame = NSRect(
            x: x,
            y: topY - size.height,
            width: size.width,
            height: size.height
        )
        panel.setFrame(frame, display: true)
        return true
    }

    private var targetScreen: NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }
}

final class ToastPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

// MARK: - Views

struct ToastStackView: View {
    @ObservedObject var manager: ToastManager

    var body: some View {
        VStack(spacing: ToastLayout.spacing) {
            ForEach(manager.toasts) { toast in
                ToastCardView(toast: toast) {
                    manager.dismiss(toast.id)
                }
                .transition(.asymmetric(
                    insertion: .move(edge: .leading).combined(with: .opacity),
                    removal: .opacity.combined(with: .scale(scale: 0.92, anchor: .topLeading))
                ))
            }
        }
        .padding(.horizontal, ToastLayout.padH)
        .padding(.top, ToastLayout.padTop)
        .padding(.bottom, ToastLayout.padBottom)
        .frame(width: ToastLayout.cardWidth + ToastLayout.padH * 2, alignment: .topLeading)
    }
}

private struct ToastCardView: View {
    let toast: Toast
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: toast.systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(toast.tint)
                .frame(width: 22, height: 22)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(toast.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(toast.message)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(width: ToastLayout.cardWidth, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.regularMaterial)
                .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture(perform: onDismiss)
    }
}
