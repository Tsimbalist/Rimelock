import AppKit

final class LaunchInterceptor {
    private let onLaunch: (NSRunningApplication) -> Void
    private var observer: NSObjectProtocol?
    
    init(onLaunch: @escaping (NSRunningApplication) -> Void) { self.onLaunch = onLaunch }
    
    func start() {
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil, queue: .main
        ) { [weak self] n in
            if let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
                self?.onLaunch(app)
            }
        }
    }
    
    func stop() {
        if let o = observer { NSWorkspace.shared.notificationCenter.removeObserver(o) }
        observer = nil
    }
}
