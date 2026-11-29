import Foundation
import Testing
import VaultKit

@Suite struct CloseCommandTests {
    @Test func closedPrintsNothing() async {
        let fixture = CLIFixture()
        fixture.transport.enqueue(.reply(.closed))
        #expect(await fixture.run("close") == 0)
        #expect(fixture.stdout.isEmpty == true)
        #expect(fixture.stderr.isEmpty == true)
        #expect(fixture.umasks == [0o077])
    }

    @Test func busyListsTheHolders() async {
        let fixture = CLIFixture()
        fixture.transport.enqueue(.reply(.failure(.busy([HoldingProcess(pid: 812, name: "Terminal"), HoldingProcess(pid: 901, name: "ssh")]))))
        #expect(await fixture.run("close") == 1)
        #expect(fixture.stderr == "vault: the vault is in use by:\n  812 Terminal\n  901 ssh\n")
    }

    @Test func unreachableAgentExitsWith69() async {
        let fixture = CLIFixture()
        #expect(await fixture.run("close") == 69)
        #expect(fixture.stderr == CLIFixture.unreachableMessage)
    }

    @Test(arguments: [AgentReply.status(.closed), .opened(CLIFixture.session)])
    func unexpectedRepliesAreInternalErrors(reply: AgentReply) async {
        let fixture = CLIFixture()
        fixture.transport.enqueue(.reply(reply))
        #expect(await fixture.run("close") == 1)
    }
}
