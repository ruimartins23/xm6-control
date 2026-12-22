import SwiftUI
import AppKit
import ServiceManagement
import SonyHeadphonesKit

/// The Settings window (⌘,).
///
/// App-level preferences used to be checkboxes along the bottom of the dashboard,
/// sharing space with headphone controls. A Settings window is where a Mac app keeps
/// them, and it is what people reach for with ⌘, before they look anywhere else.
struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var controller: HeadphonesController

    var body: some View {
        Form {
            Section("General") {
                Toggle("Open at login", isOn: Binding(
                    get: { settings.opensAtLogin },
                    set: { settings.setOpensAtLogin($0) }
                ))
                .help("Start XM6 Control when you log in, so the menu bar controls are always there")

                if settings.loginItemStatus == .requiresApproval {
                    HStack {
                        Text("macOS needs you to allow this in Login Items.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Open Login Items\u{2026}") {
                            SMAppService.openSystemSettingsLoginItems()
                        }
                        .controlSize(.small)
                    }
                }

                if let error = settings.loginItemError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Toggle("Show only in the menu bar", isOn: $settings.menuBarOnly)
                Text("Hides the Dock icon. The menu bar panel stays available, and the same option there brings the window back.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Noise control") {
                Picker("Mode on connect", selection: $controller.ambientSoundOnConnect) {
                    ForEach(AmbientSoundOnConnect.allCases, id: \.self) { option in
                        Text(option.title).tag(option)
                    }
                }
                Text("Selected each time the app connects to the headphones.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Troubleshooting") {
                LabeledContent("Sony protocol", value: protocolLabel)
                Toggle("Write a protocol debug log", isOn: $controller.protocolLoggingEnabled)
                HStack {
                    Text("A hex transcript of every message, for diagnosing connection problems or adding support for new firmware.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Show in Finder") {
                        revealLog()
                    }
                    .controlSize(.small)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        // The login item can be changed in System Settings while the app runs.
        .onAppear { settings.refreshLoginItem() }
        // Registers this window, so the Settings buttons can bring it to the front.
        .background(WindowReader { SettingsWindowTracker.shared.attach($0) })
        // The app is a regular app while this window is open. Closing the window
        // applies the menu-bar-only preference again.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { note in
            if let window = note.object as? NSWindow, window === SettingsWindowTracker.shared.window {
                settings.apply()
            }
        }
    }

    private var protocolLabel: String {
        switch controller.protocolVersion {
        case .v2: return "Version 2"
        case .v1: return "Version 1 (some features may be limited)"
        case .unknown: return controller.connectionState == .connected ? "Not identified" : "Not connected"
        }
    }

    private func revealLog() {
        let folder = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("XM6 Control", isDirectory: true)
        let log = folder.appendingPathComponent("protocol.log")
        if FileManager.default.fileExists(atPath: log.path) {
            NSWorkspace.shared.activateFileViewerSelecting([log])
        } else {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            NSWorkspace.shared.open(folder)
        }
    }
}

private extension AmbientSoundOnConnect {
    var title: String {
        switch self {
        case .keep: return "No change"
        case .lastUsed: return "Last used"
        case .noiseCancellingIfOff: return "Noise Canceling if Off"
        case .noiseCancelling: return "Noise Canceling"
        case .ambientSound: return "Ambient Sound"
        case .off: return "Off"
        }
    }
}

/// Opens the Settings window from anywhere in the app.
///
/// macOS 14 and later use the `openSettings` action; macOS 13 has only the
/// responder-chain action. Both go through `SettingsWindowTracker`, because from the
/// menu bar panel in menu-bar-only mode macOS does not show the window otherwise.
struct OpenSettingsButton: View {
    var title = "Settings\u{2026}"

    var body: some View {
        if #available(macOS 14.0, *) {
            OpenSettingsActionButton(title: title)
        } else {
            Button {
                SettingsWindowTracker.shared.willOpen()
                NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                SettingsWindowTracker.shared.didOpen()
            } label: {
                Label(title, systemImage: "gearshape")
            }
        }
    }
}

@available(macOS 14.0, *)
private struct OpenSettingsActionButton: View {
    let title: String
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button {
            SettingsWindowTracker.shared.willOpen()
            openSettings()
            SettingsWindowTracker.shared.didOpen()
        } label: {
            Label(title, systemImage: "gearshape")
        }
    }
}

/// Remembers the Settings window, so the Settings buttons can bring it to the front.
///
/// In menu-bar-only mode the app is an accessory app. A click in the menu bar panel
/// does not activate it, so SwiftUI creates the Settings window but macOS does not
/// show it. The app is therefore a regular app while the Settings window is open,
/// and `SettingsView` applies the menu-bar-only preference again when it closes.
@MainActor
final class SettingsWindowTracker {
    static let shared = SettingsWindowTracker()

    /// Weak, so a window that SwiftUI released is not used again.
    private(set) weak var window: NSWindow?

    /// Call before the open action.
    func willOpen() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Call after the open action. SwiftUI shows the window on a later pass of the
    /// run loop, so the window comes to the front on the next pass.
    func didOpen() {
        DispatchQueue.main.async { self.bringForward() }
    }

    /// Called by `SettingsView` when its window is known. The first time, this also
    /// brings the new window to the front.
    func attach(_ window: NSWindow) {
        guard window !== self.window else { return }
        self.window = window
        bringForward()
    }

    private func bringForward() {
        guard let window else { return }
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
    }
}
