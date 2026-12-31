import Combine
import Foundation
import Testing
@testable import SonyHeadphonesKit

@MainActor
struct SessionTests {
    // MARK: Ambient sound

    @Test func connectingDoesNotChangeTheMode() async {
        let (controller, headphones) = await connected {
            $0.reply = { payload in
                switch payload {
                case [0x66, 0x17]: return [0x67, 0x17, 0, 0, 0, 0, 0]
                case [0x66, 0x19]: return [0x67, 0x19, 1, 0, 0, 0, 0x14, 0, 0]
                default: return nil
                }
            }
        }
        #expect(headphones.payloads(opcode: 0x68).isEmpty)
        #expect(controller.ambientSound?.level == 20)
        #expect(controller.ambientSound?.mode == nil)
    }

    @Test(arguments: [
        (AmbientSoundOnConnect.keep, nil),
        (.noiseCancelling, [0x68, 0x17, 1, 1, 0, 0, 0x14]),
        (.noiseCancellingIfOff, [0x68, 0x17, 1, 1, 0, 0, 0x14]),
        (.ambientSound, [0x68, 0x17, 1, 1, 1, 0, 0x14]),
        (.off, [0x68, 0x17, 1, 0, 0, 0, 0x14]),
        (.lastUsed, nil), // nothing saved yet
    ] as [(AmbientSoundOnConnect, [UInt8]?)])
    func modeOnConnect(choice: AmbientSoundOnConnect, write: [UInt8]?) async {
        let (_, headphones) = await connected(onConnect: choice) {
            $0.reply = { $0 == [0x66, 0x19] ? [0x67, 0x19, 1, 0, 0, 0, 0x14, 0, 0] : nil }
        }
        await pause(0.1)
        #expect(headphones.payloads(opcode: 0x68) == (write.map { [$0] } ?? []))
    }

    @Test func lastUsedModeComesBack() async {
        let defaults = ScratchDefaults()
        let (first, headphones) = await connected(defaults: defaults)
        headphones.report([0x69, 0x19, 1, 1, 1, 1, 7, 0, 0])
        _ = await eventually { first.ambientSound?.level == 7 }
        let (_, again) = await connected(onConnect: .lastUsed, defaults: defaults) {
            $0.reply = { $0 == [0x66, 0x19] ? [0x67, 0x19, 1, 0, 0, 0, 0x14, 0, 0] : nil }
        }
        #expect(await eventually { again.payloads(opcode: 0x68) == [[0x68, 0x17, 1, 1, 1, 1, 7]] })
    }

    @Test func changesMadeOnTheHeadphonesShowUp() async {
        let (controller, headphones) = await connected()
        headphones.report([0x69, 0x19, 1, 1, 1, 0, 0x14, 0, 0])
        #expect(await eventually { controller.ambientSound?.mode == .ambientSound })
    }

    @Test func refreshKeepsAModeTheHeadphonesAlreadyConfirmed() async {
        let (controller, headphones) = await connected()
        headphones.report([0x69, 0x19, 1, 1, 0, 0, 0x14, 0, 0])
        _ = await eventually { controller.ambientSound != nil }
        headphones.report([0x67, 0x19, 1, 0, 0, 0, 0x0c, 0, 0])
        #expect(await eventually { controller.ambientSound?.level == 12 })
        #expect(controller.ambientSound?.mode == .noiseCancelling)
    }

    @Test func sliderDragSendsOnlyWhereItStops() async throws {
        let (controller, headphones) = await connected()
        headphones.report([0x69, 0x19, 1, 1, 1, 0, 5, 0, 0])
        _ = await eventually { controller.ambientSound != nil }
        for level in 6...20 {
            var state = try #require(controller.ambientSound)
            state.level = level
            controller.setAmbientSound(state)
        }
        // A report for an earlier level must not pull the slider back.
        headphones.report([0x69, 0x19, 1, 1, 1, 0, 9, 0, 0])
        await pause(0.02)
        #expect(controller.ambientSound?.level == 20)
        #expect(await eventually { !headphones.payloads(opcode: 0x68).isEmpty })
        await pause(0.1)
        #expect(headphones.payloads(opcode: 0x68) == [[0x68, 0x17, 1, 1, 1, 0, 20]])
    }

    // MARK: Volume

