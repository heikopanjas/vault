import VaultKit
import XPC

struct XPCAgentTransport: AgentTransport {
    let serviceName: String

    func exchange(_ packet: AgentPacket) async throws(TransportError) -> AgentPacket {
        do {
            let session = try XPCSession(machService: serviceName)
            defer { session.cancel(reason: "vault request finished") }
            return try await withCheckedThrowingContinuation { continuation in
                do {
                    try session.send(packet) { result in
                        continuation.resume(with: Result { try result.get().decode(as: AgentPacket.self) })
                    }
                }
                catch {
                    continuation.resume(throwing: error)
                }
            }
        }
        catch {
            throw TransportError(message: String(describing: error))
        }
    }
}
