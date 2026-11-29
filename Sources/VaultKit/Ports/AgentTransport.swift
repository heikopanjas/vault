import Foundation

/// The port for exchanging one packet with `vault-agent`, on the CLI side.
public protocol AgentTransport: Sendable {
    func exchange(_ packet: AgentPacket) async throws(TransportError) -> AgentPacket
}
