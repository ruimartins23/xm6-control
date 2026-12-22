import SwiftUI
import SonyHeadphonesKit

struct HeaderView: View {
    @EnvironmentObject private var controller: HeadphonesController
    @EnvironmentObject private var profileStore: EqualizerProfileStore
    @Environment(\.openWindow) private var openWindow

    /// Wide windows have room for a summary of the current state beside the name.
    var showsSummary = false

    var body: some View {
        HStack(spacing: 14) {
            HeadphoneImage()
                .shadow(color: Color.black.opacity(0.35), radius: 8, y: 5)
                .frame(width: 76, height: 76)

            VStack(alignment: .leading, spacing: 6) {
                Text(controller.deviceName ?? "WH-1000XM6")
                    .font(.title2.weight(.semibold))
                    .lineLimit(1)
                batteryStatus
            }

            Spacer(minLength: 12)

            if showsSummary { glanceSummary }

            actionsMenu
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Everything that acts on the app or the connection rather than on the sound. Used
    /// rarely, so it takes one button instead of a row along the bottom of the window.
    private var actionsMenu: some View {
        Menu {
            Button("Refresh") { controller.refreshState() }
            Button("Open Desktop Widget") { openWindow(id: "desktop-widget") }
            OpenSettingsButton()
            Divider()
            Button("Disconnect") { controller.disconnect() }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 17))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Refresh, widget, settings and disconnect")
        .accessibilityLabel("More actions")
    }

    /// What is on the headphones right now, without scanning four cards for it.
    private var glanceSummary: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let mode = controller.ambientSound?.mode {
                glanceRow("Noise control", ambientLabel(mode))
            }
            if let listening = controller.listeningMode {
                glanceRow("Listening", listening.label)
            }
            if controller.equalizer != nil {
                glanceRow("Equalizer", profileStore.displayName(for: controller.equalizer))
            }
            if let playing = controller.devices?.first(where: { $0.isPlayback })?.name {
                glanceRow("Playing on", playing)
            }
        }
        .frame(width: 240, alignment: .leading)
    }

    private func glanceRow(_ key: String, _ value: String) -> some View {
        HStack(spacing: 10) {
            Text(key)
                .foregroundStyle(.tertiary)
            Spacer(minLength: 8)
            Text(value)
                .foregroundStyle(.secondary)
                .fontWeight(.medium)
                .lineLimit(1)
        }
        .font(.caption)
    }

    private func ambientLabel(_ mode: AmbientSoundMode) -> String {
        switch mode {
        case .noiseCancelling: return "Noise Canceling"
        case .ambientSound: return "Ambient Sound"
        case .off: return "Off"
        }
    }

    @ViewBuilder
    private var batteryStatus: some View {
        if let battery = controller.battery {
            BatteryGauge(level: battery.level, isCharging: battery.isCharging)
        } else if controller.initialStateTimedOut {
            Text("Battery level not reported")
                .font(.footnote)
                .foregroundStyle(.tertiary)
        } else {
            Text("Loading battery\u{2026}")
                .font(.footnote)
                .foregroundStyle(.tertiary)
        }
    }
}

/// A drawn battery gauge rather than an SF Symbol plus a number: the fill level is
/// readable at a glance, and it gives the header a piece of real instrumentation
/// instead of another line of text.
struct BatteryGauge: View {
    let level: Int
    let isCharging: Bool

    private static let bodyWidth: CGFloat = 30
    private static let bodyHeight: CGFloat = 14
    private static let inset: CGFloat = 2
    /// Squared-off with a terminal nub, not a capsule: a rounded pill with a partial
    /// fill reads as a switch sitting in the off position rather than as a battery.
    private static let corner: CGFloat = 3.5

    private var tint: Color {
        if isCharging { return .green }
        switch level {
        case ..<20: return .red
        case ..<40: return .orange
        default: return .green
        }
    }

    private var fillWidth: CGFloat {
        let usable = Self.bodyWidth - Self.inset * 2
        let clamped = CGFloat(min(max(level, 0), 100)) / 100
        // Never fully empty, so the gauge still reads as a gauge at 1%.
        return max(3, usable * clamped)
    }

    var body: some View {
        HStack(spacing: 7) {
            HStack(spacing: 1.5) {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: Self.corner)
                        .fill(Color.black.opacity(0.28))

                    RoundedRectangle(cornerRadius: Self.corner - Self.inset)
                        .fill(
                            LinearGradient(
                                colors: [tint, tint.opacity(0.72)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: fillWidth, height: Self.bodyHeight - Self.inset * 2)
                        .padding(.leading, Self.inset)

                    if isCharging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.45), radius: 1)
                            .frame(width: Self.bodyWidth, alignment: .center)
                    }
                }
                .frame(width: Self.bodyWidth, height: Self.bodyHeight)
                .overlay(
                    RoundedRectangle(cornerRadius: Self.corner).strokeBorder(
                        LinearGradient(
                            colors: [Color.black.opacity(0.30), Color.white.opacity(0.14)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                )

                // Terminal cap.
                RoundedRectangle(cornerRadius: 1)
                    .fill(Color.primary.opacity(0.35))
                    .frame(width: 2, height: 5)
            }

            Text("\(level)%")
                .font(.footnote.weight(.medium).monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Battery \(level) percent\(isCharging ? ", charging" : "")")
    }
}
