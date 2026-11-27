import AppKit
import Foundation

/// Observes frontmost application changes via `NSWorkspace.didActivateApplicationNotification`.
public final class AppProfileObserver {
    private var observer: NSObjectProtocol?
    public var onAppActivated: ((_ bundleID: String?, _ appName: String?) -> Void)?

    public init() {}

    public func start() {
        stop()
        let current = NSWorkspace.shared.frontmostApplication
        onAppActivated?(current?.bundleIdentifier, current?.localizedName)

        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.onAppActivated?(app?.bundleIdentifier, app?.localizedName)
        }
    }

    public func stop() {
        if let observer {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            self.observer = nil
        }
    }

    deinit {
        stop()
    }
}
