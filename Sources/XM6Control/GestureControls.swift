import Foundation
import Combine
import SonyHeadphonesKit

/// What a gesture does on this Mac.
enum GestureAction: String, CaseIterable, Identifiable {
    case playPause, nextTrack, previousTrack, noiseControl, nothing

    var id: Self { self }

    var label: String {
        switch self {
        case .playPause: return "Play/Pause"
        case .nextTrack: return "Next Track"
        case .previousTrack: return "Previous Track"
        case .noiseControl: return "Noise Canceling/Ambient"
        case .nothing: return "Do Nothing"
        }
    }
}

/// Carries out touch panel gestures on the Mac.
///
/// The headphones also send their own play and skip commands over Bluetooth, and nothing
/// can stop them from doing so. Some setups ignore those, which is what this is for; where
/// they do work, handling the gesture here as well would do everything twice. So it is off
/// until someone turns it on. Swiping up and down is left out: that volume change happens
/// inside the headphones and always works.
@MainActor
final class GestureControls: ObservableObject {
    static let configurable: [HeadphoneGesture] = [.doubleTap, .swipeForward, .swipeBack]
    private static let enabledKey = "gestureControlsEnabled"
    private static let actionsKey = "gestureActions"

    @Published var isEnabled: Bool {
        didSet { UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey) }
    }
    /// Only the choices that were made; everything else follows the defaults.
    @Published private var chosen: [String: String] {
        didSet { UserDefaults.standard.set(chosen, forKey: Self.actionsKey) }
    }

    private let controller: HeadphonesController
    private var subscription: AnyCancellable?

    init(controller: HeadphonesController) {
        self.controller = controller
        isEnabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
        chosen = UserDefaults.standard.dictionary(forKey: Self.actionsKey) as? [String: String] ?? [:]
        subscription = controller.gestures.sink { [weak self] in self?.perform($0) }
    }

    func action(for gesture: HeadphoneGesture) -> GestureAction {
        if let action = chosen[gesture.rawValue].flatMap(GestureAction.init(rawValue:)) { return action }
        switch gesture {
        case .doubleTap: return .playPause
        case .swipeForward: return .nextTrack
        case .swipeBack: return .previousTrack
        case .swipeUp, .swipeDown, .hold: return .nothing
        }
    }

    func setAction(_ action: GestureAction, for gesture: HeadphoneGesture) {
        chosen[gesture.rawValue] = action.rawValue
    }

    // MARK: - Press and hold

    /// Holding the panel either starts an assistant, which the headphones do themselves, or
    /// leaves the gesture to this Mac. One menu covers both.
    enum HoldChoice: Hashable {
        case assistant(HoldAssistant)
        case action(GestureAction)
    }

    /// Nil until the headphones have said what holding does.
    var holdChoice: HoldChoice? {
        guard let assistant = controller.holdAssistant else { return nil }
        guard assistant == .none else { return .assistant(assistant) }
        return .action(isEnabled ? action(for: .hold) : .nothing)
    }

    func setHoldChoice(_ choice: HoldChoice) {
        switch choice {
        case .assistant(let assistant):
            controller.setHoldAssistant(assistant)
        case .action(let action):
            setAction(action, for: .hold)
            controller.setHoldAssistant(.none)
        }
    }

    private func perform(_ gesture: HeadphoneGesture) {
        guard isEnabled else { return }
        // The hold is reported even when it started an assistant.
        if gesture == .hold, controller.holdAssistant != HoldAssistant.none { return }
        switch action(for: gesture) {
        case .playPause: sendMedia(.togglePlayPause)
        case .nextTrack: sendMedia(.nextTrack)
        case .previousTrack: sendMedia(.previousTrack)
        case .noiseControl: controller.toggleAmbientSound()
        case .nothing: break
        }
    }

    /// With two devices connected, a gesture meant for music on the phone must not start
    /// the Mac's.
    private func sendMedia(_ command: MediaRemote.Command) {
        guard !controller.isPlayingFromAnotherDevice else { return }
        MediaRemote.send(command)
    }
}

/// Sends a command to whichever app macOS considers the current player.
///
/// A private framework, loaded at runtime. The public way, posting media key events, needs
/// the Accessibility permission, which macOS forgets on every ad-hoc-signed rebuild.
private enum MediaRemote {
    enum Command: Int32 {
        case togglePlayPause = 2, nextTrack = 4, previousTrack = 5
    }

    private typealias SendCommand = @convention(c) (Int32, CFDictionary?) -> Bool

    private static let sendCommand: SendCommand? = {
        guard let framework = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY),
              let symbol = dlsym(framework, "MRMediaRemoteSendCommand") else { return nil }
        return unsafeBitCast(symbol, to: SendCommand.self)
    }()

    static func send(_ command: Command) {
        _ = sendCommand?(command.rawValue, nil)
    }
}
