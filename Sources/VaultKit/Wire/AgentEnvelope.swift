import Foundation

/// A request together with the protocol version of the sender.
public struct AgentEnvelope: Codable, Sendable {
    public let version: Int
    public let request: AgentRequest

    public init(version: Int, request: AgentRequest) {
        self.version = version
        self.request = request
    }
}
