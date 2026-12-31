import Foundation
@testable import SonyHeadphonesKit

/// Stands in for the Bluetooth channel and the headphones behind it.
final class FakeHeadphones: HeadphonesTransport {
    var onEvent: ((RFCOMMConnectionEvent) -> Void)?

    var isOpen = false
    var isLinked = true
    var localAddress: String? = "aa-bb-cc-dd-ee-01"
    var connectCount = 0
    /// Commands received, ACKs excluded.
    var received: [SonyMessage] = []
    var acknowledges = true
    var answersInit = true
    var acknowledgesInit = true
    var reply: ([UInt8]) -> [UInt8]? = { _ in nil }

    func connect(toDeviceAddress address: String) {
        connectCount += 1
        isOpen = true
        onEvent?(.opened)
    }

    func disconnect() { isOpen = false }

    func isDeviceConnected(_ address: String) -> Bool { isLinked }

    func write(_ bytes: [UInt8]) {
        guard isOpen, let message = SonyMessage.decode(rawFrame: bytes), message.type != .ack else { return }
        received.append(message)
        let isInit = message.payload.first == 0x00
        if isInit ? acknowledgesInit && answersInit : acknowledges { acknowledge(message) }
        if isInit {
            if answersInit { report([0x01, 0, 0, 0, 0, 0, 0, 0]) }
        } else if let answer = reply(message.payload) {
            report(answer)
        }
    }

    func acknowledge(_ message: SonyMessage) {
        push(SonyMessage(type: .ack, sequenceNumber: message.sequenceNumber ^ 1, payload: []))
    }

    func report(_ payload: [UInt8], sequence: UInt8 = 0, type: SonyMessageType = .command1) {
        push(SonyMessage(type: type, sequenceNumber: sequence, payload: payload))
    }

    private func push(_ message: SonyMessage) { onEvent?(.dataReceived(message.encode())) }

    func closeFromHeadphones(linkDrops: Bool) {
        isOpen = false
        isLinked = !linkDrops
        onEvent?(.closed)
    }

    func link() {
        isLinked = true
        onEvent?(.deviceConnected("aa-bb"))
    }

    func payloads(opcode: UInt8) -> [[UInt8]] {
        received.map(\.payload).filter { $0.first == opcode }
    }
}

extension SessionTiming {
    /// Same order of magnitudes as the real one, scaled down.
    static let fast = SessionTiming(
        connectTimeout: 1.0, initRetry: 0.1, ackTimeout: 0.15, stateTimeout: 0.5, coalesce: 0.05,
        listeningModeSettle: 0.3, volumeInterval: 0.02, volumeSettle: 0.3, linkSettle: 0.1, reconnectDelays: [0.1, 0.1, 0.1], stableSession: 60
    )
}

/// Preferences held in memory, so tests neither read nor leave files behind.
final class ScratchDefaults: UserDefaults {
    private var values: [String: Any] = [:]
    override func object(forKey key: String) -> Any? { values[key] }
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func set(_ value: Bool, forKey key: String) { values[key] = value }
    override func string(forKey key: String) -> String? { values[key] as? String }
    override func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
    override func dictionary(forKey key: String) -> [String: Any]? { values[key] as? [String: Any] }
}

func pause(_ seconds: Double) async {
    try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
}

@MainActor
func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<300 {
        if condition() { return true }
        await pause(0.01)
    }
    return condition()
}

@MainActor
func connected(
    onConnect: AmbientSoundOnConnect = .keep,
    defaults: UserDefaults = ScratchDefaults(),
    _ configure: (FakeHeadphones) -> Void = { _ in }
) async -> (HeadphonesController, FakeHeadphones) {
    let headphones = FakeHeadphones()
    configure(headphones)
    let controller = HeadphonesController(connection: headphones, timing: .fast, defaults: defaults)
    controller.ambientSoundOnConnect = onConnect
    controller.connect(toAddress: "AA-BB", name: "Test")
    _ = await eventually { controller.connectionState == .connected && headphones.received.count >= 15 }
    return (controller, headphones)
}
