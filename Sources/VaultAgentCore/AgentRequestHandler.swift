import Foundation
import VaultKit

/// Turns one XPC packet into one reply packet: decode, ask the service, encode (spec 6).
public struct AgentRequestHandler: Sendable {
    private let service: VaultService
    private let wire: AgentWire

    public init(service: VaultService) {
        self.init(service: service, wire: AgentWire())
    }

    /// Lets a test make reply encoding fail.
    init(service: VaultService, wire: AgentWire) {
        self.service = service
        self.wire = wire
    }

    /// `nil`: the XPC message could not be decoded as `AgentPacket`.
    public func handle(_ packet: AgentPacket?) async -> AgentPacket {
        guard var packet else {
            return self.encode(.failure(.internalError("malformed request")))
        }
        defer {
            packet.secret.zeroBytes()
        }
        switch self.wire.request(from: packet) {
            case .failure(let failure):
                return self.encode(.failure(failure))
            case .success(let request):
                return self.encode(await self.service.handle(request, secret: packet.secret))
        }
    }

    /// The reply packet; if encoding fails, an encoded `reply encoding failed`; if that fails too, empty JSON,
    /// which the client reports as a malformed reply.
    private func encode(_ reply: AgentReply) -> AgentPacket {
        if let packet = try? self.wire.packet(for: reply) {
            return packet
        }
        if let packet = try? self.wire.packet(for: .failure(.internalError("reply encoding failed"))) {
            return packet
        }
        return AgentPacket(json: Data(), secret: Data())
    }
}
