import Foundation

/// The ambient sound mode the app selects each time it connects.
public enum AmbientSoundOnConnect: String, CaseIterable, Sendable {
    /// Leave the headphones as they are.
    case keep
    /// The last state the app set or saw: mode, ambient level and Focus on Voice.
    case lastUsed
    /// Noise Cancelling instead of Off. Ambient Sound stays.
    case noiseCancellingIfOff
    case noiseCancelling
    case ambientSound
    case off

    /// The state to write when the headphones report `reported`, or nil to write nothing.
    ///
    /// A reported mode of nil means Noise Cancelling or Off. It never equals a choice, so
    /// the choice is written, which is right in both cases.
    func startupState(for reported: AmbientSoundState, lastUsed: AmbientSoundState?) -> AmbientSoundState? {
        var desired = reported
        switch self {
        case .keep:
            return nil
        case .lastUsed:
            guard let lastUsed else { return nil }
            desired.mode = lastUsed.mode
            desired.level = lastUsed.level
            desired.focusOnVoice = lastUsed.focusOnVoice
        case .noiseCancellingIfOff:
            if desired.mode != .ambientSound { desired.mode = .noiseCancelling }
        case .noiseCancelling:
            desired.mode = .noiseCancelling
        case .ambientSound:
            desired.mode = .ambientSound
            // Level 0 lets no outside sound in.
            if desired.level == 0 { desired.level = 15 }
        case .off:
            desired.mode = .off
        }
        return desired == reported ? nil : desired
    }
}
