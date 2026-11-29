import Foundation
import Testing
import VaultKit

/// Every failure message of spec 8.4, through `vault close`.
@Suite struct CLIReportTests {
    @Test(arguments: [
        (AgentFailure.notFound(path: "/Users/tester/Vault.sparsebundle"), "vault: no vault at /Users/tester/Vault.sparsebundle; run vault init\n", Int32(1)),
        (.wrongPassphrase, "vault: wrong passphrase\n", 1),
        (.notOpen, "vault: the vault is not open\n", 1),
        (.invalidConfiguration("vault.conf: x"), "vault: vault.conf: x\n", 78),
        (.hdiutilFailed("hdiutil: attach failed"), "vault: hdiutil: hdiutil: attach failed\n", 1),
        (.diskArbitration(-119_930_878), "vault: disk arbitration error 0xf8da0002\n", 1),
        (.timedOut, "vault: the operation timed out\n", 1),
        (.versionMismatch(agent: 2), "vault: vault-agent speaks protocol 2, this vault speaks 1; run ./build.sh install\n", 69),
        (.internalError("malformed request"), "vault: internal error: malformed request\n", 1)
    ])
    func failureMessages(failure: AgentFailure, message: String, status: Int32) async {
        let fixture = CLIFixture()
        fixture.transport.enqueue(.reply(.failure(failure)))
        #expect(await fixture.run("close") == status)
        #expect(fixture.stderr == message)
    }
}
