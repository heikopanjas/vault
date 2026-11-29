import Foundation
import VaultKit
import VaultSystem

/// Sends one request to the agent and waits at most `timeout` for the reply (spec 5.5, 6).
public struct AgentClient: Sendable {
    private let transport: any AgentTransport
    private let clock: any WallClock
    private let timeout: Duration
    private let wire = AgentWire()

    public init(transport: any AgentTransport, clock: any WallClock, timeout: Duration = .seconds(60)) {
        self.transport = transport
        self.clock = clock
        self.timeout = timeout
    }

    public func send(_ request: AgentRequest) async throws(TransportError) -> AgentReply {
        return try await self.exchange(self.wire.packet(for: request, secret: Data()))
    }

    /// Sends the passphrase as the packet's raw `secret`, and zeroes this copy after the exchange.
    public func send(_ request: AgentRequest, passphrase: borrowing Passphrase) async throws(TransportError) -> AgentReply {
        var packet = try self.wire.packet(for: request, secret: passphrase.withBytes { Data($0) })
        defer {
            packet.secret.zeroBytes()
        }
        return try await self.exchange(packet)
    }

    /// Races the exchange against the timeout without waiting for an exchange that never answers.
    private func exchange(_ packet: AgentPacket) async throws(TransportError) -> AgentReply {
        let result = FirstResult<Result<AgentPacket, TransportError>>()
        let transport = self.transport
        let clock = self.clock
        let deadline = clock.now().adding(self.timeout)
        let message = "no reply within \(self.timeout)"
        Task {
            do throws(TransportError) {
                result.offer(.success(try await transport.exchange(packet)))
            }
            catch {
                result.offer(.failure(error))
            }
        }
        let timer = Task {
            try? await clock.sleep(until: deadline)
            result.offer(.failure(TransportError(message: message)))
        }
        let outcome = await result.value()
        timer.cancel()
        return try self.wire.reply(from: outcome.get())
    }
}
