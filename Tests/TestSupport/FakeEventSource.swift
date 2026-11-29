import Foundation
import VaultKit

/// An `EventSource` whose events a test sends.
public final class FakeEventSource: EventSource {
    public let events: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation

    public init() {
        (self.events, self.continuation) = AsyncStream.makeStream(of: Void.self)
    }

    public func send() -> Void {
        self.continuation.yield()
    }

    public func finish() -> Void {
        self.continuation.finish()
    }
}
