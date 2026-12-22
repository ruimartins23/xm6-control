import SwiftUI
import SonyHeadphonesKit

struct HeaderView: View {
    @EnvironmentObject private var controller: HeadphonesController

    var body: some View {
        VStack(spacing: 8) {
            HeadphoneImage()
                .frame(width: 144, height: 144)
                .shadow(color: .black.opacity(0.15), radius: 10, y: 6)
                .accessibilityHidden(true)

            Text(controller.deviceName ?? "WH-1000XM6")
                .font(.title2.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            HStack(spacing: 7) {
                Circle()
                    .fill(controller.connectionState == .connected ? Color.green : .secondary)
                    .frame(width: 9, height: 9)
                Text(status)
            }

            if controller.connectionState == .connected {
                if let battery = controller.battery {
                    BatteryLabel(level: battery.level, isCharging: battery.isCharging)
                } else {
                    Text(controller.initialStateTimedOut ? "Battery unavailable" : "Loading battery…")
                        .foregroundStyle(.secondary)
                }
                if let playing = controller.devices?.first(where: \.isPlayback)?.name {
                    Label(playing, systemImage: "speaker.wave.2.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private var status: String {
        switch controller.connectionState {
        case .connected: "Connected"
        case .connecting, .initializing: "Connecting…"
        case .searching: "Searching…"
        case .disconnected, .failed: "Not Connected"
        }
    }
}

/// Battery as the system shows it for Bluetooth accessories: the SF battery glyph
/// and a percentage, tinted only when it needs attention.
struct BatteryLabel: View {
    let level: Int
    let isCharging: Bool

    var body: some View {
        Label {
            Text("\(level)%").monospacedDigit()
        } icon: {
            Image(systemName: symbol)
                .symbolRenderingMode(isCharging ? .multicolor : .hierarchical)
                .foregroundStyle(level < 20 && !isCharging ? Color.red : Color.secondary)
        }
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Battery \(level) percent\(isCharging ? ", charging" : "")")
    }

    private var symbol: String {
        if isCharging { return "battery.100percent.bolt" }
        switch level {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }
}
