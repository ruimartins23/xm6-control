import SwiftUI
import SonyHeadphonesKit

/// What the NC/AMB button on the left ear cup does. A section inside `BehaviorCard`.
struct ButtonSection: View {
    @EnvironmentObject private var button: ButtonControls
    @EnvironmentObject private var controller: HeadphonesController

    var body: some View {
        CardSection("NC/AMB Button", icon: "button.programmable") {
            VStack(alignment: .leading, spacing: 10) {
                if let cycle = controller.noiseControlCycle {
                    row("Press once", selection: Binding(
                        get: { cycle },
                        set: { controller.setNoiseControlCycle($0) }
                    )) {
                        ForEach(NoiseControlCycle.allCases) { Text($0.label).tag($0) }
                    }
                    caption("One press always switches noise control. The headphones keep this choice, so it applies to your other devices too.")
                    Divider()
                }

                ForEach(ButtonControls.configurable, id: \.self) { press in
                    row(press.label, selection: Binding(
                        get: { button.action(for: press) },
                        set: { button.setAction($0, for: press) }
                    )) {
                        ForEach(ButtonAction.allCases) { Text($0.label).tag($0) }
                    }
                }
                caption("These work while this app is running and connected.")
            }
        }
    }

    private func row<Value: Hashable, Options: View>(
        _ label: String, selection: Binding<Value>, @ViewBuilder options: () -> Options
    ) -> some View {
        SettingsRow(label) {
            Picker(label, selection: selection, content: options)
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private extension NoiseControlCycle {
    var label: String {
        switch self {
        case .noiseCancellingAmbientOff: return "Noise Canceling/Ambient/Off"
        case .noiseCancellingAmbient: return "Noise Canceling/Ambient"
        case .noiseCancellingOff: return "Noise Canceling/Off"
        case .ambientOff: return "Ambient/Off"
        }
    }
}

private extension ButtonPress {
    var label: String {
        switch self {
        case .single: return "Press once"
        case .double: return "Press twice"
        case .triple: return "Press three times"
        case .hold: return "Press and hold"
        }
    }
}
