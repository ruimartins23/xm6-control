import Foundation
import Combine

/// Every delay the session depends on, in seconds. Tests pass shorter ones.
struct SessionTiming {
    var connectTimeout = 8.0
    var initRetry = 1.25
    var ackTimeout = 1.5
    var stateTimeout = 6.0
    /// How long a slider has to rest before its value is sent.
    var coalesce = 0.12
    /// How long both halves of a listening mode change get to be confirmed.
    var listeningModeSettle = 2.0
    /// Between volume writes during a drag, and how long the last gets to be confirmed.
    var volumeInterval = 0.08
    var volumeSettle = 1.5
    /// After a link comes up or a channel closes, before acting on it.
    var linkSettle = 2.0
    var reconnectDelays = [2.0, 5.0, 15.0]
    /// A session that lasted this long earns a fresh set of retries.
    var stableSession = 60.0
}

/// Orchestrates the connection lifecycle, the stop-and-wait sequence-number/ACK
/// handshake, and the outbound command queue for a single Sony headset, and exposes
/// the decoded device state as `@Published` properties for SwiftUI.
///
/// Sequence-number handling mirrors Gadgetbridge's `SonyHeadphonesProtocol.java`
/// exactly: a single shared alternating bit. We encode our own commands with the
/// current value; when the device ACKs, we adopt the ACK's sequence number as the new
/// current value. When the device sends us an unsolicited RET/NOTIFY, we reply with an
/// ACK carrying the complement of our current value.
@MainActor
public final class HeadphonesController: ObservableObject {
    @Published public private(set) var connectionState: ConnectionState = .disconnected
    @Published public private(set) var deviceName: String?
    @Published public private(set) var protocolVersion: ProtocolVersion = .unknown
    @Published public private(set) var pairedDevices: [PairedDeviceInfo] = []

    @Published public private(set) var ambientSound: AmbientSoundState? {
        didSet {
            guard let state = ambientSound, let mode = state.mode else { return }
            defaults.set(
                ["mode": mode.rawValue, "level": state.level, "focusOnVoice": state.focusOnVoice],
                forKey: "lastUsedAmbientSound"
            )
            if mode != .off { defaults.set(mode.rawValue, forKey: "lastActiveNoiseControl") }
        }
    }
    @Published public private(set) var battery: BatteryStatus?
    /// Within `SonyCommands.volumeRange`.
    @Published public private(set) var volume: Int?
    @Published public private(set) var speakToChatEnabled: Bool?
    @Published public private(set) var speakToChatConfig: SpeakToChatConfigState?
    @Published public private(set) var automaticPowerOff: AutomaticPowerOffMode?
    @Published public private(set) var pauseWhenTakenOff: Bool?
    /// What one press of the NC/AMB button switches between. Nil until reported.
    @Published public private(set) var noiseControlCycle: NoiseControlCycle?
    @Published public private(set) var equalizer: EqualizerState?
    @Published public private(set) var listeningMode: ListeningMode?
    @Published public private(set) var bgmRoomSize: BGMRoomSize?
    @Published public private(set) var devices: [MultipointDevice]?

    /// Presses of the NC/AMB button, as they happen.
    public let buttonPresses = PassthroughSubject<ButtonPress, Never>()
    private var lastReceived: SonyMessage?

    /// Raw BGM/cinema flags as last reported; listeningMode is derived from them.
    private var bgmEnabled = false
    private var cinemaEnabled = false
    @Published public private(set) var lastError: String?
    /// Set when the headphones connected but didn't report some state within a few
    /// seconds. The UI uses this to stop showing spinners and offer optimistic
    /// controls instead (writes still work even when the initial read was ignored).
    @Published public private(set) var initialStateTimedOut = false

    /// Persists across launches; when off, the protocol log does zero disk I/O.
    @Published public var protocolLoggingEnabled: Bool {
        didSet {
            defaults.set(protocolLoggingEnabled, forKey: "protocolLoggingEnabled")
            protocolLog.isEnabled = protocolLoggingEnabled
        }
    }

    /// Applied once per connection, to the first ambient sound report. Persists.
    @Published public var ambientSoundOnConnect: AmbientSoundOnConnect {
        didSet { defaults.set(ambientSoundOnConnect.rawValue, forKey: "ambientSoundOnConnect") }
    }
    private var didApplyAmbientSoundOnConnect = false

