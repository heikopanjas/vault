import Foundation
import TestSupport
import Testing
import VaultKit

@testable import VaultAgentCore

@Suite struct AgentRequestHandlerTests {
    private static func reply(_ packet: AgentPacket) throws -> AgentReply {
        return try AgentWire().reply(from: packet)
    }

    @Test func undecodableMessageIsMalformed() async throws {
        let handler = AgentRequestHandler(service: ServiceFixture().service)
        #expect(try Self.reply(await handler.handle(nil)) == .failure(.internalError("malformed request")))
    }

    @Test func otherProtocolVersionIsAMismatch() async throws {
        let handler = AgentRequestHandler(service: ServiceFixture().service)
        let packet = AgentPacket(json: Data(#"{"request":{"status":{}},"version":3}"#.utf8), secret: Data())
        #expect(try Self.reply(await handler.handle(packet)) == .failure(.versionMismatch(agent: 2)))
    }

    @Test func eachRequestReachesTheService() async throws {
        let fixture = ServiceFixture()
        let handler = AgentRequestHandler(service: fixture.service)
        let wire = AgentWire()
        fixture.images.enqueueAttach(.success(ServiceFixture.mounted))
        let opened = try Self.reply(await handler.handle(wire.packet(for: .open(timeoutMinutes: nil), secret: ServiceFixture.secret)))
        guard case .opened(let session) = opened else {
            Issue.record("open replied \(opened)")
            return
        }
        #expect(fixture.images.calls == [.attach(image: ServiceFixture.imageURL, mountPoint: nil, passphrase: Array("test-passphrase".utf8))])
        #expect(try Self.reply(await handler.handle(wire.packet(for: .status, secret: Data()))) == .status(.open(session)))
        #expect(try Self.reply(await handler.handle(wire.packet(for: .extend(timeoutMinutes: nil), secret: Data()))) == .opened(session))
        #expect(try Self.reply(await handler.handle(wire.packet(for: .close, secret: Data()))) == .closed)
    }

    @Test func replyEncodingFailureIsReported() async throws {
        let handler = AgentRequestHandler(service: ServiceFixture().service, wire: AgentWire(coding: FailingJSONCoding(encodeFailures: 1)))
        let packet = try AgentWire().packet(for: .status, secret: Data())
        #expect(try Self.reply(await handler.handle(packet)) == .failure(.internalError("reply encoding failed")))
    }

    @Test func doubleEncodingFailureGivesEmptyJSON() async throws {
        let handler = AgentRequestHandler(service: ServiceFixture().service, wire: AgentWire(coding: FailingJSONCoding()))
        let packet = try AgentWire().packet(for: .status, secret: Data())
        #expect(await handler.handle(packet) == AgentPacket(json: Data(), secret: Data()))
    }
}
