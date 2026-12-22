import SwiftUI
import SonyHeadphonesKit

struct NoiseControlSection: View {
    @EnvironmentObject private var controller: HeadphonesController

    private var effectiveState: AmbientSoundState? {
        controller.ambientSound ?? (controller.initialStateTimedOut ? AmbientSoundState() : nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Noise Control").font(.title3.bold()).padding(.leading, 5)
            VStack(spacing: 10) {
                if let state = effectiveState {
                    if controller.ambientSound == nil {
                        StateNotReportedNote()
                    }
                    ModeSelector(
                        options: [
                            .init(value: .noiseCancelling, title: "Noise Canceling", icon: "person.wave.2.fill"),
                            .init(value: .ambientSound, title: "Ambient Sound", icon: "waveform.and.person.filled"),
                            .init(value: .off, title: "Off", icon: "xmark"),
                        ],
                        selection: state.mode,
                        select: { mode in
                            var updated = state
                            updated.mode = mode
                            controller.setAmbientSound(updated)
                        },
                        diameter: 50
                    )
                    if state.mode == .ambientSound {
                        ambientOptions(state)
                    }
                } else {
                    LoadingRow()
                }
            }
            .soundPanel()
        }
    }

    private func ambientOptions(_ state: AmbientSoundState) -> some View {
        HStack(spacing: 10) {
            Text("Ambient level")
            Slider(value: Binding(
                get: { Double(state.level) },
                set: { newValue in
                    var updated = state
                    updated.level = Int(newValue.rounded())
                    controller.setAmbientSound(updated)
                }
            ), in: 1...20, step: 1)
            .accessibilityLabel("Ambient level")
            Text("\(state.level)")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 20, alignment: .trailing)
            Toggle("Focus on Voice", isOn: Binding(
                get: { state.focusOnVoice },
                set: { newValue in
                    var updated = state
                    updated.focusOnVoice = newValue
                    controller.setAmbientSound(updated)
                }
            ))
            .toggleStyle(.switch)
            .padding(.leading, 16)
        }
    }
}
