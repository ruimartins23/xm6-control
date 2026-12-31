import Foundation

/// A gesture on the touch panel of the right ear cup, as the headphones name it in their
/// operation log. All five names were captured from a live WH-1000XM6.
public enum HeadphoneGesture: String, CaseIterable, Sendable {
    case doubleTap = "keyRDoubleTap"
    case swipeForward = "keyRRightFlick"
    case swipeBack = "keyRLeftFlick"
    case swipeUp = "keyRUpFlick"
    case swipeDown = "keyRDownFlick"
}
