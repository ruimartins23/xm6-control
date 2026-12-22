import SwiftUI
import AppKit
import IOBluetooth
import SonyHeadphonesKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = HeadphonesController()
    let settings = AppSettings()
    private var widgetBridge: WidgetBridge?
    private var bluetoothNotification: IOBluetoothUserNotification?

    var quietLaunch: Bool {
        ProbeMode.active || settings.startInMenuBar
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        if !quietLaunch {
            NSApp.setActivationPolicy(.regular)
        }
        if CommandLine.arguments.contains("--dark") {
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu-bar launches never create ContentView. Start the session here once.
        widgetBridge = WidgetBridge(controller: controller)
        guard !ProbeMode.active else { return }
        if CommandLine.arguments.contains("--demo") {
            controller.loadDemoState()
            return
        }
        bluetoothNotification = IOBluetoothDevice.register(
            forConnectNotifications: self, selector: #selector(bluetoothConnected(_:device:)))
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(macDidWake(_:)), name: NSWorkspace.didWakeNotification, object: nil)
        if !controller.releaseWhenIdle && controller.connectionState == .disconnected {
            controller.autoConnect()
        }
    }

    @objc private nonisolated func bluetoothConnected(_ notification: IOBluetoothUserNotification,
                                                     device: IOBluetoothDevice) {
        guard let address = device.addressString else { return }
        Task { @MainActor in controller.bluetoothDidConnect(address: address) }
    }

    @objc private func macDidWake(_ notification: Notification) {
        controller.resumeIfConnected()
    }

    func applicationWillTerminate(_ notification: Notification) {
        bluetoothNotification?.unregister()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        controller.disconnect()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        !MainWindowTracker.shared.bringForward()
    }
}

@main
struct XM6ControlApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var profiles = EqualizerProfileStore()

    init() {
        ProbeMode.runIfRequested()
    }

    var body: some Scene {
        WindowGroup("XM6 Control", id: "main") {
            ContentView()
                .background(ControlSurfaceObserver(controller: appDelegate.controller))
                .environmentObject(appDelegate.controller)
                .environmentObject(appDelegate.settings)
                .environmentObject(profiles)
                .background(DashboardWindowReader())
                .frame(minWidth: 800, minHeight: 540)
        }
        .defaultLaunchBehavior(appDelegate.quietLaunch ? .suppressed : .automatic)
        .restorationBehavior(appDelegate.quietLaunch ? .disabled : .automatic)
        .defaultSize(width: 900, height: 600)
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) {}
            DashboardSettingsCommands()
        }

        // Menu bar controls: always one click away, even with the main window closed.
        // Icon-only label: the title+systemImage form reserves layout space for the
        // (invisible) title text, leaving an odd gap next to the icon.
        MenuBarExtra {
            CompactControlsView()
                .background(ControlSurfaceObserver(controller: appDelegate.controller))
                .environmentObject(appDelegate.controller)
                .environmentObject(appDelegate.settings)
                .environmentObject(profiles)
        } label: {
            MenuBarIcon()
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .frame(width: 480, height: 560)
                .environmentObject(appDelegate.controller)
                .environmentObject(appDelegate.settings)
                .environmentObject(profiles)
        }
        .restorationBehavior(appDelegate.quietLaunch ? .disabled : .automatic)
    }
}
