import Foundation

/// A system power notification that reaches the agent.
public enum PowerEvent: Sendable {
    /// The system is about to sleep; it waits until `allow()` is called or the adapter's fallback expires.
    case willSleep(any PowerAcknowledging)
    case hasPoweredOn
}
