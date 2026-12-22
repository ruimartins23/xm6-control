import Foundation

/// The ambient sound mode that the app selects when it connects to the headphones.
///
/// The app applies it once, to the first ambient sound report after a connect. It
/// mirrors later reports without change, for example a change made with the button
/// on the headphones.
public enum AmbientSoundOnConnect: String, CaseIterable, Sendable {
    /// Noise Cancelling instead of Off, and an ambient level of 15 instead of 0.
    case noiseCancellingIfOff
    /// The state that the headphones report.
    case keep
    /// The last state that the app set or saw: mode, ambient level and Focus on Voice.
    case lastUsed
    case noiseCancelling
    case ambientSound
    case off

    /// The state to write when the headphones report `reported`, or `nil` when the
    /// reported state is already correct.
    ///
    /// - Parameter lastUsed: the last state that the app set or saw, for `.lastUsed`.
    ///   `nil` when the app has no saved state; the reported state then stays.
    public func startupState(
        for reported: AmbientSoundState,
        lastUsed: AmbientSoundState? = nil
    ) -> AmbientSoundState? {
        var desired = reported
        switch self {
        case .noiseCancellingIfOff:
            if desired.mode == .off { desired.mode = .noiseCancelling }
            if desired.level == 0 { desired.level = 15 }
        case .keep:
            return nil
        case .lastUsed:
            guard let lastUsed else { return nil }
            // The subtype and the wind-noise byte stay as reported: they describe
            // the protocol dialect of the firmware, not a user choice.
            desired.mode = lastUsed.mode
            desired.level = lastUsed.level
            desired.focusOnVoice = lastUsed.focusOnVoice
        case .noiseCancelling:
            desired.mode = .noiseCancelling
        case .ambientSound:
            desired.mode = .ambientSound
            // An ambient level of 0 lets no outside sound in.
            if desired.level == 0 { desired.level = 15 }
        case .off:
            desired.mode = .off
        }
        return desired == reported ? nil : desired
    }
}
