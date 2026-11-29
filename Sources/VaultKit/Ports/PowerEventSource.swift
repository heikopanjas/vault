import Foundation

/// The port for IOKit power notifications.
public protocol PowerEventSource: Sendable {
    var events: AsyncStream<PowerEvent> { get }
}
