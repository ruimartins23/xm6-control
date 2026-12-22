import SwiftUI
import AppKit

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
    private(set) weak var window: NSWindow?

    static let defaultSize = CGSize(width: 470, height: 780)

    func attach(_ window: NSWindow) {
        guard window !== self.window else { return }
        self.window = window
        shrinkOldLayout(window)
    }

    /// The dashboard used to be one long column, so its window was saved around 1200
    /// points tall. Once, bring that down to the current layout; sizes chosen after
    /// that are kept.
    private func shrinkOldLayout(_ window: NSWindow) {
        let key = "didShrinkOldLayout"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)

        let height = Self.defaultSize.height
        guard window.frame.height > height, window.frame.width < 720 else { return }
        var frame = window.frame
        frame.origin.y += frame.height - height // keep the top edge where it was
        frame.size.height = height
        window.setFrame(frame, display: true)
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
struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        report(from: view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        report(from: nsView)
    }

    private func report(from view: NSView) {
        // The view isn't in a window yet when it is created; look on the next pass.
        DispatchQueue.main.async {
            if let window = view.window {
                onWindow(window)
            }
        }
    }
}
