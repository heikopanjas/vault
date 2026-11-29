import Foundation
import VaultAgentCore
import VaultKit

/// An `AgentTransport` that hands every packet straight to an `AgentRequestHandler`, in process.
public struct LoopbackTransport: AgentTransport {
    private let handler: AgentRequestHandler

    public init(handler: AgentRequestHandler) {
        self.handler = handler
    }

    public func exchange(_ packet: AgentPacket) async throws(TransportError) -> AgentPacket {
        return await self.handler.handle(packet)
    }
}
