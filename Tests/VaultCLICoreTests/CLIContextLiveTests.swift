import Darwin
import Foundation
import TestSupport
import Testing
import VaultCLICore
import VaultSystem

/// `CLIContext.live` (spec 11.8 case 4).
@Suite(.serialized) struct CLIContextLiveTests {
    @Test func liveContextUsesTheSystem() {
        let context = CLIContext.live(transport: FakeAgentTransport(), allowTestKeys: false)
        #expect(context.terminalReader is TerminalPassphraseReader)
        #expect(context.stdinReader is StreamPassphraseReader)
        #expect(context.allowTestKeys == false)
        #expect(context.environment == ProcessInfo.processInfo.environment)
        context.stdout("")
        context.stderr("")
    }

    @Test func setUmaskTakesEffect() {
        let context = CLIContext.live(transport: FakeAgentTransport(), allowTestKeys: false)
        let original = umask(0o022)
        umask(original)
        context.setUmask(0o077)
        let current = umask(original)
        #expect(current == 0o077)
    }
}
