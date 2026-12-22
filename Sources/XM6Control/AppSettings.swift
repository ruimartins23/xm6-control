import SwiftUI
import AppKit
import ServiceManagement

/// App-level preferences, as opposed to headphone settings.
/// Preserve the existing preference key across updates.
@MainActor
final class AppSettings: ObservableObject {
    private static let menuBarOnlyKey = "menuBarOnly"

    /// Only controls startup. The main window owns Dock visibility after launch.
    @Published var startInMenuBar: Bool {
        didSet {
            UserDefaults.standard.set(startInMenuBar, forKey: Self.menuBarOnlyKey)
        }
    }

    /// Whether macOS starts the app at login. The system owns this (the person can
    /// also change it in System Settings → General → Login Items), so it is read
    /// back from `SMAppService` rather than stored here.
    @Published private(set) var launchAtLoginStatus: SMAppService.Status = .notRegistered
    @Published private(set) var launchAtLoginError: String?

    var launchAtLogin: Bool {
        launchAtLoginStatus == .enabled || launchAtLoginStatus == .requiresApproval
    }

    private var activeObserver: NSObjectProtocol?

    init() {
        startInMenuBar = UserDefaults.standard.bool(forKey: Self.menuBarOnlyKey)
        refreshLaunchAtLogin()
        // Pick up a change made in System Settings while the app was in the background.
        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshLaunchAtLogin() }
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = error.localizedDescription
        }
        refreshLaunchAtLogin()
    }

    func refreshLaunchAtLogin() {
        launchAtLoginStatus = SMAppService.mainApp.status
    }
}
