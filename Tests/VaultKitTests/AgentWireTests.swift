import Foundation
import TestSupport
import Testing
import VaultKit

@Suite struct AgentWireTests {
    private static let session = VaultSession(imagePath: "/Users/tester/Vault.sparsebundle", mountPoint: "/Volumes/Vault", deadline: Date(timeIntervalSince1970: 1_800_000_000))
    private static let holders = [HoldingProcess(pid: 812, name: "Terminal")]

    private static let replies: [AgentReply] = [
        .opened(Self.session),
        .closed,
        .status(.closed),
        .status(.open(Self.session)),
        .status(.closing(Self.session, holders: Self.holders)),
        .failure(.notFound(path: "/Users/tester/Vault.sparsebundle")),
        .failure(.wrongPassphrase),
        .failure(.notOpen),
        .failure(.busy(Self.holders)),
        .failure(.invalidConfiguration("vault.conf line 3: timeout must be an integer from 1 to 1440")),
        .failure(.hdiutilFailed("hdiutil: attach failed")),
        .failure(.diskArbitration(-119_930_878)),
        .failure(.timedOut),
        .failure(.versionMismatch(agent: 2)),
        .failure(.internalError("malformed request"))
    ]

    @Test(arguments: [AgentRequest.open(timeoutMinutes: nil), .open(timeoutMinutes: 5), .extend(timeoutMinutes: nil), .extend(timeoutMinutes: 20), .close, .status])
    func requestsRoundTrip(request: AgentRequest) throws {
        let wire = AgentWire()
        let packet = try wire.packet(for: request, secret: Data("pw".utf8))
        #expect(packet.secret == Data("pw".utf8))
        #expect(wire.request(from: packet) == .success(request))
    }

    @Test(arguments: Self.replies)
    func repliesRoundTrip(reply: AgentReply) throws {
        let wire = AgentWire()
        let packet = try wire.packet(for: reply)
        #expect(packet.secret.isEmpty == true)
        #expect(try wire.reply(from: packet) == reply)
    }

    @Test func theSecretNeverEntersTheJSON() throws {
        let packet = try AgentWire().packet(for: .open(timeoutMinutes: nil), secret: Data("test-passphrase".utf8))
        #expect(String(decoding: packet.json, as: UTF8.self).contains("test-passphrase") == false)
    }

    @Test func otherVersionIsAVersionMismatch() {
        let packet = AgentPacket(json: Data(#"{"request":{"status":{}},"version":3}"#.utf8), secret: Data())
        #expect(AgentWire().request(from: packet) == .failure(.versionMismatch(agent: 2)))
    }

    @Test(arguments: ["garbage", "", #"{"version":2}"#, #"{"version":2,"request":{"frobnicate":{}}}"#])
    func undecodableRequestsAreMalformed(json: String) {
        let packet = AgentPacket(json: Data(json.utf8), secret: Data())
        #expect(AgentWire().request(from: packet) == .failure(.internalError("malformed request")))
    }

    @Test func requestEncodingFailure() {
        #expect(throws: TransportError(message: "request encoding failed")) {
            try AgentWire(coding: FailingJSONCoding()).packet(for: .status, secret: Data())
        }
    }

    @Test func probeDecodingFailure() throws {
        let packet = try AgentWire().packet(for: .status, secret: Data())
        #expect(AgentWire(coding: FailingJSONCoding(encodeFailures: 0, decodeFailures: 1)).request(from: packet) == .failure(.internalError("malformed request")))
    }

    @Test func envelopeDecodingFailure() throws {
        let packet = try AgentWire().packet(for: .status, secret: Data())
        #expect(AgentWire(coding: EnvelopeFailingCoding()).request(from: packet) == .failure(.internalError("malformed request")))
    }

    @Test func replyEncodingFailure() {
        #expect(throws: TransportError(message: "reply encoding failed")) {
            try AgentWire(coding: FailingJSONCoding()).packet(for: AgentReply.closed)
        }
    }

    @Test(arguments: ["", "garbage"])
    func undecodableRepliesAreMalformed(json: String) {
        #expect(throws: TransportError(message: "malformed reply")) {
            try AgentWire().reply(from: AgentPacket(json: Data(json.utf8), secret: Data()))
        }
    }

    @Test func foundationCodingSortsKeysAndUsesSecondsSince1970() throws {
        let json = try FoundationJSONCoding().encode(Self.session)
        #expect(String(decoding: json, as: UTF8.self) == #"{"deadline":1800000000,"imagePath":"\/Users\/tester\/Vault.sparsebundle","mountPoint":"\/Volumes\/Vault"}"#)
    }

    @Test func serviceNameDefaultsWhenUnsetOrEmpty() {
        #expect(AgentProtocol.serviceName(environment: [:]) == "com.panjas.vault-agent")
        #expect(AgentProtocol.serviceName(environment: ["VAULT_AGENT_SERVICE": ""]) == "com.panjas.vault-agent")
    }

    @Test func serviceNameHonorsVaultAgentService() {
        #expect(AgentProtocol.serviceName(environment: ["VAULT_AGENT_SERVICE": "com.panjas.vault-agent.test.1"]) == "com.panjas.vault-agent.test.1")
    }

    @Test(arguments: [
        (AgentRequest.open(timeoutMinutes: 5), Int?.some(5)),
        (.open(timeoutMinutes: nil), nil),
        (.extend(timeoutMinutes: 20), 20),
        (.close, nil),
        (.status, nil)
    ])
    func requestsNameTheirTimeout(request: AgentRequest, minutes: Int?) {
        #expect(request.timeoutMinutes == minutes)
    }

    @Test func versionIsSemantic() {
        #expect(VaultKitInfo.version.split(separator: ".").compactMap { Int($0) }.count == 3)
    }
}

/// Decodes the version probe but fails to decode the envelope, reaching the second decode failure of `request(from:)`.
private struct EnvelopeFailingCoding: JSONCoding {
    private struct Failure: Error {}

    func encode<T: Encodable>(_ value: T) throws -> Data {
        return try FoundationJSONCoding().encode(value)
    }

    func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        if type == AgentEnvelope.self {
            throw Failure()
        }
        return try FoundationJSONCoding().decode(type, from: data)
    }
}
