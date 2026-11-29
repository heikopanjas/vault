import Foundation
import TestSupport
import Testing
import VaultCLICore
import VaultKit
import os

/// A CLI context over fakes that records stdout, stderr and the umask calls.
final class CLIFixture: Sendable {
    static let home = URL(filePath: "/Users/tester")
    static let configurationURL = URL(filePath: "/Users/tester/.config/vault/vault.conf")
    static let imageURL = URL(filePath: "/Users/tester/Vault.sparsebundle")
    static let session = VaultSession(imagePath: "/Users/tester/Vault.sparsebundle", mountPoint: "/Volumes/Vault", deadline: Date(timeIntervalSince1970: 1_800_000_900))

    private struct Output: Sendable {
        var stdout = ""
        var stderr = ""
        var umasks: [UInt16] = []
    }

    let transport = FakeAgentTransport()
    let runner = FakeProcessRunner()
    let fileSystem = InMemoryFileSystem(homeDirectory: CLIFixture.home)
    let clock = ManualClock(now: Date(timeIntervalSince1970: 1_800_000_000))
    let arbitrator = FakeDiskArbitration()
    let terminalReader: FakePassphraseReader
    let stdinReader: FakePassphraseReader
    let interactive: Bool
    private let output = OSAllocatedUnfairLock(initialState: Output())

    init(interactive: Bool = false, passphrases: [String] = [], inputs: [Result<[UInt8], PassphraseInputError>]? = nil) {
        let reader = inputs.map { FakePassphraseReader($0) } ?? FakePassphraseReader(passphrases: passphrases)
        self.terminalReader = interactive == true ? reader : FakePassphraseReader()
        self.stdinReader = interactive == true ? FakePassphraseReader() : reader
        self.interactive = interactive
    }

    var stdout: String {
        return self.output.withLock { $0.stdout }
    }

    var stderr: String {
        return self.output.withLock { $0.stderr }
    }

    var umasks: [UInt16] {
        return self.output.withLock { $0.umasks }
    }

    /// The prompts shown by whichever reader the context uses.
    var prompts: [String] {
        return self.interactive == true ? self.terminalReader.prompts : self.stdinReader.prompts
    }

    var context: CLIContext {
        let output = self.output
        return CLIContext(
            environment: [:],
            currentDirectory: URL(filePath: "/Users/tester/work"),
            transport: self.transport,
            runner: self.runner,
            fileSystem: self.fileSystem,
            clock: self.clock,
            arbitrator: self.arbitrator,
            inspector: FakeProcessInspector(),
            isInteractive: self.interactive,
            terminalReader: self.terminalReader,
            stdinReader: self.stdinReader,
            stdout: { text in output.withLock { $0.stdout += text } },
            stderr: { text in output.withLock { $0.stderr += text } },
            setUmask: { mode in output.withLock { $0.umasks.append(mode) } },
            allowTestKeys: true
        )
    }

    func run(_ arguments: String...) async -> Int32 {
        return await VaultCLI.run(arguments: arguments, context: self.context)
    }

    /// The text that the unreachable-agent error prints.
    static var unreachableMessage: String {
        return "vault: cannot reach vault-agent (com.panjas.vault-agent); check launchctl print gui/\(getuid())/com.panjas.vault-agent or run ./build.sh install\n"
    }
}
