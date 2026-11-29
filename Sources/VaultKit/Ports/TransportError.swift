import Foundation

/// A request that did not get a decodable reply: the agent is unreachable, timed out, or answered garbage.
public struct TransportError: Error, Sendable, Equatable {
    public let message: String

    public init(message: String) {
        self.message = message
    }
}
