import Foundation

/// A press of the NC/AMB button on the left ear cup, as the headphones name it in their
/// operation log. All four names were captured from a live WH-1000XM6.
public enum ButtonPress: String, CaseIterable, Sendable {
    case single = "keyCustomBtn"
    case double = "keyCustomBtnTwo"
    case triple = "keyCustomBtnThree"
    case hold = "keyCustomBtnHold"
}