    private var lastUsedAmbientSound: AmbientSoundState? {
        guard let saved = defaults.dictionary(forKey: "lastUsedAmbientSound"),
              let mode = (saved["mode"] as? String).flatMap(AmbientSoundMode.init(rawValue:)),
              let level = saved["level"] as? Int,
              let focusOnVoice = saved["focusOnVoice"] as? Bool else { return nil }
        return AmbientSoundState(mode: mode, focusOnVoice: focusOnVoice, level: level)
    }

    private let defaults: UserDefaults
    private let connection: HeadphonesTransport
    private let timing: SessionTiming
    private let frameParser = FrameParser()
    private let protocolLog = ProtocolLog()

    private var sequenceNumber: UInt8 = 0
    private var outgoingQueue: [(SonyMessageType, [UInt8])] = []
    private var awaitingAck = false
    /// The command waiting for its ACK, kept so it can be sent once more.
    private var inFlight: SonyMessage?
    private var didResend = false
    private var ackTimeoutTask: Task<Void, Never>?
    private var initRetryTask: Task<Void, Never>?
    private var stateTimeoutTask: Task<Void, Never>?
    private var connectTimeoutTask: Task<Void, Never>?
    private var equalizerWriteTask: Task<Void, Never>?
    private var ambientWriteTask: Task<Void, Never>?
    private var listeningModeTask: Task<Void, Never>?
    private var volumeWriteTask: Task<Void, Never>?
    private var volumeSettleTask: Task<Void, Never>?
    /// Where the slider was put, until the headphones confirm it.
    private var targetVolume: Int?
    private var lastSentVolume: Int?
    private var pendingListeningMode: ListeningMode?
    private var hasListeningModeReport = false
    private var reconnectTask: Task<Void, Never>?
    private var reconnectAttempts = 0
    private var connectedSince: Date?
    /// The current attempt was started by the app rather than by a click.
    private var isAutoReconnecting = false
    private var initRetryCount = 0
    private var connectRetryCount = 0
    private var connectTarget: (address: String, name: String?)?

    public convenience init() {
        self.init(connection: RFCOMMConnection(), timing: SessionTiming())
    }

    init(connection: HeadphonesTransport, timing: SessionTiming, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.connection = connection
        self.timing = timing
        protocolLoggingEnabled = defaults.bool(forKey: "protocolLoggingEnabled")
        ambientSoundOnConnect = defaults.string(forKey: "ambientSoundOnConnect")
            .flatMap(AmbientSoundOnConnect.init(rawValue:)) ?? .keep
        protocolLog.isEnabled = protocolLoggingEnabled
        connection.onEvent = { [weak self] event in
            guard let self else { return }
            Task { @MainActor in
                self.handle(event)
            }
        }
    }

    // MARK: - Public API

    public func refreshPairedDevices() {
        pairedDevices = RFCOMMConnection.pairedDevices()
    }

    /// Attempts to find and connect to a paired WH-1000XM6. If none is found by name,
    /// call `refreshPairedDevices()` and let the user pick manually via `connect(toAddress:)`.
    public func autoConnect() {
        refreshPairedDevices()
        if let match = RFCOMMConnection.findLikelyXM6() {
            connect(toAddress: match.id, name: match.name)
        } else {
            stopPendingWork()
            connectTarget = nil
            lastError = "Couldn't find a paired \u{201c}WH-1000XM6\u{201d}. Pair it in System Settings \u{2192} Bluetooth first, or pick it from the list below."
            connectionState = .failed(lastError ?? "")
        }
    }

    public func connect(toAddress address: String, name: String?) {
        connectRetryCount = 0
        reconnectAttempts = 0
        isAutoReconnecting = false
        connectTarget = (address, name)
        attemptConnect()
    }

    private func attemptConnect() {
        guard let target = connectTarget else { return }
        // Tear down any live channel first; connecting on top of an open RFCOMM
        // channel leaks it and leaves two delegates fighting over one session.
        connection.disconnect()
        resetSessionState()
        deviceName = target.name
        connectionState = .connecting
        lastError = nil
        protocolLog.startSession(deviceName: target.name)
        connection.connect(toDeviceAddress: target.address)
        startConnectTimeout()
    }

