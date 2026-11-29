import Foundation

/// Lets the system go to sleep. Calling `allow()` more than once has no further effect.
public protocol PowerAcknowledging: Sendable {
    func allow() -> Void
}
