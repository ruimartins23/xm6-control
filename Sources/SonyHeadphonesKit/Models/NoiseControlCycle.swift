import Foundation

/// The modes one press of the NC/AMB button switches between. Kept and carried out by the
/// headphones, so it applies to every device they are used with.
public enum NoiseControlCycle: UInt8, CaseIterable, Identifiable, Sendable {
    case noiseCancellingAmbientOff = 0x01
    case noiseCancellingAmbient = 0x02
    case noiseCancellingOff = 0x03
    case ambientOff = 0x04

    public var id: Self { self }
}
