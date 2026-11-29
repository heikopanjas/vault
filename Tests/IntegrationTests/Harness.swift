import Darwin
import Foundation
import Testing
import VaultKit

/// One integration test's world: a temp directory with a configuration, and a throwaway launchd agent that runs the
/// built `vault-agent` under a unique label and Mach service (spec 11.4). `Harness.with` always cleans up.
struct Harness: Sendable {
    /// The output of one CLI run.
    struct Output: Sendable {
        let status: Int32
        let stdout: String
        let stderr: String
    }

    static let passphrase = "test-passphrase"

    let directory: URL
    let binaries: URL
    let label: String
    let imageURL: URL
    let mountPoint: URL
    let configurationURL: URL

    private var domain: String {
        return "gui/\(getuid())"
    }

    /// Sets up the directory, configuration and agent, runs `body`, then removes the agent, detaches the test image
    /// if it is still attached and deletes the directory, also when `body` throws.
    static func with(configuration extraLines: String = "", _ body: (Harness) async throws -> Void) async throws -> Void {
        guard let binaries = ProcessInfo.processInfo.environment["VAULT_BIN_DIR"] else {
            Issue.record("run integration tests with ./build.sh test")
            return
        }
        let directory = FileManager.default.temporaryDirectory.appending(path: "vault-test-\(UUID().uuidString)")
        let harness = Harness(
            directory: directory,
            binaries: URL(filePath: binaries),
            label: "com.panjas.vault-agent.test.\(UUID().uuidString)",
            imageURL: directory.appending(path: "test.sparsebundle"),
            mountPoint: directory.appending(path: "mnt"),
            configurationURL: directory.appending(path: "vault.conf")
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        do {
            try harness.writeConfiguration(extraLines)
            try await harness.loadAgent()
            try await body(harness)
        }
        catch {
            await harness.cleanUp()
            throw error
        }
        await harness.cleanUp()
    }

    func writeConfiguration(_ extraLines: String) throws -> Void {
        let text = "image = \(self.imageURL.path(percentEncoded: false))\nmount = \(self.mountPoint.path(percentEncoded: false))\n\(extraLines)\n"
        try Data(text.utf8).write(to: self.configurationURL)
    }

    /// Runs the built `vault` with only the environment of spec 11.4 and the given stdin.
    func run(_ arguments: [String], stdin: String = "", service: String? = nil) async throws -> Output {
        let environment = [
            "HOME": NSHomeDirectory(),
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
            "VAULT_CONFIG": self.configurationURL.path(percentEncoded: false),
            "VAULT_AGENT_SERVICE": service ?? self.label
        ]
        return try await Self.execute(self.binaries.appending(path: "vault"), arguments, environment: environment, stdin: stdin, directory: self.directory)
    }

    /// Creates the test image through `vault init`.
    func initialize() async throws -> Void {
        let output = try await self.run(["init", "Vault", "--image", self.imageURL.path(percentEncoded: false)], stdin: "\(Self.passphrase)\n\(Self.passphrase)\n")
        try #require(output.status == 0, "init failed: \(output.stderr)")
    }

    /// Creates the image and opens it; returns the printed mount point.
    func initializeAndOpen() async throws -> String {
        try await self.initialize()
        let output = try await self.run(["open"], stdin: "\(Self.passphrase)\n")
        try #require(output.status == 0, "open failed: \(output.stderr)")
        return output.stdout
    }

    /// The test image as `hdiutil info` reports it, or `nil` when it is not attached.
    func attachedImage() async throws -> AttachedImage? {
        let output = try await Self.execute(URL(filePath: "/usr/bin/hdiutil"), ["info", "-plist"], environment: [:], stdin: "", directory: self.directory)
        let resolved = self.imageURL.resolvingSymlinksInPath().path(percentEncoded: false)
        return try AttachedImage.decodeInfo(Data(output.stdout.utf8)).first { $0.imagePath.resolvingSymlinksInPath().path(percentEncoded: false) == resolved }
    }

    func launchctl(_ arguments: String...) async throws -> Output {
        return try await Self.execute(URL(filePath: "/bin/launchctl"), arguments, environment: [:], stdin: "", directory: self.directory)
    }

    func diskutil(_ arguments: String...) async throws -> Output {
        return try await Self.execute(URL(filePath: "/usr/sbin/diskutil"), arguments, environment: [:], stdin: "", directory: self.directory)
    }

    func hdiutil(_ arguments: [String], stdin: String = "") async throws -> Output {
        return try await Self.execute(URL(filePath: "/usr/bin/hdiutil"), arguments, environment: [:], stdin: stdin, directory: self.directory)
    }

    /// Polls every 250 ms until `condition` holds; returns whether it did within `timeout`.
    func waitUntil(timeout: Duration, _ condition: () async throws -> Bool) async throws -> Bool {
        let deadline = ContinuousClock.now + timeout
        while try await condition() == false {
            if ContinuousClock.now >= deadline {
                return false
            }
            try await Task.sleep(for: .milliseconds(250))
        }
        return true
    }

    // MARK: Agent

    /// Writes the agent plist, identical to the real template apart from label, program and environment, and loads it.
    private func loadAgent() async throws -> Void {
        let plist: [String: Any] = [
            "Label": self.label,
            "ProgramArguments": [self.binaries.appending(path: "vault-agent").path(percentEncoded: false)],
            "MachServices": [self.label: true],
            "RunAtLoad": true,
            "KeepAlive": true,
            "LimitLoadToSessionType": "Aqua",
            "ExitTimeOut": 30,
            "EnvironmentVariables": ["VAULT_CONFIG": self.configurationURL.path(percentEncoded: false), "VAULT_AGENT_SERVICE": self.label]
        ]
        let url = self.directory.appending(path: "agent.plist")
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: url)
        let output = try await self.launchctl("bootstrap", self.domain, url.path(percentEncoded: false))
        try #require(output.status == 0, "launchctl bootstrap failed: \(output.stderr)")
    }

