import Foundation
import Testing
import VaultKit

@Suite struct StatusCommandTests {
    @Test func closed() async {
        let fixture = CLIFixture()
        fixture.transport.enqueue(.reply(.status(.closed)))
        #expect(await fixture.run("status") == 0)
        #expect(fixture.stdout == "closed\n")
        #expect(fixture.umasks == [0o077])
        #expect(fixture.transport.requests == [.status])
    }

    @Test func open() async {
        let fixture = CLIFixture()
        fixture.transport.enqueue(.reply(.status(.open(CLIFixture.session))))
        #expect(await fixture.run("status") == 0)
        #expect(fixture.stdout == "open at /Volumes/Vault — auto-close in 15 min\n")
    }

    @Test func invalidConfigurationExitsWith78() async {
        let fixture = CLIFixture()
        fixture.transport.enqueue(.reply(.failure(.invalidConfiguration("vault.conf line 1: timeout must be an integer from 1 to 1440"))))
        #expect(await fixture.run("status") == 78)
        #expect(fixture.stderr == "vault: vault.conf line 1: timeout must be an integer from 1 to 1440\n")
    }

    @Test func unreachableAgentExitsWith69() async {
        let fixture = CLIFixture()
        fixture.transport.enqueue(.failure(TransportError(message: "connection invalid")))
        #expect(await fixture.run("status") == 69)
        #expect(fixture.stderr == CLIFixture.unreachableMessage)
    }

    @Test(arguments: [AgentReply.closed, .opened(CLIFixture.session)])
    func unexpectedRepliesAreInternalErrors(reply: AgentReply) async {
        let fixture = CLIFixture()
        fixture.transport.enqueue(.reply(reply))
        #expect(await fixture.run("status") == 1)
        #expect(fixture.stderr.hasPrefix("vault: internal error: unexpected reply") == true)
    }
}
