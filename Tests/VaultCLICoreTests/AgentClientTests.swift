import Foundation
import TestSupport
import Testing
import VaultCLICore
import VaultKit

@Suite struct AgentClientTests {
    @Test func returnsTheReply() async throws {
        let transport = FakeAgentTransport([.reply(.closed)])
        #expect(try await AgentClient(transport: transport, clock: ManualClock()).send(.close) == .closed)
        #expect(transport.requests == [.close])
        #expect(transport.packets.first?.secret.isEmpty == true)
    }

    @Test func sendsThePassphraseAsTheSecret() async throws {
        let transport = FakeAgentTransport([.reply(.closed)])
        var bytes = Array("test-passphrase".utf8)
        let passphrase = Passphrase(consumingZeroing: &bytes)
        _ = try await AgentClient(transport: transport, clock: ManualClock()).send(.open(timeoutMinutes: nil), passphrase: passphrase)
        #expect(transport.packets.first?.secret == Data("test-passphrase".utf8))
    }

    @Test func transportErrorsArePassedOn() async {
        let transport = FakeAgentTransport([.failure(TransportError(message: "connection invalid"))])
        await #expect(throws: TransportError(message: "connection invalid")) {
            try await AgentClient(transport: transport, clock: ManualClock()).send(.status)
        }
    }

    @Test func noReplyWithinTheTimeoutIsATransportError() async {
        let clock = ManualClock()
        let transport = FakeAgentTransport([.hang])
        let send = Task {
            try await AgentClient(transport: transport, clock: clock).send(.status)
        }
        await clock.waitForSleepers(1)
        clock.advance(by: .seconds(60))
        await #expect(throws: TransportError(message: "no reply within 60.0 seconds")) {
            try await send.value
        }
    }

    @Test func emptyReplyIsMalformed() async {
        let transport = FakeAgentTransport([.packet(AgentPacket(json: Data(), secret: Data()))])
        await #expect(throws: TransportError(message: "malformed reply")) {
            try await AgentClient(transport: transport, clock: ManualClock()).send(.status)
        }
    }
}
