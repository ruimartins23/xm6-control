import SwiftUI
import ServiceManagement
import SonyHeadphonesKit

/// App preferences, in the standard ⌘, window rather than as checkboxes under the
/// headphone controls they have nothing to do with.
struct SettingsView: View {
    @EnvironmentObject private var controller: HeadphonesController
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: Binding(
                    get: { settings.launchAtLogin },
                    set: { settings.setLaunchAtLogin($0) }
                ))
            } footer: {
                if settings.launchAtLoginStatus == .requiresApproval {
                    HStack {
                        Text("Allow XM6 Control in Login Items to finish turning this on.")
                        Button("Open Login Items") {
                            SMAppService.openSystemSettingsLoginItems()
                        }
                        .buttonStyle(.link)
                    }
                } else if let error = settings.launchAtLoginError {
                    Text(error).foregroundStyle(.red)
                } else {
                    Text("Starts XM6 Control when you log in, so the menu bar panel and the widget are ready.")
                }
            }

            Section {
                Toggle("Show only in the menu bar", isOn: $settings.menuBarOnly)
            } footer: {
                Text("Starts without a window or Dock icon. Choose Open XM6 Control in the menu bar to show the window.")
            }

            Section {
                Picker("Mode on connect", selection: $controller.ambientSoundOnConnect) {
                    ForEach(AmbientSoundOnConnect.allCases, id: \.self) { option in
                        Text(option.title).tag(option)
                    }
                }
            } header: {
                Text("Headphones")
            } footer: {
                Text(controller.ambientSoundOnConnect.explanation)
            }

            Section {
                Toggle("Release controls when idle", isOn: $controller.releaseWhenIdle)
            } footer: {
                Text("After 20 seconds without an open panel, window or command, Sony Sound Connect can take over. Audio stays connected. Open the controls or tap the widget to reconnect without changing the current mode.")
            }

            Section {
                LabeledContent("Desktop & Notification Center") {
                    Text("Edit Widgets\u{2026}, then XM6 Control")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Widget")
            } footer: {
                Text("Right-click the desktop or open Notification Center and choose Edit Widgets to add the XM6 widget.")
            }

            Section {
                Toggle("Write protocol log", isOn: $controller.protocolLoggingEnabled)
                LabeledContent("Protocol", value: protocolText)
            } header: {
                Text("Diagnostics")
            } footer: {
                Text("Writes a hex transcript of every frame to protocol.log in Application Support.")
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 560)
    }

    private var protocolText: String {
        switch controller.protocolVersion {
        case .v2: return "Sony v2"
        case .v1: return "Sony v1"
        case .unknown: return "Not identified"
        }
    }
}

private extension AmbientSoundOnConnect {
    var explanation: String {
        switch self {
        case .noiseCancellingIfOff: return "Turns on noise canceling if the controls are off. A zero ambient level becomes 15."
        case .keep: return "Keeps the current headphone settings."
        case .lastUsed: return "Restores the last mode, ambient level and Focus on Voice seen by this Mac."
        default: return "Selects this mode when connecting to the headphones."
        }
    }

    var title: String {
        switch self {
        case .noiseCancellingIfOff: return "Noise Canceling if Off"
        case .keep: return "No change"
        case .lastUsed: return "Last used"
        case .noiseCancelling: return "Noise Canceling"
        case .ambientSound: return "Ambient Sound"
        case .off: return "Off"
        }
    }
}
