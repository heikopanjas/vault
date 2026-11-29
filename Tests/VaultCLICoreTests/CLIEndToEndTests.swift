import Darwin
import Foundation
import TestSupport
import Testing
import VaultAgentCore
import VaultCLICore
import VaultKit
import VaultSystem
import os

/// `VaultCLI.run` over `LoopbackTransport` into a live agent runtime with real adapters (spec 11.8 case 5).
/// `init` creates its own image inside a throwaway directory; the test closes it, and the directory is deleted.
@Suite(.serialized) struct CLIEndToEndTests {
    private final class Output: Sendable {
        private let text = OSAllocatedUnfairLock(initialState: (stdout: "", stderr: ""))

        var stdout: String {
            return self.text.withLock { $0.stdout }
        }

        var stderr: String {
            return self.text.withLock { $0.stderr }
        }

        func reset() -> Void {
            self.text.withLock { $0 = ("", "") }
        }

        func write(stdout: String) -> Void {
            self.text.withLock { $0.stdout += stdout }
        }

        func write(stderr: String) -> Void {
            self.text.withLock { $0.stderr += stderr }
        }
    }

    @Test func initOpenStatusClose() async throws {
        try await ThrowawayImage.with { scratch in
            let image = scratch.directory.appending(path: "cli.sparsebundle")
            let mountPoint = scratch.directory.appending(path: "cli-mnt")
            let configuration = scratch.directory.appending(path: "vault.conf")
            try Data("image = \(image.path(percentEncoded: false))\nmount = \(mountPoint.path(percentEncoded: false))\n".utf8).write(to: configuration)
            let environment = ["VAULT_CONFIG": configuration.path(percentEncoded: false)]
            let runtime = AgentRuntime.live(
                environment: environment, allowTestKeys: true, stopSignal: SIGUSR1, screenLockName: "com.panjas.vault.test.screenIsLocked.\(UUID().uuidString)")
            let handler = await runtime.start { _ in }
            let output = Output()
            let passphrase = ThrowawayImage.passphraseText
            var context = CLIContext.live(transport: LoopbackTransport(handler: handler), allowTestKeys: true)
            context.environment = environment
            context.isInteractive = false
            context.stdinReader = FakePassphraseReader(passphrases: [passphrase, passphrase, passphrase])
            context.stdout = { output.write(stdout: $0) }
            context.stderr = { output.write(stderr: $0) }
            context.setUmask = { _ in }

            #expect(await VaultCLI.run(arguments: ["init", "cli", "--image", image.path(percentEncoded: false)], context: context) == 0)
            #expect(output.stdout == "created \(image.path(percentEncoded: false))\nwrote \(configuration.path(percentEncoded: false))\n")

            output.reset()
            #expect(await VaultCLI.run(arguments: ["open"], context: context) == 0)
            let printed = output.stdout
            #expect(printed.hasSuffix("\n") == true)
            #expect(URL(filePath: String(printed.dropLast())).resolvingSymlinksInPath() == mountPoint.resolvingSymlinksInPath())

            output.reset()
            #expect(await VaultCLI.run(arguments: ["status"], context: context) == 0)
            #expect(output.stdout.contains("— auto-close in 15 min") == true)

            output.reset()
            #expect(await VaultCLI.run(arguments: ["close"], context: context) == 0)
            #expect(output.stdout.isEmpty == true)
            #expect(await VaultCLI.run(arguments: ["status"], context: context) == 0)
            #expect(output.stdout == "closed\n")
        }
    }
}
