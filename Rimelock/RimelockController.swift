import Foundation
import AppKit
import SwiftUI
import Combine
import UniformTypeIdentifiers

@MainActor
final class RimelockController: ObservableObject {
    @Published var status: ConnectionStatus = .unknown

    @Published var enabled: Bool {
        didSet {
            Settings.shared.enabled = enabled
            Task { @MainActor [weak self] in
                guard let self else { return }
                if !self.enabled {
                    for id in Array(self.frozenIDs) {
                        self.freezer.unfreeze(bundleID: id)
                    }
                    self.frozenIDs.removeAll()
                    IPInfoService.shared.clear()
                } else {
                    self.applyPolicy()
                    self.refreshIPIfNeeded()
                }
            }
        }
    }

    @Published var mode: RimelockMode {
        didSet {
            let old = oldValue
            Settings.shared.mode = mode
            Task { @MainActor [weak self] in
                guard let self else { return }
                IPInfoService.shared.clear()
                self.restartMonitoring()
                self.syncBridgeAndRelaunch(oldMode: old)
            }
        }
    }

    @Published var proxyURL: String {
        didSet {
            Settings.shared.proxyURL = proxyURL
            Task { @MainActor [weak self] in
                guard let self, self.mode == .proxy else { return }
                self.scheduleProxyRestart()
                LocalProxyBridge.shared.start(upstreamURL: self.proxyURL)
                self.relaunchRunningProtectedApps()
                IPInfoService.shared.clear()
                try? await Task.sleep(nanoseconds: 600_000_000)
                self.refreshIPIfNeeded()
            }
        }
    }

    @Published var protectedApps: [ProtectedApp] {
        didSet { Settings.shared.protectedApps = protectedApps }
    }

    @Published var freezeTimeout: TimeInterval {
        didSet {
            Settings.shared.freezeTimeout = freezeTimeout
            freezer.updateTimeout(freezeTimeout)
        }
    }

    @Published var frozenIDs: Set<String> = []
    @Published private(set) var runningBundleIDs: Set<String> = []

    private var vpn: VPNMonitor?
    private var proxy: ProxyMonitor?
    private var freezer: FreezeManager
    private var interceptor: LaunchInterceptor?
    private var proxyRestartWork: DispatchWorkItem?
    private var selfLaunched: [String: Date] = [:]
    private var relaunching: Set<String> = []
    private var ipTimer: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []

