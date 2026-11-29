import Foundation
import VaultKit

/// A `PowerEventSource` whose events a test sends.
public final class FakePowerEvents: PowerEventSource {
    public let events: AsyncStream<PowerEvent>
    private let continuation: AsyncStream<PowerEvent>.Continuation

    public init() {
        (self.events, self.continuation) = AsyncStream.makeStream(of: PowerEvent.self)
    }

    public func send(_ event: PowerEvent) -> Void {
        self.continuation.yield(event)
    }

    public func finish() -> Void {
        self.continuation.finish()
    }
}
