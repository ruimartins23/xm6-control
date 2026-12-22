import Testing
@testable import SonyHeadphonesKit

// Payloads marked "captured" were recorded from a WH-1000XM6 on firmware 3.1.5.
struct ProtocolTests {
    @Test func framesSurviveEscapingAndSplitReads() {
        let message = SonyMessage(type: .command1, sequenceNumber: 1, payload: [0x3c, 0x3d, 0x3e, 0x2c])
        let parser = FrameParser()
        #expect(message.encode().flatMap { parser.feed([$0]) } == [message])
    }

    @Test func corruptFrameIsDroppedAndTheNextOneRead() {
        let good = SonyMessage(type: .command1, sequenceNumber: 0, payload: [0x23, 0, 90, 0])
        var bad = good.encode()
        bad[bad.count - 2] ^= 0x01
        #expect(FrameParser().feed(bad + good.encode()) == [good])
    }

    @Test func emptyAmbientAnswerIsNotOff() {
        #expect(SonyCommands.decodeAmbientSound([0x67, 0x17, 0, 0, 0, 0, 0]) == nil) // captured
    }

    @Test(arguments: [
        ([0x69, 0x19, 1, 1, 0, 0, 0x0c, 0, 0], AmbientSoundMode.noiseCancelling, 12),
        ([0x69, 0x19, 1, 1, 1, 0, 0x14, 0, 0], .ambientSound, 20),
        ([0x69, 0x19, 1, 0, 0, 0, 0x14, 0, 0], .off, 20),
        ([0x67, 0x19, 1, 0, 1, 0, 0x14, 0, 0], .ambientSound, 20),
        ([0x67, 0x19, 1, 0, 0, 0, 0x0c, 0, 0], nil, 12), // the same bytes for NC and Off
    ] as [([UInt8], AmbientSoundMode?, Int)])
    func ambientReports(payload: [UInt8], mode: AmbientSoundMode?, level: Int) throws { // all captured
        let state = try #require(SonyCommands.decodeAmbientSound(payload))
        #expect(state.mode == mode)
        #expect(state.level == level)
    }

    @Test(arguments: [
        ([0x69, 0x19, 0, 1, 0, 0, 0x14, 0, 0], AmbientSoundMode.noiseCancelling),
        ([0x69, 0x19, 0, 1, 1, 0, 0x14, 0, 0], .ambientSound),
        ([0x69, 0x19, 0, 0, 0, 0, 0, 0, 0], .off),
    ] as [([UInt8], AmbientSoundMode)])
    func buttonPressesWithAZeroFlagCount(payload: [UInt8], mode: AmbientSoundMode) {
        #expect(SonyCommands.decodeAmbientSound(payload)?.mode == mode)
    }

    @Test func ambientWriteMatchesWhatTheHeadphonesAccept() throws {
        var state = try #require(SonyCommands.decodeAmbientSound([0x69, 0x19, 1, 1, 0, 0, 0x0c, 0, 0]))
        state.mode = .ambientSound
        #expect(SonyCommands.buildAmbientSoundSet(state) == [0x68, 0x17, 1, 1, 1, 0, 0x0c]) // captured
        state.mode = nil
        #expect(SonyCommands.buildAmbientSoundSet(state) == nil)
    }

    @Test func equalizerCurveRoundTrips() {
        let bands = [5, 4, 3, 1, 0, 0, 0, 0, -6, 6]
        let payload = SonyCommands.buildEqualizerBandsSet(bands: bands, subtype: 0x04)
        #expect(SonyCommands.decodeEqualizer(payload)?.bands == bands)
    }

    @Test func truncatedDeviceListIsRejected() {
        #expect(SonyCommands.decodeDeviceList([0x37, 0x02, 2, 0x35, 0x30]) == nil)
    }
}
