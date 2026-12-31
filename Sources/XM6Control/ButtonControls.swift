import Foundation
import Combine
import SonyHeadphonesKit

/// What a press of the NC/AMB button does on this Mac.
enum ButtonAction: String, CaseIterable, Identifiable {
    case playPause, nextTrack, previousTrack, noiseControl, speakToChat, listeningMode, nothing

    var id: Self { self }

    var label: String {
        switch self {
        case .playPause: return "Play/Pause"
        case .nextTrack: return "Next Track"
        case .previousTrack: return "Previous Track"
        case .noiseControl: return "Noise Control On/Off"
        case .speakToChat: return "Speak-to-Chat On/Off"
        case .listeningMode: return "Next Listening Mode"
        case .nothing: return "Do Nothing"
        }
    }
}

/// Carries out presses of the NC/AMB button on the Mac.
///
/// Two presses, three presses and a hold do nothing by themselves unless a Quick Access
/// service was set up in Sony's app, so they are free to assign, and do nothing here until
/// they are. One press is left out: the headphones always switch noise control on it and
/// accept nothing else, only a choice of modes (`NoiseControlCycle`).
@MainActor
final class ButtonControls: ObservableObject {
    static let configurable: [ButtonPress] = [.double, .triple, .hold]
    private static let actionsKey = "buttonActions"

    @Published private var chosen: [String: String] {
        didSet { UserDefaults.standard.set(chosen, forKey: Self.actionsKey) }
    }

    private let controller: HeadphonesController
    private var subscription: AnyCancellable?

    init(controller: HeadphonesController) {
        self.controller = controller
        chosen = UserDefaults.standard.dictionary(forKey: Self.actionsKey) as? [String: String] ?? [:]
        subscription = controller.buttonPresses.sink { [weak self] in self?.perform($0) }
    }

    func action(for press: ButtonPress) -> ButtonAction {
        chosen[press.rawValue].flatMap(ButtonAction.init(rawValue:)) ?? .nothing
    }

    func setAction(_ action: ButtonAction, for press: ButtonPress) {
        chosen[press.rawValue] = action.rawValue
    }

    private func perform(_ press: ButtonPress) {
        guard Self.configurable.contains(press) else { return }
        switch action(for: press) {
        case .playPause: sendMedia(.togglePlayPause)
        case .nextTrack: sendMedia(.nextTrack)
        case .previousTrack: sendMedia(.previousTrack)
        case .noiseControl: controller.toggleNoiseControl()
        case .speakToChat:
            guard let enabled = controller.speakToChatEnabled else { return }
            controller.setSpeakToChatEnabled(!enabled)
        case .listeningMode:
            let modes = ListeningMode.allCases
            guard let index = controller.listeningMode.flatMap(modes.firstIndex(of:)) else { return }
            controller.setListeningMode(modes[(index + 1) % modes.count])
        case .nothing: break
        }
    }

    /// With two devices connected, a press meant for music on the phone must not start the
    /// Mac's.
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