    /// Nothing in the connect path (ACL link-up, SDP query, RFCOMM channel open) is
    /// guaranteed to call back: if the headset is busy talking to a phone, or the link
    /// is half-torn-down from a previous session, IOBluetooth simply goes quiet. Without
    /// this the UI spins on "Connecting…" forever. One silent retry covers the common
    /// stale-link case; after that, say so instead of pretending we're still working.
    private func startConnectTimeout() {
        connectTimeoutTask?.cancel()
        connectTimeoutTask = after(timing.connectTimeout) { $0.handleConnectTimeout() }
    }

    private func handleConnectTimeout() {
        guard connectionState == .connecting || connectionState == .initializing else { return }
        guard connectRetryCount < 1 else {
            fail("The headphones didn\u{2019}t answer. Make sure they\u{2019}re on and connected as an audio device, then try again.")
            return
        }
        connectRetryCount += 1
        attemptConnect()
    }

    public func disconnect() {
        stopPendingWork()
        connectTarget = nil
        connectedSince = nil
        connection.disconnect()
        lastError = nil
        connectionState = .disconnected
    }

    /// Ends the session with an error. The channel is always closed: the headphones
    /// serve one at a time, so a dead one left open locks every other client out.
    private func fail(_ message: String) {
        stopPendingWork()
        connection.disconnect()
        lastError = message
        connectionState = .failed(message)
        scheduleReconnect()
    }

    /// Drops everything still waiting to happen in the current session, so nothing fires
    /// later and overwrites the state that replaced it.
    private func stopPendingWork() {
        outgoingQueue.removeAll()
        awaitingAck = false
        inFlight = nil
        pendingListeningMode = nil
        targetVolume = nil
        lastSentVolume = nil
        for task in [ackTimeoutTask, initRetryTask, stateTimeoutTask, connectTimeoutTask,
                     equalizerWriteTask, ambientWriteTask, listeningModeTask, volumeWriteTask,
                     volumeSettleTask, reconnectTask] {
            task?.cancel()
        }
        volumeWriteTask = nil
        equalizerWriteTask = nil
        ambientWriteTask = nil
    }

