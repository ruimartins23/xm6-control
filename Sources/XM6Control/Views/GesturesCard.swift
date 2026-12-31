import SwiftUI
import SonyHeadphonesKit

/// What the touch panel does on this Mac. A section inside `BehaviorCard`.
struct GesturesSection: View {
    @EnvironmentObject private var gestures: GestureControls
    /// Observed for the hold setting, which the headphones keep.
    @EnvironmentObject private var controller: HeadphonesController

    var body: some View {
        CardSection("Touch Gestures", icon: "hand.tap") {
            VStack(alignment: .leading, spacing: 10) {
                SettingsRow("Handle gestures on this Mac") {
                    Toggle("Handle gestures on this Mac", isOn: $gestures.isEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }

                Text("Turn this on if tapping or swiping the right ear cup doesn\u{2019}t control the music on your Mac, and leave it off if it already does.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if gestures.isEnabled {
                    Divider()

                    ForEach(GestureControls.configurable, id: \.self) { gesture in
                        SettingsRow(gesture.label) {
                            Picker(gesture.label, selection: Binding(
                                get: { gestures.action(for: gesture) },
                                set: { gestures.setAction($0, for: gesture) }
                            )) {
                                ForEach(GestureAction.allCases) { Text($0.label).tag($0) }
                            }
                            .labelsHidden()
                            .controlSize(.small)
                            .fixedSize()
                        }
                    }
                }

                if let choice = gestures.holdChoice {
                    Divider()
                    holdRow(choice)
                }
            }
            .animation(Motion.transition, value: gestures.isEnabled)
        }
    }

    @ViewBuilder
    private func holdRow(_ choice: GestureControls.HoldChoice) -> some View {
        SettingsRow("Press and hold") {
            Picker("Press and hold", selection: Binding(
                get: { choice },
                set: { gestures.setHoldChoice($0) }
            )) {
                ForEach(assistants, id: \.self) {
                    Text($0.label).tag(GestureControls.HoldChoice.assistant($0))
                }
                Divider()
                // The Mac can only act on a hold while it handles gestures at all.
                ForEach(gestures.isEnabled ? GestureAction.allCases : [.nothing]) {
                    Text($0.label).tag(GestureControls.HoldChoice.action($0))
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
        }
        Text("The assistant is set on the headphones, so changing it affects your other devices too.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The other two are listed only while selected: Sony's needs setting up in Sony's
    /// app, and "in use elsewhere" isn't a choice.
    private var assistants: [HoldAssistant] {
        var list: [HoldAssistant] = [.device, .google]
        if let current = controller.holdAssistant, current != .none, !list.contains(current) {
            list.append(current)
        }
        return list
    }
}

private extension HoldAssistant {
    var label: String {
        switch self {
        case .device: return "Siri or Device Assistant"
        case .google: return "Google Assistant"
        case .sonyVoiceControl: return "Sony Voice Control"
        case .inUseOnAnotherDevice: return "Assistant on Another Device"
        case .none: return "None"
        }
    }
}

private extension HeadphoneGesture {
    var label: String {
        switch self {
        case .doubleTap: return "Double tap"
        case .swipeForward: return "Swipe forward"
        case .swipeBack: return "Swipe back"
        case .swipeUp: return "Swipe up"
        case .swipeDown: return "Swipe down"
        case .hold: return "Press and hold"
        }
    }
}
