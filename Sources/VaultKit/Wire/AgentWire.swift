import Foundation

/// Encodes and decodes agent packets, including the version check (spec 6).
public struct AgentWire: Sendable {
    private let coding: any JSONCoding

    public init(coding: any JSONCoding = FoundationJSONCoding()) {
        self.coding = coding
    }

    /// The packet for a request. `secret` is carried as raw bytes, outside the JSON.
    public func packet(for request: AgentRequest, secret: Data) throws(TransportError) -> AgentPacket {
        do {
            let json = try self.coding.encode(AgentEnvelope(version: AgentProtocol.version, request: request))
            return AgentPacket(json: json, secret: secret)
        }
        catch {
            throw TransportError(message: "request encoding failed")
        }
    }

    /// The request in a packet. The version is checked before the request itself is decoded.
    public func request(from packet: AgentPacket) -> Result<AgentRequest, AgentFailure> {
        guard let probe = try? self.coding.decode(AgentVersionProbe.self, from: packet.json) else {
            return .failure(.internalError("malformed request"))
        }
        if probe.version != AgentProtocol.version {
            return .failure(.versionMismatch(agent: AgentProtocol.version))
        }
        if let envelope = try? self.coding.decode(AgentEnvelope.self, from: packet.json) {
            return .success(envelope.request)
        }
        return .failure(.internalError("malformed request"))
    }

    public func packet(for reply: AgentReply) throws(TransportError) -> AgentPacket {
        do {
            return AgentPacket(json: try self.coding.encode(reply), secret: Data())
        }
        catch {
            throw TransportError(message: "reply encoding failed")
        }
    }

    /// The reply in a packet. A packet with empty or undecodable JSON is a `malformed reply`.
    public func reply(from packet: AgentPacket) throws(TransportError) -> AgentReply {
        do {
            return try self.coding.decode(AgentReply.self, from: packet.json)
        }
        catch {
            throw TransportError(message: "malformed reply")
        }
    }
}