    private func after(
        _ seconds: Double, _ body: @escaping @MainActor (HeadphonesController) -> Void
    ) -> Task<Void, Never> {
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            body(self)
        }
    }

    // MARK: - Reconnecting

    private var isIdle: Bool {
        switch connectionState {
        case .disconnected, .failed: return true
        default: return false
        }
    }

    /// Retries a session that broke, a few times and only while the headphones are still
    /// linked to this Mac, so it never pulls them away from another device. A first
    /// attempt that fails is left alone: its message matters more than a retry.
    private func scheduleReconnect() {
        let heldFor = connectedSince.map { Date().timeIntervalSince($0) }
        connectedSince = nil
        guard heldFor != nil || isAutoReconnecting else { return }
        if let heldFor, heldFor > timing.stableSession { reconnectAttempts = 0 }
        guard reconnectAttempts < timing.reconnectDelays.count else { return }
        let delay = timing.reconnectDelays[reconnectAttempts]
        reconnectAttempts += 1
        reconnect(after: delay)
    }

    private func reconnect(after seconds: Double) {
        reconnectTask?.cancel()
        reconnectTask = after(seconds) { controller in
            guard controller.isIdle, let target = controller.connectTarget,
                  controller.connection.isDeviceConnected(target.address) else { return }
            controller.isAutoReconnecting = true
            controller.connectRetryCount = 0
            controller.attemptConnect()
        }
    }

    /// The headphones closed the channel themselves. If they are still linked to the Mac,
    /// another app has most likely taken over the controls (Sony's phone app does this),
    /// and reconnecting at once would take them straight back. If the link went too, they
    /// were switched off or moved away, and `deviceConnected` picks them up later.
    private func handleRemoteClose() {
        guard connectedSince != nil else {
            if !isIdle { fail("The headphones closed the connection before answering. Another device may be using their controls.") }
            return
        }
        stopPendingWork()
        connectedSince = nil
        lastError = nil
        connectionState = .disconnected
        // The link takes a moment to go down after the channel does.
        reconnectTask = after(timing.linkSettle) { controller in
            guard controller.isIdle, let target = controller.connectTarget else { return }
            controller.lastError = controller.connection.isDeviceConnected(target.address)
                ? "Another device may have taken over the controls. Connect again when you want them back here."
                : "The headphones disconnected. The app connects again when they\u{2019}re back."
        }
    }

    /// Re-requests all device state (e.g. after the initial read timed out).
    public func refreshState() {
        guard connectionState == .connected else { return }
        requestFullState()
    }

    // MARK: - Raw access (developer tooling)

    /// Called for every decoded inbound message; used by the XM6Probe tool.
    public var rawMessageHandler: ((SonyMessageType, [UInt8]) -> Void)?

    /// Queues a raw payload; used by the XM6Probe tool to verify command layouts.
    public func sendRaw(_ payload: [UInt8], type: SonyMessageType = .command1) {
        enqueue(payload, type: type)
    }

    public func setAmbientSound(_ state: AmbientSoundState) {
        guard let payload = SonyCommands.buildAmbientSoundSet(state) else { return }
        // A slider drag changes only the level, once per step. Queueing each step would
        // leave the headphones catching up for seconds, so only the resting value is sent.
        var previous = ambientSound
        previous?.level = state.level
        let isLevelChange = previous == state

        ambientSound = state // optimistic; a NOTIFY will reconcile if the device disagrees
        ambientWriteTask?.cancel()
        ambientWriteTask = nil
        guard isLevelChange else {
            enqueue(payload)
            return
        }
        ambientWriteTask = after(timing.coalesce) { controller in
            controller.ambientWriteTask = nil
            controller.enqueue(payload)
        }
    }

    /// Turns Noise Cancelling or Ambient Sound off, or the one that was on last back on. A
    /// mode that isn't known yet is Noise Cancelling or Off, and is taken as on.
    public func toggleNoiseControl() {
        guard var state = ambientSound else { return }
        if state.mode == .off {
            state.mode = defaults.string(forKey: "lastActiveNoiseControl")
                .flatMap(AmbientSoundMode.init(rawValue:)) ?? .noiseCancelling
        } else {
            state.mode = .off
        }
        setAmbientSound(state)
    }

    /// Volume is heard while it is dragged, so unlike the other sliders this one follows
    /// along instead of waiting for it to rest. At most one write is outstanding, and it
    /// is followed by wherever the slider has got to since, so nothing piles up.
    public func setVolume(_ newVolume: Int) {
        guard newVolume != volume else { return }
        volume = newVolume
        targetVolume = newVolume
        volumeSettleTask?.cancel()
        volumeSettleTask = after(timing.volumeSettle) { controller in
            // Never confirmed: stop showing a wish and ask what it really is.
            controller.targetVolume = nil
            controller.lastSentVolume = nil
            controller.enqueue(SonyCommands.buildVolumeGet())
        }
        if volumeWriteTask == nil { sendVolumeIfNeeded() }
    }

    private func sendVolumeIfNeeded() {
        volumeWriteTask = nil
        guard let target = targetVolume, target != lastSentVolume else { return }
        if !awaitingAck {
            lastSentVolume = target
            enqueue(SonyCommands.buildVolumeSet(target))
        }
        volumeWriteTask = after(timing.volumeInterval) { $0.sendVolumeIfNeeded() }
    }

    public func setSpeakToChatEnabled(_ enabled: Bool) {
        speakToChatEnabled = enabled
        enqueue(SonyCommands.buildSpeakToChatEnabledSet(enabled))
    }

    public func setSpeakToChatConfig(_ config: SpeakToChatConfigState) {
        speakToChatConfig = config
        enqueue(SonyCommands.buildSpeakToChatConfigSet(config))
    }

    public func setAutomaticPowerOff(_ mode: AutomaticPowerOffMode) {
        automaticPowerOff = mode
        enqueue(SonyCommands.buildAutomaticPowerOffSet(mode))
    }

    public func setPauseWhenTakenOff(_ enabled: Bool) {
        pauseWhenTakenOff = enabled
        enqueue(SonyCommands.buildPauseWhenTakenOffSet(enabled))
    }

    public func setNoiseControlCycle(_ cycle: NoiseControlCycle) {
        guard cycle != noiseControlCycle else { return }
        noiseControlCycle = cycle
        enqueue(SonyCommands.buildNoiseControlCycleSet(cycle))
        // The headphones can refuse, so show what they ended up with.
        enqueue(SonyCommands.buildNoiseControlCycleGet())
    }

    /// Writes a custom equalizer curve, coalescing rapid changes.
    ///
    /// Slider drags produce a continuous stream of values, and the protocol is
    /// stop-and-wait: one outstanding command at a time, each waiting for an ACK.
    /// Queueing every intermediate value would back the queue up for seconds after
    /// the user let go. Only the latest curve is ever in flight, so dragging stays
    /// responsive and the headphones follow within a moment of the slider settling.
    public func setEqualizerBands(_ bands: [Int]) {
        let subtype = equalizer?.subtype ?? 0x04
        // Optimistic, so the sliders track the drag rather than the device's replies.
        equalizer = EqualizerState(
            presetCode: EqualizerPreset.custom.rawValue,
            bands: bands,
            subtype: subtype
        )

        equalizerWriteTask?.cancel()
        equalizerWriteTask = after(timing.coalesce) { controller in
            controller.enqueue(SonyCommands.buildEqualizerBandsSet(bands: bands, subtype: subtype))
        }
    }

    public func setEqualizerPreset(_ preset: EqualizerPreset) {
        // A queued curve from a drag would otherwise land after this and drag the
        // device back to the custom preset.
        equalizerWriteTask?.cancel()
        let subtype = equalizer?.subtype ?? 0x04
        equalizer = EqualizerState(presetCode: preset.rawValue, bands: equalizer?.bands ?? [], subtype: subtype)
        enqueue(SonyCommands.buildEqualizerPresetSet(code: preset.rawValue, subtype: subtype))
    }

    public func setListeningMode(_ mode: ListeningMode) {
        listeningMode = mode
        // Two writes, confirmed one at a time. In between, the reports describe a mode
        // nobody chose, so they are held back until they agree with this one or time out.
        pendingListeningMode = mode
        listeningModeTask?.cancel()
        listeningModeTask = after(timing.listeningModeSettle) { controller in
            controller.pendingListeningMode = nil
            if controller.hasListeningModeReport { controller.updateListeningMode() }
        }
        let roomSize = bgmRoomSize ?? .middle
        enqueue(SonyCommands.buildBGMModeSet(enabled: mode == .backgroundMusic, roomSize: roomSize))
        enqueue(SonyCommands.buildUpmixCinemaSet(enabled: mode == .cinema))
    }

    public func setBGMRoomSize(_ roomSize: BGMRoomSize) {
        bgmRoomSize = roomSize
        enqueue(SonyCommands.buildBGMModeSet(enabled: listeningMode == .backgroundMusic, roomSize: roomSize))
    }

    /// Switch the active playback source to another connected device.
    public func switchPlayback(to device: MultipointDevice) {
        guard let payload = SonyCommands.buildSourceSwitchSet(macAddress: device.macAddress) else { return }
        devices = devices?.map { d in
            var d = d
            d.isPlayback = d.macAddress == device.macAddress
            return d
        }
        enqueue(payload, type: .command2)
        // The device pushes an updated list after a switch; ask anyway as a fallback.
        enqueue(SonyCommands.buildDeviceListGet(), type: .command2)
    }

    /// Whether the headphones are playing from a connected device other than this Mac.
    public var isPlayingFromAnotherDevice: Bool {
        guard let source = devices?.first(where: \.isPlayback),
              let own = connection.localAddress else { return false }
        func digits(_ address: String) -> String { address.lowercased().filter(\.isHexDigit) }
        return digits(source.macAddress) != digits(own)
    }

    // MARK: - Connection events

    private func resetSessionState() {
        sequenceNumber = 0
        stopPendingWork()
        connectedSince = nil
        hasListeningModeReport = false
        lastReceived = nil
        didApplyAmbientSoundOnConnect = false
        initRetryCount = 0
        initialStateTimedOut = false
        frameParser.reset()
        ambientSound = nil
        battery = nil
        volume = nil
        speakToChatEnabled = nil
        speakToChatConfig = nil
        automaticPowerOff = nil
        pauseWhenTakenOff = nil
        noiseControlCycle = nil
        equalizer = nil
        listeningMode = nil
        bgmRoomSize = nil
        devices = nil
        bgmEnabled = false
        cinemaEnabled = false
        protocolVersion = .unknown
    }

    private func handle(_ event: RFCOMMConnectionEvent) {
        switch event {
        case .opened:
            connectionState = .initializing
            beginHandshake()

        case .closed:
            handleRemoteClose()

        case .deviceConnected(let address):
            guard isIdle, let target = connectTarget,
                  target.address.caseInsensitiveCompare(address) == .orderedSame else { return }
            reconnectAttempts = 0
            // The control service isn't up the instant the link is.
            reconnect(after: timing.linkSettle)

        case .dataReceived(let bytes):
            protocolLog.log("RX", bytes)
            for message in frameParser.feed(bytes) {
                handle(message: message)
            }

        case .failed(let message):
            fail(message)
        }
    }

    private func beginHandshake() {
        initRetryCount = 0
        sendInitAttempt()
    }

    private func send(_ message: SonyMessage, note: String = "") {
        let bytes = message.encode()
        protocolLog.log("TX", bytes, note: note)
        connection.write(bytes)
    }

    private func sendInitAttempt() {
        awaitingAck = true
        send(SonyMessage(type: .command1, sequenceNumber: sequenceNumber, payload: SonyCommands.buildInit()), note: "init")

        initRetryTask?.cancel()
        initRetryTask = after(timing.initRetry) { $0.retryInitIfNeeded() }
    }

    private func retryInitIfNeeded() {
        guard protocolVersion == .unknown else { return } // already got a reply
        guard initRetryCount < 2 else {
            fail("The headphones didn't respond to the connection handshake.")
            return
        }
        initRetryCount += 1
        awaitingAck = false
        sendInitAttempt()
    }

    // MARK: - Message handling

    private func handle(message: SonyMessage) {
        if message.type == .ack {
            guard message.sequenceNumber != sequenceNumber else {
                return // duplicate/unexpected ACK, ignore
            }
            sequenceNumber = message.sequenceNumber
            awaitingAck = false
            inFlight = nil
            ackTimeoutTask?.cancel()
            sendNextQueuedCommand()
            return
        }

        guard !message.payload.isEmpty else { return }

        // Acknowledge receipt of this command from the device. The ACK must carry the
        // complement of the *received message's* sequence number (Gadgetbridge:
        // `encodeAck` = `1 - seq` of the incoming message), NOT our own outgoing
        // sequence counter -- using the wrong one makes the headset consider its
        // replies unacknowledged and it stops responding to further requests.
        let ackSeq = message.sequenceNumber ^ 0x01
        send(SonyMessage(type: .ack, sequenceNumber: ackSeq, payload: []), note: "ack")

        rawMessageHandler?(message.type, message.payload)

        // The headphones send a message again if its ACK got lost. That is harmless for
        // state, but a repeated press would undo itself.
        let isRepeat = message == lastReceived
        lastReceived = message

        guard let event = SonyEventDecoder.decode(payload: message.payload, messageType: message.type) else { return }
        if case .buttonPress = event, isRepeat { return }
        apply(event)
    }

    private func apply(_ event: HeadphonesEvent) {
        switch event {
        case .protocolInfo(let version):
            protocolVersion = version
            initRetryTask?.cancel()
            connectTimeoutTask?.cancel()
            // A reply means the init arrived. If its ACK was lost, nothing else would
            // release the queue.
            if awaitingAck && inFlight == nil {
                sequenceNumber ^= 0x01
                awaitingAck = false
            }
            if connectedSince == nil { connectedSince = Date() }
            lastError = nil
            connectionState = .connected
            requestFullState()
            startStateTimeout()

        case .ambientSound(let state):
            // The first report after connecting may be answered with the mode chosen in
            // Settings. Everything else is mirrored, never overwritten.
            if !didApplyAmbientSoundOnConnect {
                didApplyAmbientSoundOnConnect = true
                if let desired = ambientSoundOnConnect.startupState(for: state, lastUsed: lastUsedAmbientSound) {
                    setAmbientSound(desired)
                    return
                }
            }
            // Mid-drag, a report describes a level the slider has already left.
            guard ambientWriteTask == nil else { return }
            var state = state
            // An answer that can't tell Noise Cancelling from Off doesn't disprove
            // either one if a change report already settled it.
            if state.mode == nil, let known = ambientSound?.mode, known != .ambientSound {
                state.mode = known
            }
            ambientSound = state
        case .battery(let status):
            battery = status
        case .volume(let reported):
            // Reports for steps already passed would pull the slider back mid-drag.
            if let target = targetVolume, reported != target { return }
            targetVolume = nil
            lastSentVolume = nil
            volumeSettleTask?.cancel()
            volume = reported
        case .speakToChatEnabled(let enabled):
            speakToChatEnabled = enabled
        case .speakToChatConfig(let config):
            speakToChatConfig = config
        case .automaticPowerOff(let mode):
            automaticPowerOff = mode
        case .pauseWhenTakenOff(let enabled):
            pauseWhenTakenOff = enabled
        case .equalizer(let state):
            equalizer = state
        case .bgmMode(let enabled, let roomSize):
            bgmEnabled = enabled
            bgmRoomSize = roomSize
            hasListeningModeReport = true
            updateListeningMode()
        case .upmixCinema(let enabled):
            cinemaEnabled = enabled
            hasListeningModeReport = true
            updateListeningMode()
        case .deviceList(let list):
            devices = list
        case .buttonPress(let press):
            buttonPresses.send(press)
        case .noiseControlCycle(let cycle):
            noiseControlCycle = cycle
        }
    }

    private func updateListeningMode() {
        let reported: ListeningMode = bgmEnabled ? .backgroundMusic : (cinemaEnabled ? .cinema : .standard)
        if let pending = pendingListeningMode, reported != pending { return }
        listeningMode = reported
    }

    private func startStateTimeout() {
        stateTimeoutTask?.cancel()
        stateTimeoutTask = after(timing.stateTimeout) { controller in
            if controller.ambientSound == nil || controller.battery == nil || controller.speakToChatEnabled == nil
                || controller.automaticPowerOff == nil || controller.pauseWhenTakenOff == nil {
                controller.initialStateTimedOut = true
            }
        }
    }

    private func requestFullState() {
        // Ask for ambient sound in every known v2 dialect. The XM6 answers 0x19 with its
        // state and 0x17 with zeros, which the decoder drops; the older two are for
        // firmware that has no 0x19.
        enqueue(SonyCommands.buildAmbientSoundGet(subtype: 0x15))
        enqueue(SonyCommands.buildAmbientSoundGet(subtype: 0x17))
        enqueue(SonyCommands.buildAmbientSoundGet(subtype: 0x19))
        enqueue(SonyCommands.buildBatteryGet())
        enqueue(SonyCommands.buildVolumeGet())
        enqueue(SonyCommands.buildSpeakToChatEnabledGet())
        enqueue(SonyCommands.buildSpeakToChatConfigGet())
        enqueue(SonyCommands.buildAutomaticPowerOffGet())
        enqueue(SonyCommands.buildPauseWhenTakenOffGet())
        // XM6 answers EQ inquired type 0x04; 0x00 kept as a fallback for other firmware.
        enqueue(SonyCommands.buildEqualizerGet(subtype: 0x04))
        enqueue(SonyCommands.buildEqualizerGet(subtype: 0x00))
        enqueue(SonyCommands.buildBGMModeGet())
        enqueue(SonyCommands.buildUpmixCinemaGet())
        enqueue(SonyCommands.buildDeviceListGet(), type: .command2)
        enqueue(SonyCommands.buildOperationLogEnable())
        enqueue(SonyCommands.buildNoiseControlCycleGet())
    }

    // MARK: - Outbound queue

    private func enqueue(_ payload: [UInt8], type: SonyMessageType = .command1) {
        outgoingQueue.append((type, payload))
        if !awaitingAck {
            sendNextQueuedCommand()
        }
    }

    private func sendNextQueuedCommand() {
        guard !outgoingQueue.isEmpty else { return }
        let (type, payload) = outgoingQueue.removeFirst()
        awaitingAck = true
        didResend = false
        let message = SonyMessage(type: type, sequenceNumber: sequenceNumber, payload: payload)
        inFlight = message
        send(message)
        startAckTimeout()
    }

    private func startAckTimeout() {
        ackTimeoutTask?.cancel()
        ackTimeoutTask = after(timing.ackTimeout) { $0.handleAckTimeout() }
    }

    private func handleAckTimeout() {
        guard awaitingAck else { return }
        // Once more with the same sequence number, which is how the headphones recognise
        // a repeat if only the ACK was lost.
        if !didResend, let message = inFlight {
            didResend = true
            send(message, note: "resend")
            startAckTimeout()
            return
        }
        // Give up, and advance the sequence number as the ACK would have. If it does turn
        // up late it then matches the current value and is ignored, rather than being
        // taken for the next command's.
        sequenceNumber ^= 0x01
        awaitingAck = false
        inFlight = nil
        sendNextQueuedCommand()
    }
}
