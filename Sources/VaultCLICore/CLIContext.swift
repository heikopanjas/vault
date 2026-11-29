import Darwin
import Foundation
import VaultKit
import VaultSystem

/// Everything the commands touch: the ports, the passphrase readers and the output (spec 5.5).
public struct CLIContext: Sendable {
    public var environment: [String: String]
    /// The working directory, against which `init` resolves a relative image path.
    public var currentDirectory: URL
    public var transport: any AgentTransport
    public var runner: any ProcessRunning
    public var fileSystem: any FileSystem
    public var clock: any WallClock
    /// For the detach at the end of `init`, which runs locally without the agent.
    public var arbitrator: any DiskArbitrating
    public var inspector: any ProcessInspecting
    /// Whether stdin is a terminal, which picks the passphrase reader.
    public var isInteractive: Bool
    public var terminalReader: any PassphraseReading
    public var stdinReader: any PassphraseReading
    public var stdout: @Sendable (String) -> Void
    public var stderr: @Sendable (String) -> Void
    public var setUmask: @Sendable (UInt16) -> Void
    /// Whether `init` accepts the `test_` keys in its configuration.
    public var allowTestKeys: Bool

    public init(
        environment: [String: String],
        currentDirectory: URL,
        transport: any AgentTransport,
        runner: any ProcessRunning,
        fileSystem: any FileSystem,
        clock: any WallClock,
        arbitrator: any DiskArbitrating,
        inspector: any ProcessInspecting,
        isInteractive: Bool,
        terminalReader: any PassphraseReading,
        stdinReader: any PassphraseReading,
        stdout: @escaping @Sendable (String) -> Void,
        stderr: @escaping @Sendable (String) -> Void,
        setUmask: @escaping @Sendable (UInt16) -> Void,
        allowTestKeys: Bool
    ) {
        self.environment = environment
        self.currentDirectory = currentDirectory
        self.transport = transport
        self.runner = runner
        self.fileSystem = fileSystem
        self.clock = clock
        self.arbitrator = arbitrator
        self.inspector = inspector
        self.isInteractive = isInteractive
        self.terminalReader = terminalReader
        self.stdinReader = stdinReader
        self.stdout = stdout
        self.stderr = stderr
        self.setUmask = setUmask
        self.allowTestKeys = allowTestKeys
    }

    /// The context over the real system, talking to the agent through `transport`.
    public static func live(transport: any AgentTransport, allowTestKeys: Bool) -> CLIContext {
        return CLIContext(
            environment: ProcessInfo.processInfo.environment,
            currentDirectory: URL(filePath: FileManager.default.currentDirectoryPath),
            transport: transport,
            runner: SystemProcessRunner(),
            fileSystem: SystemFileSystem(),
            clock: SystemClock(),
            arbitrator: SystemDiskArbitration(),
            inspector: SystemProcessInspector(),
            isInteractive: Terminal.isInteractive(),
            terminalReader: TerminalPassphraseReader(),
            stdinReader: StreamPassphraseReader(),
            stdout: { FileHandle.standardOutput.write(Data($0.utf8)) },
            stderr: { FileHandle.standardError.write(Data($0.utf8)) },
            setUmask: { _ = umask(mode_t($0)) },
            allowTestKeys: allowTestKeys
        )
    }

    /// The terminal reader when stdin is a terminal, otherwise the stream reader for scripts and tests.
    var passphraseReader: any PassphraseReading {
        if self.isInteractive == true {
            return self.terminalReader
        }
        return self.stdinReader
    }

    /// The service name of the agent, for messages.
    var serviceName: String {
        return AgentProtocol.serviceName(environment: self.environment)
    }
}
