import Foundation

/// Which voice assistant holding the touch panel starts. Kept by the headphones, so it
/// applies to every device they are used with.
public enum HoldAssistant: UInt8, Sendable {
    /// Whatever the connected device has: Siri on a Mac.
    case device = 0x30
    case google = 0x31
    /// Sony's own voice commands, which can't be used together with Background Music.
    case sonyVoiceControl = 0x34
    case inUseOnAnotherDevice = 0x3f
    case none = 0xff
}
