import Foundation
import TestSupport
import Testing
import VaultKit

/// The optional vault name of open, close and status, checked against the configured vault.
@Suite struct VaultSelectionTests {
    @Test(arguments: [
        (["open", "Work"], [AgentReply.status(.closed), .opened(CLIFixture.session)]),
        (["close", "Work"], [.closed]),
        (["status", "Work"], [.status(.closed)])
    ])
    func matchingNameIsAccepted(arguments: [String], replies: [AgentReply]) async {
        let fixture = CLIFixture(passphrases: ["test-passphrase"])
        fixture.fileSystem.addFile(at: CLIFixture.configurationURL, text: "name = Work\n")
        for reply in replies {
            fixture.transport.enqueue(.reply(reply))
        }
        #expect(await VaultCLICoreRunner.run(arguments, fixture) == 0)
        #expect(fixture.stderr.isEmpty == true)
        #expect(fixture.transport.packets.count == replies.count)
    }

    @Test(arguments: [["open", "Home"], ["close", "Home"], ["status", "Home"]])
    func otherNameIsRejectedBeforeTheAgentIsAsked(arguments: [String]) async {
        let fixture = CLIFixture()
        fixture.fileSystem.addFile(at: CLIFixture.configurationURL, text: "name = Work\n")
        #expect(await VaultCLICoreRunner.run(arguments, fixture) == 1)
        #expect(fixture.stderr == "vault: no vault named Home; the configured vault is Work\n")
        #expect(fixture.transport.packets.isEmpty == true)
        #expect(fixture.umasks == [0o077])
    }

    @Test func configurationWithoutANameIsTheVaultCalledVault() async {
        let fixture = CLIFixture()
        fixture.transport.enqueue(.reply(.status(.closed)))
        #expect(await VaultCLICoreRunner.run(["status", "Vault"], fixture) == 0)
        #expect(fixture.stdout == "closed\n")
    }

    @Test func invalidConfigurationExitsWith78() async {
        let fixture = CLIFixture()
        fixture.fileSystem.addFile(at: CLIFixture.configurationURL, text: "name = a/b\n")
        #expect(await VaultCLICoreRunner.run(["close", "Work"], fixture) == 78)
        #expect(fixture.stderr == "vault: vault.conf line 1: name must not contain / or :\n")
    }
}
