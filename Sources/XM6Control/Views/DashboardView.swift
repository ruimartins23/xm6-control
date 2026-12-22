import SwiftUI
import SonyHeadphonesKit

enum DashboardSection: String {
    case sound = "Sound"
    case devices = "Devices"
    case behavior = "Behavior"
    case settings = "Settings"

    var icon: String {
        switch self {
        case .sound: "waveform"
        case .devices: "laptopcomputer.and.iphone"
        case .behavior: "switch.2"
        case .settings: "gearshape"
        }
    }
}

struct DashboardView: View {
    @EnvironmentObject private var controller: HeadphonesController
    let section: DashboardSection

    var body: some View {
        Group {
            switch section {
            case .sound:
                SoundSection()
            case .settings:
                SettingsView()
            case .devices:
                Form { DevicesSection() }
            case .behavior:
                Form {
                    SpeakToChatSection()
                    WearDetectionSection()
                }
            }
        }
        .formStyle(.grouped)
        .toolbar {
            if section != .settings {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Refresh", systemImage: "arrow.clockwise") {
                        controller.refreshState()
                    }
                    .help("Re-read every setting from the headphones")

                    Button("Disconnect", systemImage: "eject") {
                        controller.disconnect()
                    }
                    .help("Disconnect from the headphones")
                }
            }
        }
    }
}

/// Shown inside a section when the headphones didn't answer the initial state query
/// for it. Controls still work, since writes are independent of reads.
struct StateNotReportedNote: View {
    var body: some View {
        Label("Current state not reported. Controls still work.", systemImage: "info.circle")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

struct LoadingRow: View {
    var body: some View {
        ProgressView()
            .controlSize(.small)
            .frame(maxWidth: .infinity)
    }
}
