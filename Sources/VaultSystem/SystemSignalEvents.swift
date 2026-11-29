import Darwin
import Dispatch
import Foundation
import VaultKit

/// `EventSource` for a signal, by default SIGTERM from launchd. The signal's default action is ignored, so the
/// process keeps running until the agent decides to exit.
public final class SystemSignalEvents: EventSource {
    public let events: AsyncStream<Void>
    private let source: any DispatchSourceSignal

    public init(signal: Int32 = SIGTERM) {
        Darwin.signal(signal, SIG_IGN)
        let (events, continuation) = AsyncStream.makeStream(of: Void.self)
        let source = DispatchSource.makeSignalSource(signal: signal, queue: DispatchQueue.global())
        source.setEventHandler {
            continuation.yield()
        }
        source.activate()
        self.events = events
        self.source = source
    }
}