    var agentTarget: String {
        return "\(self.domain)/\(self.label)"
    }

    /// The `auto-close at` timestamps the test agent logged, oldest first, with the word that starts each message:
    /// `opened`, `adopted` or `extended`.
    func loggedDeadlines() async throws -> [(kind: String, timestamp: String)] {
        let print = try await self.launchctl("print", self.agentTarget).stdout
        guard let pid = print.split(separator: "\n").first(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("pid = ") }) else {
            return []
        }
        let processID = pid.split(separator: "=").last.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        let output = try await Self.execute(
            URL(filePath: "/usr/bin/log"),
            ["show", "--last", "2m", "--style", "compact", "--predicate", "subsystem == \"com.panjas.vault\" AND processID == \(processID)"],
            environment: [:],
            stdin: "",
            directory: self.directory
        )
        return output.stdout.split(separator: "\n").compactMap { line in
            guard let deadline = line.range(of: "auto-close at ") else {
                return nil
            }
            let kind = ["opened", "adopted", "extended"].first { line.contains(" \($0)") } ?? ""
            return (kind, String(line[deadline.upperBound...]).trimmingCharacters(in: .whitespaces))
        }
    }

    func agentIsLoaded() async throws -> Bool {
        return try await self.launchctl("print", self.agentTarget).status == 0
    }

    private func cleanUp() async -> Void {
        _ = try? await self.launchctl("bootout", self.agentTarget)
        _ = try? await self.waitUntil(timeout: .seconds(35)) { try await self.agentIsLoaded() == false }
        // Plain detach, retried for 5 s because file watchers such as Spotlight or Hazel briefly hold new volumes,
        // then -force as a last resort, so no test leaves an image behind.
        for attempt in 0 ..< 11 {
            guard let attached = try? await self.attachedImage() else {
                break
            }
            _ = try? await self.hdiutil(attempt == 10 ? ["detach", attached.wholeDisk, "-force"] : ["detach", attached.wholeDisk])
            try? await Task.sleep(for: .milliseconds(500))
        }
        try? FileManager.default.removeItem(at: self.directory)
    }

    // MARK: Processes

    private static func execute(_ executable: URL, _ arguments: [String], environment: [String: String], stdin: String, directory: URL) async throws -> Output {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        if environment.isEmpty == false {
            process.environment = environment
        }
        process.currentDirectoryURL = directory
        let input = Pipe()
        let output = Pipe()
        let errors = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors
        let (terminated, continuation) = AsyncStream.makeStream(of: Void.self)
        process.terminationHandler = { _ in
            continuation.yield()
            continuation.finish()
        }
        // A process that exits without reading stdin must not kill the test with SIGPIPE.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        try process.run()
        try? input.fileHandleForWriting.write(contentsOf: Data(stdin.utf8))
        try? input.fileHandleForWriting.close()
        async let stdout = Self.readAll(output.fileHandleForReading)
        async let stderr = Self.readAll(errors.fileHandleForReading)
        for await _ in terminated {}
        return Output(status: process.terminationStatus, stdout: await stdout, stderr: await stderr)
    }

    private static func readAll(_ handle: FileHandle) async -> String {
        return await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: String(decoding: handle.readDataToEndOfFile(), as: UTF8.self))
            }
        }
    }
}