    @Test func volumeFollowsADragAndEndsWhereItStops() async {
        let (controller, headphones) = await connected()
        headphones.report([0xa7, 0x20, 5])
        _ = await eventually { controller.volume == 5 }
        headphones.reply = { $0[0] == 0xa8 ? [0xa9] + $0[1...] : nil }
        var seen: [Int] = []
        let subscription = controller.$volume.dropFirst().sink { seen.append($0 ?? -1) }
        for volume in 6...20 {
            controller.setVolume(volume)
            await pause(0.005)
        }
        await pause(0.2)
        let sent = headphones.payloads(opcode: 0xa8).map { Int($0[2]) }
        #expect(sent.count > 1 && sent.count < 15)
        #expect(sent.last == 20)
        #expect(controller.volume == 20)
        #expect(seen == seen.sorted()) // never pulled back by a report for an earlier step
        subscription.cancel()
    }

    @Test func volumeChangedElsewhereShowsUp() async {
        let (controller, headphones) = await connected()
        headphones.report([0xa9, 0x20, 21])
        #expect(await eventually { controller.volume == 21 })
        #expect(headphones.payloads(opcode: 0xa8).isEmpty)
    }

    @Test func unconfirmedVolumeGoesBackToTheRealOne() async {
        let (controller, headphones) = await connected()
        headphones.report([0xa7, 0x20, 5])
        _ = await eventually { controller.volume == 5 }
        headphones.reply = { $0 == [0xa6, 0x20] ? [0xa7, 0x20, 5] : nil }
        controller.setVolume(9)
        #expect(await eventually { controller.volume == 5 })
    }

    // MARK: Listening mode

    @Test func listeningModeDoesNotPassThroughAnotherOne() async {
        let (controller, headphones) = await connected()
        headphones.report([0xe9, 0x09, 0, 2])
        _ = await eventually { controller.listeningMode == .backgroundMusic }
        headphones.reply = { $0[0] == 0xe8 ? [0xe9] + $0[1...] : nil }
        var seen: [ListeningMode] = []
        let subscription = controller.$listeningMode.dropFirst().sink { if let mode = $0 { seen.append(mode) } }
        controller.setListeningMode(.cinema)
        await pause(0.5)
        #expect(Set(seen) == [.cinema])
        subscription.cancel()
    }

    @Test func rejectedListeningModeFallsBackToTheRealOne() async {
        let (controller, headphones) = await connected()
        headphones.report([0xe9, 0x04, 0x01])
        _ = await eventually { controller.listeningMode == .standard }
        controller.setListeningMode(.cinema)
        #expect(controller.listeningMode == .cinema)
        #expect(await eventually { controller.listeningMode == .standard })
    }

    // MARK: Acknowledgements

    @Test func lateAcknowledgementIsNotTakenForTheNextCommand() async {
        let (controller, headphones) = await connected()
        headphones.acknowledges = false
        let start = headphones.received.count
        controller.sendRaw([0xf6, 0xa1])
        controller.sendRaw([0xf6, 0xa2])
        controller.sendRaw([0xf6, 0xa3])
        #expect(await eventually { headphones.received.count == start + 3 })
        let sent = Array(headphones.received[start...])
        #expect(sent.map { $0.payload[1] } == [0xa1, 0xa1, 0xa2])
        #expect(sent[0].sequenceNumber == sent[1].sequenceNumber)
        #expect(sent[2].sequenceNumber != sent[0].sequenceNumber)

        headphones.acknowledge(sent[0])
        await pause(0.05)
        #expect(headphones.received.count == start + 3)
        headphones.acknowledge(sent[2])
        #expect(await eventually { headphones.received.last?.payload == [0xf6, 0xa3] })
    }

    @Test func lostInitAcknowledgementDoesNotBlockTheQueue() async {
        let (controller, headphones) = await connected { $0.acknowledgesInit = false }
        #expect(controller.connectionState == .connected)
        #expect(headphones.received.count >= 15)
    }

    // MARK: Connection

    @Test func failedHandshakeClosesTheChannel() async {
        let headphones = FakeHeadphones()
        headphones.answersInit = false
        let controller = HeadphonesController(connection: headphones, timing: .fast, defaults: ScratchDefaults())
        controller.connect(toAddress: "AA-BB", name: nil)
        #expect(await eventually { if case .failed = controller.connectionState { return true } else { return false } })
        #expect(!headphones.isOpen)
        await pause(0.4)
        #expect(headphones.connectCount == 1) // the message stays up instead of retrying
    }

    @Test func reconnectsWhenTheHeadphonesComeBack() async {
        let (controller, headphones) = await connected()
        headphones.acknowledges = false
        controller.setSpeakToChatEnabled(true)
        headphones.closeFromHeadphones(linkDrops: true)
        await pause(0.5)
        #expect(controller.connectionState == .disconnected) // not an error from the pending command
        #expect(headphones.connectCount == 1)
        headphones.acknowledges = true
        headphones.link()
        #expect(await eventually { controller.connectionState == .connected })
    }

