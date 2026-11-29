import Foundation
import TestSupport
import Testing
import VaultKit

@Suite struct OpenCommandTests {
    @Test(arguments: [false, true])
    func closedVaultIsOpenedWithAPassphrase(interactive: Bool) async {
        let fixture = CLIFixture(interactive: interactive, passphrases: ["test-passphrase"])
        fixture.transport.enqueue(.reply(.status(.closed)))
        fixture.transport.enqueue(.reply(.opened(CLIFixture.session)))
        #expect(await fixture.run("open") == 0)
        #expect(fixture.stdout == "/Volumes/Vault\n")
        #expect(fixture.prompts == ["Passphrase: "])
        #expect(fixture.transport.requests == [.status, .open(timeoutMinutes: nil)])
        #expect(fixture.transport.packets.last?.secret == Data("test-passphrase".utf8))
        #expect(fixture.umasks == [0o077])
    }

    @Test(arguments: [VaultStatus.open(CLIFixture.session), .closing(CLIFixture.session, holders: [])])
    func openVaultIsExtendedWithoutAPrompt(status: VaultStatus) async {
        let fixture = CLIFixture()
        fixture.transport.enqueue(.reply(.status(status)))
        fixture.transport.enqueue(.reply(.opened(CLIFixture.session)))
        #expect(await fixture.run("open") == 0)
        #expect(fixture.stdout == "/Volumes/Vault\n")
        #expect(fixture.prompts.isEmpty == true)
        #expect(fixture.transport.requests == [.status, .extend(timeoutMinutes: nil)])
    }

    @Test func vaultClosedBeforeTheExtendIsOpenedWithAPassphrase() async {
        let fixture = CLIFixture(passphrases: ["test-passphrase"])
        fixture.transport.enqueue(.reply(.status(.open(CLIFixture.session))))
        fixture.transport.enqueue(.reply(.failure(.notOpen)))
        fixture.transport.enqueue(.reply(.opened(CLIFixture.session)))
        #expect(await fixture.run("open") == 0)
        #expect(fixture.transport.requests == [.status, .extend(timeoutMinutes: nil), .open(timeoutMinutes: nil)])
    }

    @Test func timeoutIsSentWithOpen() async {
        let fixture = CLIFixture(passphrases: ["test-passphrase"])
        fixture.transport.enqueue(.reply(.status(.closed)))
        fixture.transport.enqueue(.reply(.opened(CLIFixture.session)))
        #expect(await VaultCLICoreRunner.run(["open", "--timeout", "5"], fixture) == 0)
        #expect(fixture.transport.requests == [.status, .open(timeoutMinutes: 5)])
    }

    @Test func timeoutIsSentWithExtendAndTheFallbackOpen() async {
        let fixture = CLIFixture(passphrases: ["test-passphrase"])
        fixture.transport.enqueue(.reply(.status(.open(CLIFixture.session))))
        fixture.transport.enqueue(.reply(.failure(.notOpen)))
        fixture.transport.enqueue(.reply(.opened(CLIFixture.session)))
        #expect(await VaultCLICoreRunner.run(["open", "--timeout", "30"], fixture) == 0)
        #expect(fixture.transport.requests == [.status, .extend(timeoutMinutes: 30), .open(timeoutMinutes: 30)])
    }

    @Test(arguments: ["0", "1441", "abc"])
    func invalidTimeoutIsAUsageError(value: String) async {
        let fixture = CLIFixture()
        #expect(await VaultCLICoreRunner.run(["open", "--timeout", value], fixture) == 64)
        #expect(fixture.transport.packets.isEmpty == true)
    }

    @Test func wrongPassphrase() async {
        let fixture = CLIFixture(passphrases: ["wrong"])
        fixture.transport.enqueue(.reply(.status(.closed)))
        fixture.transport.enqueue(.reply(.failure(.wrongPassphrase)))
        #expect(await fixture.run("open") == 1)
        #expect(fixture.stdout.isEmpty == true)
        #expect(fixture.stderr == "vault: wrong passphrase\n")
    }

    @Test(arguments: [
        (PassphraseInputError.empty, "vault: empty passphrase\n"),
        (.tooLong, "vault: passphrase longer than 1023 bytes\n"),
        (.unavailable("no terminal"), "vault: cannot read the passphrase: no terminal\n")
    ])
    func passphraseInputErrors(error: PassphraseInputError, message: String) async {
        let fixture = CLIFixture(inputs: [.failure(error)])
        fixture.transport.enqueue(.reply(.status(.closed)))
        #expect(await fixture.run("open") == 1)
        #expect(fixture.stderr == message)
        #expect(fixture.transport.requests == [.status])
    }

    @Test func statusFailureIsReported() async {
        let fixture = CLIFixture()
        fixture.transport.enqueue(.reply(.failure(.versionMismatch(agent: 2))))
        #expect(await fixture.run("open") == 69)
    }

    @Test func extendFailureIsReported() async {
        let fixture = CLIFixture()
        fixture.transport.enqueue(.reply(.status(.open(CLIFixture.session))))
        fixture.transport.enqueue(.reply(.failure(.invalidConfiguration("vault.conf: x"))))
        #expect(await fixture.run("open") == 78)
    }

    @Test(arguments: [0, 1, 2])
    func unreachableAgentAtAnyStepExitsWith69(failingExchange: Int) async {
        let fixture = CLIFixture(passphrases: ["test-passphrase"])
        let answers: [[TestAnswer]] = [[.fail], [.status(.open(CLIFixture.session)), .fail], [.status(.closed), .fail]]
        for answer in answers[failingExchange] {
            fixture.transport.enqueue(answer.transportAnswer)
        }
        #expect(await fixture.run("open") == 69)
        #expect(fixture.stderr == CLIFixture.unreachableMessage)
    }

    @Test(arguments: [AgentReply.closed, .opened(CLIFixture.session)])
    func unexpectedStatusRepliesAreInternalErrors(reply: AgentReply) async {
        let fixture = CLIFixture()
        fixture.transport.enqueue(.reply(reply))
        #expect(await fixture.run("open") == 1)
    }

    @Test(arguments: [AgentReply.closed, .status(.closed)])
    func unexpectedOpenRepliesAreInternalErrors(reply: AgentReply) async {
        let fixture = CLIFixture(passphrases: ["test-passphrase"])
        fixture.transport.enqueue(.reply(.status(.closed)))
        fixture.transport.enqueue(.reply(reply))
        #expect(await fixture.run("open") == 1)
        #expect(fixture.stdout.isEmpty == true)
    }
}

/// A scripted exchange for the parameterized unreachable test.
enum TestAnswer: Sendable {
    case status(VaultStatus)
    case fail

    var transportAnswer: FakeAgentTransportAnswer {
        switch self {
            case .status(let status):
                return .reply(.status(status))
            case .fail:
                return .failure(TransportError(message: "connection invalid"))
        }
    }
}

typealias FakeAgentTransportAnswer = FakeAgentTransport.Answer
