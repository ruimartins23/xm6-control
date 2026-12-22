import SwiftUI
import AppKit
import Combine

/// Remembers the dashboard's window so "open the app" can mean "show the window that
/// is already there" rather than "make another one".
///
/// The dashboard is a `WindowGroup`, which creates a fresh window on every
/// `openWindow(id: "main")`. Every path that opens the dashboard goes through
/// `show(using:)`, so there is only ever one.
@MainActor
final class MainWindowTracker {
    static let shared = MainWindowTracker()

    /// Weak, so a window SwiftUI has released doesn't keep being offered back.
    private weak var window: NSWindow?
    private var closeObservation: AnyCancellable?

    /// Only the dashboard drives the Dock icon. Minimizing it or opening a
    /// menu bar popover must not be treated as closing the window.
    func track(_ dashboard: NSWindow) {
        guard window !== dashboard else { return }
        window = dashboard
        closeObservation = NotificationCenter.default.publisher(
            for: NSWindow.willCloseNotification, object: dashboard
        ).sink { [weak self] _ in
            self?.window = nil
            self?.closeObservation = nil
            NSApp.setActivationPolicy(.accessory)
        }
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    /// Brings the existing dashboard to the front, restoring it from the Dock if it
    /// was minimized. Returns false when there is no live dashboard window, so the
    /// caller can create one.
    @discardableResult
    func bringForward() -> Bool {
        guard let window, window.isVisible || window.isMiniaturized else { return false }
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        return true
    }

    /// Shows the dashboard: the existing window if there is one, a new one if not.
    func show(using openWindow: OpenWindowAction) {
        guard !bringForward() else { return }
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// Reports the window a view ends up in. A SwiftUI view has no direct handle on its
/// `NSWindow`; this zero-size AppKit view picks it up once it is attached.
struct DashboardWindowReader: NSViewRepresentable {
    func makeNSView(context: Context) -> Reader { Reader() }

    func updateNSView(_ nsView: Reader, context: Context) {}

    final class Reader: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window, !ProbeMode.active {
                MainWindowTracker.shared.track(window)
            }
        }
    }
}
