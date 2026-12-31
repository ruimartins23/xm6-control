import SwiftUI
import SonyHeadphonesKit

/// What the touch panel does on this Mac. A section inside `BehaviorCard`.
struct GesturesSection: View {
    @EnvironmentObject private var gestures: GestureControls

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
            }
            .animation(Motion.transition, value: gestures.isEnabled)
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
        }
    }
}
