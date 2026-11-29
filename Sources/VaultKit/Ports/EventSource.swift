import Foundation

/// The port for a notification without payload, such as the screen locking or the stop signal.
public protocol EventSource: Sendable {
    var events: AsyncStream<Void> { get }
}