    init() {
        let s = Settings.shared
        self.enabled = s.enabled
        self.mode = s.mode
        self.proxyURL = s.proxyURL
        self.protectedApps = s.protectedApps
        self.freezeTimeout = s.freezeTimeout
        self.freezer = FreezeManager(timeout: s.freezeTimeout)

        self.runningBundleIDs = Set(
            NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
        )

        freezer.onTerminate = { [weak self] id, source in
            guard let self else { return }
            Task { @MainActor in
                let wasFrozen = self.frozenIDs.contains(id)
                self.frozenIDs.remove(id)
                self.refreshRunningBundleIDs()
                if wasFrozen && source == .timeout {
                    NotificationManager.shared.notify(.appKilled, appName: self.displayName(for: id))
                }
            }
        }

        interceptor = LaunchInterceptor { [weak self] app in
            guard let self else { return }
            Task { @MainActor in
                self.refreshRunningBundleIDs()
                self.handleLaunch(app)
            }
        }
        interceptor?.start()

        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(
            center.addObserver(
                forName: NSWorkspace.didLaunchApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                guard let self else { return }
                Task { @MainActor in
                    self.refreshRunningBundleIDs()
                }
            }
        )
        workspaceObservers.append(
            center.addObserver(
                forName: NSWorkspace.didTerminateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                guard let self else { return }
                Task { @MainActor in
                    self.refreshRunningBundleIDs()
                }
            }
        )

        ipTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                self.refreshIPIfNeeded()
            }
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            self.restartMonitoring()
            if self.mode == .proxy {
                LocalProxyBridge.shared.start(upstreamURL: self.proxyURL)
            }
        }
    }

    private func refreshRunningBundleIDs() {
        let ids = Set(
            NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
        )
        if ids != runningBundleIDs {
            runningBundleIDs = ids
        }
    }

    // MARK: - IP

    private func refreshIPIfNeeded() {
        guard enabled, status == .up else { return }
        refreshIPNow()
    }

    func refreshIPNow() {
        guard enabled, status == .up else {
            IPInfoService.shared.clear()
            return
        }

        if mode == .proxy {
            if LocalProxyBridge.shared.stats.httpPort == 0 {
                LocalProxyBridge.shared.start(upstreamURL: proxyURL)
            }
            let port = LocalProxyBridge.shared.stats.httpPort
            IPInfoService.shared.refresh(
                mode: .proxy,
                proxyURL: proxyURL,
                bridgeHTTPPort: port > 0 ? port : nil
            )
        } else {
            IPInfoService.shared.refresh(mode: .tun, proxyURL: proxyURL, bridgeHTTPPort: nil)
        }
    }

    // MARK: - Bridge & Relaunch

    private func syncBridgeAndRelaunch(oldMode: RimelockMode) {
        switch mode {
        case .proxy:
            LocalProxyBridge.shared.start(upstreamURL: proxyURL)
            relaunchRunningProtectedApps()

        case .tun:
            LocalProxyBridge.shared.stop()
            if oldMode == .proxy {
                relaunchRunningProtectedApps()
            }
        }
    }

    private func relaunchRunningProtectedApps() {
        for app in protectedApps {
            guard !relaunching.contains(app.bundleID) else { continue }
            if let running = runningApp(app.bundleID),
               !freezer.isFrozen(app.bundleID) {
                relaunching.insert(app.bundleID)
                relaunchApp(running)
            }
        }
    }

    // MARK: - Monitoring

    private func restartMonitoring() {
        vpn?.stop()
        proxy?.stop()
        proxyRestartWork?.cancel()
        proxyRestartWork = nil

        status = .unknown

        switch mode {
        case .tun:
            proxy = nil
            vpn = VPNMonitor { [weak self] up in
                guard let self else { return }
                Task { @MainActor in
                    self.handleStatus(up: up)
                }
            }
            vpn?.start()

        case .proxy:
            vpn = nil
            let monitor = ProxyMonitor { [weak self] up in
                guard let self else { return }
                Task { @MainActor in
                    self.handleStatus(up: up)
                }
            }
            proxy = monitor
            scheduleProxyRestart()
        }
    }

    private func scheduleProxyRestart() {
        proxyRestartWork?.cancel()
        let url = proxyURL
        let monitor = proxy

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                guard self.mode == .proxy else { return }
                monitor?.start(url: url)
            }
        }

        proxyRestartWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    func recheckConnection() {
        switch mode {
        case .tun:
            vpn?.recheck()
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 300_000_000)
                self?.refreshIPIfNeeded()
            }
        case .proxy:
            proxy?.stop()
            proxy?.start(url: proxyURL)
            LocalProxyBridge.shared.start(upstreamURL: proxyURL)
            IPInfoService.shared.clear()
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 400_000_000)
                self?.refreshIPIfNeeded()
            }
        }
    }

    private func handleStatus(up: Bool) {
        let newStatus: ConnectionStatus = up ? .up : .down
        guard newStatus != status else { return }
        let previousStatus = status
        status = newStatus

        if enabled {
            if newStatus == .down && previousStatus == .up {
                NotificationManager.shared.registerConnectionDrop()
                NotificationManager.shared.notify(.connectionLost)
            } else if newStatus == .up && previousStatus == .down {
                NotificationManager.shared.notify(.connectionRestored)
            }
        }

        if newStatus == .up {
            refreshIPIfNeeded()
        } else {
            IPInfoService.shared.clear()
        }

        applyPolicy()
    }

    private func applyPolicy() {
        guard enabled else { return }

        if status == .down {
            for app in protectedApps {
                guard let running = runningApp(app.bundleID) else { continue }
                if freezer.isFrozen(app.bundleID) { continue }

                if freezer.freeze(bundleID: app.bundleID, pid: running.processIdentifier) {
                    frozenIDs.insert(app.bundleID)
                    NotificationManager.shared.notify(.appFrozen, appName: app.name)
                }
            }
        } else if status == .up {
            for id in Array(frozenIDs) {
                freezer.unfreeze(bundleID: id)
                NotificationManager.shared.notify(.appUnfrozen, appName: displayName(for: id))
            }
            frozenIDs.removeAll()
        }
    }

    // MARK: - Launch interception

    private func handleLaunch(_ app: NSRunningApplication) {
        guard enabled, let id = app.bundleIdentifier,
              protectedApps.contains(where: { $0.bundleID == id }) else { return }

        if consumeSelfLaunch(for: id) {
            if status == .down, !freezer.isFrozen(id) {
                if freezer.freeze(bundleID: id, pid: app.processIdentifier) {
                    frozenIDs.insert(id)
                    NotificationManager.shared.notify(.launchBlocked, appName: displayName(for: id))
                }
            }
            return
        }

        switch mode {
        case .tun:
            if status == .down, !freezer.isFrozen(id) {
                if freezer.freeze(bundleID: id, pid: app.processIdentifier) {
                    frozenIDs.insert(id)
                    NotificationManager.shared.notify(.launchBlocked, appName: displayName(for: id))
                }
            }

        case .proxy:
            if status == .down, !freezer.isFrozen(id) {
                if freezer.freeze(bundleID: id, pid: app.processIdentifier) {
                    frozenIDs.insert(id)
                    NotificationManager.shared.notify(.launchBlocked, appName: displayName(for: id))
                }
                return
            }

            guard !relaunching.contains(id) else { return }
            relaunching.insert(id)
            relaunchApp(app)
            NotificationManager.shared.notify(.proxyRelaunch, appName: displayName(for: id))
        }
    }

    private func consumeSelfLaunch(for bundleID: String) -> Bool {
        guard let date = selfLaunched.removeValue(forKey: bundleID) else { return false }
        return Date().timeIntervalSince(date) < 5
    }

    private func relaunchApp(_ app: NSRunningApplication) {
        guard let bundleID = app.bundleIdentifier,
              let protectedApp = protectedApps.first(where: { $0.bundleID == bundleID }) else {
            if let id = app.bundleIdentifier {
                relaunching.remove(id)
            }
            return
        }

        let mainURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        let instances = runningInstances(for: bundleID, mainURL: mainURL)

        for inst in instances where !inst.isTerminated {
            inst.terminate()
        }

        waitForExit(bundleID: bundleID, mainURL: mainURL, forceAfter: 0.5, deadline: 2.5) { [weak self] in
            guard let self else { return }
            self.relaunching.remove(bundleID)
            self.launchApp(protectedApp)
        }
    }

    private func runningInstances(for bundleID: String, mainURL: URL?) -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { app in
            guard let id = app.bundleIdentifier else { return false }
            if id == bundleID { return true }
            guard id.hasPrefix(bundleID + ".") else { return false }
            if let mainURL, let appURL = app.bundleURL {
                return appURL.path.hasPrefix(mainURL.path)
            }
            return false
        }
    }

    private func waitForExit(
        bundleID: String,
        mainURL: URL?,
        forceAfter: TimeInterval,
        deadline: TimeInterval,
        completion: @escaping () -> Void
    ) {
        let start = Date()

        func check() {
            let running = runningInstances(for: bundleID, mainURL: mainURL)
                .filter { !$0.isTerminated }

            if running.isEmpty {
                completion()
                return
            }

            let elapsed = Date().timeIntervalSince(start)
            if elapsed >= forceAfter {
                for app in running where !app.isTerminated {
                    app.forceTerminate()
                }
            }

            if elapsed >= deadline {
                completion()
                return
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                check()
            }
        }

        check()
    }

    // MARK: - Apps

    func addApp(_ bundleID: String) {
        let trimmed = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !protectedApps.contains(where: { $0.bundleID == trimmed }) else { return }

        let name = appName(for: trimmed) ?? trimmed
        protectedApps.append(ProtectedApp(bundleID: trimmed, name: name))
    }

    func addApp(from url: URL) {
        guard let bundle = Bundle(url: url),
              let id = bundle.bundleIdentifier else { return }

        let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent

        if !protectedApps.contains(where: { $0.bundleID == id }) {
            protectedApps.append(ProtectedApp(bundleID: id, name: name))
        }
    }

    func pickAndAddApps() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Choose applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")

        if panel.runModal() == .OK {
            for url in panel.urls {
                addApp(from: url)
            }
        }
    }

    func removeApp(_ bundleID: String) {
        if freezer.isFrozen(bundleID) {
            freezer.unfreeze(bundleID: bundleID)
            frozenIDs.remove(bundleID)
        }
        protectedApps.removeAll { $0.bundleID == bundleID }
    }

    func appName(for bundleID: String) -> String? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let name = url.lastPathComponent
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    func displayName(for bundleID: String) -> String? {
        if let protected = protectedApps.first(where: { $0.bundleID == bundleID }) {
            return protected.name
        }
        return appName(for: bundleID)
    }

    func appIcon(for bundleID: String) -> NSImage {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSImage(systemSymbolName: "app.fill", accessibilityDescription: nil) ?? NSImage()
    }

    func runningApp(_ bundleID: String) -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == bundleID }
    }

    func isRunning(_ bundleID: String) -> Bool {
        runningBundleIDs.contains(bundleID)
    }

    func isFrozen(_ bundleID: String) -> Bool {
        frozenIDs.contains(bundleID) || freezer.isFrozen(bundleID)
    }

    // MARK: - Actions

    func launchApp(_ app: ProtectedApp) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) else { return }

        selfLaunched[app.bundleID] = Date()

        let cfg = NSWorkspace.OpenConfiguration()

        if mode == .proxy {
            LocalProxyBridge.shared.start(upstreamURL: proxyURL)

            let httpPort = LocalProxyBridge.shared.stats.httpPort
            let socksPort = LocalProxyBridge.shared.stats.socksPort

            if httpPort > 0 && socksPort > 0 {
                let httpURL = "http://127.0.0.1:\(httpPort)"
                let socksURL = "socks5://127.0.0.1:\(socksPort)"

                cfg.environment = [
                    "HTTP_PROXY": httpURL,
                    "HTTPS_PROXY": httpURL,
                    "ALL_PROXY": socksURL,
                    "NO_PROXY": "localhost,127.0.0.1"
                ]

                cfg.arguments = ["--proxy-server=\(httpURL)"]
            }
        }

        let bundleID = app.bundleID
        NSWorkspace.shared.openApplication(at: url, configuration: cfg) { [weak self] _, err in
            if let err = err {
                NSLog("Rimelock launch failed: \(err)")
            }
            let failed = err != nil
            guard let self else { return }
            Task { @MainActor in
                if failed {
                    self.selfLaunched.removeValue(forKey: bundleID)
                    self.refreshRunningBundleIDs()
                } else {
                    self.refreshRunningBundleIDs()
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    self.refreshRunningBundleIDs()
                }
            }
        }
    }

    func forceKill(_ bundleID: String) {
        if let app = runningApp(bundleID) {
            freezer.terminate(bundleID: bundleID, pid: app.processIdentifier, source: .manual)
            frozenIDs.remove(bundleID)
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 300_000_000)
                self?.refreshRunningBundleIDs()
            }
        }
    }

    func forceFreeze(_ bundleID: String) {
        guard let app = runningApp(bundleID), !freezer.isFrozen(bundleID) else { return }
        if freezer.freeze(bundleID: bundleID, pid: app.processIdentifier) {
            frozenIDs.insert(bundleID)
        }
    }

    func unfreeze(_ bundleID: String) {
        freezer.unfreeze(bundleID: bundleID)
        frozenIDs.remove(bundleID)
    }
}