    @Test func leavesTheControlsWithADeviceThatTookThem() async {
        let (controller, headphones) = await connected()
        headphones.closeFromHeadphones(linkDrops: false)
        await pause(0.5)
        #expect(headphones.connectCount == 1)
        #expect(controller.lastError?.contains("Another device") == true)
    }

    @Test func retriesABrokenSessionOnlyAFewTimes() async {
        let (controller, headphones) = await connected()
        headphones.answersInit = false
        headphones.onEvent?(.failed("Write failed"))
        #expect(await eventually { headphones.connectCount == 4 })
        await pause(0.8)
        #expect(headphones.connectCount == 4)
        #expect(!headphones.isOpen)
        _ = controller
    }

    @Test func disconnectStaysDisconnected() async {
        let (controller, headphones) = await connected()
        controller.disconnect()
        headphones.link()
        await pause(0.4)
        #expect(controller.connectionState == .disconnected)
        #expect(headphones.connectCount == 1)
    }

    // MARK: Gestures

    @Test func oneDoubleTapIsOneGestureEvenWhenResent() async {
        let (controller, headphones) = await connected()
        var seen: [HeadphoneGesture] = []
        let subscription = controller.gestures.sink { seen.append($0) }
        defer { subscription.cancel() }
        let effect = bytes("c90100076f70506175736500")
        let tap = bytes("c9010d6b657952446f75626c655461700000")

        headphones.report(effect, sequence: 0)
        headphones.report(tap, sequence: 1)
        headphones.report(tap, sequence: 1) // its ACK got lost
        await pause(0.1)
        #expect(seen == [.doubleTap])

        headphones.report(effect, sequence: 0)
        headphones.report(tap, sequence: 1)
        #expect(await eventually { seen == [.doubleTap, .doubleTap] })
    }

    @Test func knowsWhenAnotherDeviceIsPlaying() async {
        let (controller, headphones) = await connected()
        #expect(!controller.isPlayingFromAnotherDevice) // no list yet

        func list(playing: UInt8) -> [UInt8] {
            [0x37, 0x02, 2]
                + Array("AA:BB:CC:DD:EE:01".utf8) + [1, 0, 0, 0, 3] + Array("Mac".utf8)
                + Array("AA:BB:CC:DD:EE:02".utf8) + [2, 0, 0, 0, 5] + Array("Phone".utf8)
                + [playing]
        }
        headphones.report(list(playing: 2), type: .command2)
        #expect(await eventually { controller.isPlayingFromAnotherDevice })
        headphones.report(list(playing: 1), type: .command2)
        #expect(await eventually { !controller.isPlayingFromAnotherDevice })
    }

    @Test func toggleSwitchesBetweenNoiseCancellingAndAmbient() async {
        let (controller, headphones) = await connected()
        controller.toggleAmbientSound() // nothing known yet, so nothing to switch
        headphones.report([0x69, 0x19, 1, 1, 0, 0, 0x0c, 0, 0])
        _ = await eventually { controller.ambientSound != nil }
        controller.toggleAmbientSound()
        controller.toggleAmbientSound()
        #expect(await eventually {
            headphones.payloads(opcode: 0x68) == [[0x68, 0x17, 1, 1, 1, 0, 0x0c], [0x68, 0x17, 1, 1, 0, 0, 0x0c]]
        })
    }

    @Test func holdAssistantIsReadAndSwitchedOff() async {
        var assistant: UInt8 = 0x30
        let (controller, headphones) = await connected {
            $0.reply = { payload in
                guard payload.count > 1, payload[1] == 0x04 else { return nil }
                switch payload[0] {
                case 0xf6: return [0xf7, 0x04, assistant]
                case 0xf8:
                    assistant = payload[2]
                    return [0xf9, 0x04, assistant]
                default: return nil
                }
            }
        }
        #expect(await eventually { controller.holdAssistant == .device })
        #expect(headphones.payloads(opcode: 0xf8).isEmpty)

        controller.setHoldAssistant(.none)
        #expect(await eventually { headphones.payloads(opcode: 0xf8) == [[0xf8, 0x04, 0xff]] })
        await pause(0.1)
        #expect(controller.holdAssistant == HoldAssistant.none)
    }

    @Test func refusedHoldAssistantShowsWhatTheHeadphonesKept() async {
        let (controller, _) = await connected {
            $0.reply = { $0 == [0xf6, 0x04] ? [0xf7, 0x04, 0x30] : nil }
        }
        _ = await eventually { controller.holdAssistant == .device }
        controller.setHoldAssistant(.none)
        #expect(await eventually { controller.holdAssistant == .device })
    }
}
