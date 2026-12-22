import SwiftUI
import SonyHeadphonesKit

/// The headphones' own volume, for whichever device is playing. Shows nothing until they
/// have reported it: a slider at a guessed position could jump to something loud.
struct VolumeSlider: View {
    @EnvironmentObject private var controller: HeadphonesController

    private static let range = Double(SonyCommands.volumeRange.lowerBound)...Double(SonyCommands.volumeRange.upperBound)

    var body: some View {
        if let volume = controller.volume {
            let percent = Int((Double(volume) / Self.range.upperBound * 100).rounded())

            HStack(spacing: 8) {
                Image(systemName: volume == 0 ? "speaker.slash.fill" : "speaker.fill")
                    .frame(width: 14)
                // No `step`, which would draw 31 tick marks; the binding rounds instead.
                Slider(
                    value: Binding(
                        get: { Double(volume) },
                        set: { controller.setVolume(Int($0.rounded())) }
                    ),
                    in: Self.range
                )
                .accessibilityLabel("Volume")
                .accessibilityValue("\(percent) percent")
                Image(systemName: "speaker.wave.3.fill")
                Text("\(percent)%")
                    .monospacedDigit()
                    .frame(width: 34, alignment: .trailing)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .controlSize(.small)
            .help("Headphone volume")
        }
    }
}
