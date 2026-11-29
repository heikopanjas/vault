# vault — Software Specification

Nov 29, 2026 · @Heiko Panjas

This is the complete specification for vault 1.0: four libraries (VaultKit, VaultSystem, VaultAgentCore, VaultCLICore) and two executables (vault-agent, vault). It replaces the earlier implementation plan. MUST and MUST NOT mark hard requirements; everything else is still required unless it says otherwise.

**Coverage gate.** The product, and every feature in it, is done only when the module tests pass the 100% coverage gate of section 11.1: 100% of regions, functions and lines in all four libraries. The software is designed around that gate (section 11.2). Missing it means the product has not been delivered, whatever else works.

## 1. Overview

vault keeps certificates and private keys in an encrypted APFS sparse bundle that is mounted only while in use. A login agent owns the mounted vault and closes it after a timeout, before the Mac sleeps, when the screen locks, and when the agent itself is stopped.

| Component | Kind | Role |
| --- | --- | --- |
| **VaultKit** | Library, measured | All decisions, no system calls: configuration, passphrase type, errors, `hdiutil` arguments and result parsing, detach orchestration, auto-close policy, status and notification texts, the wire protocol, and the *ports*: one protocol per kind of side effect |
| **VaultSystem** | Library, measured | Thin real implementations of the ports: process running, DiskArbitration, libproc, IOKit power, screen lock, signals, wall clock, file system, terminal input, logging. No decisions |
| **VaultAgentCore** | Library, measured | The agent: the `VaultService` state machine, request handling on wire packets, startup and event wiring |
| **VaultCLICore** | Library, measured | The CLI: argument parsing, the four commands, passphrase input, output and exit codes |
| **vault-agent** | Executable, exempt | `main.swift` and the XPC listener adapter; runs as the launchd login agent |
| **vault** | Executable, exempt | `main.swift` and the XPC client adapter |

*Measured* code is covered by the gate. *Exempt* code is the XPC wiring, which cannot run inside the test process. It is held to strict size and content rules (11.2) and exercised by the integration tests.

**Terms used in this spec**

- *Image*: the sparse bundle file, `~/Vault.sparsebundle` by default.
- *Open*: the image is attached and its volume mounted. *Close*: the volume is unmounted and the image ejected.
- *Session*: the time from open to close. Each session has a *deadline*, the wall-clock time at which auto-close is due.
- *Adopt*: the agent takes over a vault it did not open itself and gives it a fresh session.
- *Holding process*: a process with an open file on the vault's volume, which makes a close fail as busy.

The passphrase lives in the user's password manager and is typed at each open. Nothing in vault stores it.

## 2. Platform and toolchain

| Topic | Requirement |
| --- | --- |
| Operating system | macOS 14 or later, Apple Silicon and Intel |
| Toolchain | Swift 6.4, `// swift-tools-version: 6.4`, built with SwiftPM through `build.sh`. No Xcode project |
| Language mode | Swift 6 with complete strict concurrency checking. No `@unchecked Sendable`, no `nonisolated(unsafe)` |
| Warnings | Every own target sets `.treatAllWarnings(as: .error)` in `swiftSettings` |
| Dependencies | `swift-argument-parser` from `1.5.0` up to the next major version, linked into `VaultCLICore` only. No other packages |
| System frameworks | VaultKit: Foundation only. VaultSystem: Foundation, DiskArbitration, IOKit, os, Darwin. Executables: XPC. DiskArbitration and IOKit are linked with `.linkedFramework` |
| External tools called at runtime | `/usr/bin/hdiutil`, `/usr/bin/sudo` with `/usr/bin/mdutil` (only in `init`), `/usr/bin/osascript` (notifications). Always by absolute path, always through the `ProcessRunning` port |
| Tests | Swift Testing only (`import Testing`); no XCTest |
| Coverage | `swift test --enable-code-coverage`, evaluated with `xcrun llvm-cov report` by `build.sh` (section 9) |
| Formatting | `swift format` from the toolchain, configuration in `.swift-format` with `lineLength` 187 and 4-space indentation |
| Identifiers | launchd label and Mach service `com.panjas.vault-agent`; log subsystem `com.panjas.vault` |

## 3. Repository and package layout

```
vault/
├── Package.swift
├── .swift-format
├── build.sh
├── LICENSE
├── README.md                                written after the MVP (section 9)
├── Resources/
│   └── com.panjas.vault-agent.plist.in
├── Sources/
│   ├── VaultKit/                            measured · decisions only, Foundation only
│   │   ├── VaultConfiguration.swift         settings, defaults, file location, parser
│   │   ├── ConfigurationError.swift
│   │   ├── Passphrase.swift
│   │   ├── VaultError.swift
│   │   ├── HoldingProcess.swift
│   │   ├── AttachedImage.swift              hdiutil plist models and image matching
│   │   ├── DiskImages.swift                 protocol
│   │   ├── HdiutilDiskImages.swift          create / attach / info over ProcessRunning
│   │   ├── DiskArbitrationStatus.swift
│   │   ├── Detacher.swift                   unmount + eject, timeout, busy mapping
│   │   ├── Vault.swift                      facade
│   │   ├── AutoClosePolicy.swift
│   │   ├── StatusFormatter.swift
│   │   ├── Notifier.swift                   message text, osascript arguments, posting
│   │   ├── Ports/                           one protocol per kind of side effect (5.1)
│   │   │   ├── ProcessRunning.swift
│   │   │   ├── ProcessResult.swift
│   │   │   ├── ProcessLaunchError.swift
│   │   │   ├── DiskArbitrating.swift
│   │   │   ├── DiskOperationResult.swift
│   │   │   ├── DiskEvent.swift
│   │   │   ├── ProcessInspecting.swift
│   │   │   ├── PowerAcknowledging.swift
│   │   │   ├── PowerEvent.swift
│   │   │   ├── PowerEventSource.swift
│   │   │   ├── EventSource.swift
│   │   │   ├── WallClock.swift
│   │   │   ├── FileSystem.swift
│   │   │   ├── FileSystemError.swift
│   │   │   ├── PassphraseReading.swift
│   │   │   ├── PassphraseInputError.swift
│   │   │   ├── VaultLogging.swift
│   │   │   ├── AgentTransport.swift
│   │   │   └── TransportError.swift
│   │   └── Wire/                            the wire protocol (section 6)
│   │       ├── VaultKitInfo.swift
│   │       ├── AgentProtocol.swift
│   │       ├── AgentPacket.swift
│   │       ├── AgentVersionProbe.swift
│   │       ├── AgentEnvelope.swift
│   │       ├── AgentRequest.swift
│   │       ├── VaultSession.swift
│   │       ├── VaultStatus.swift
│   │       ├── AgentReply.swift
│   │       ├── AgentFailure.swift
│   │       ├── JSONCoding.swift
│   │       ├── FoundationJSONCoding.swift
│   │       └── AgentWire.swift
│   ├── VaultSystem/                         measured · thin real adapters
│   │   ├── SystemProcessRunner.swift
│   │   ├── SystemDiskArbitration.swift
│   │   ├── DiskArbitrationSession.swift     internal actor owning the DASession
│   │   ├── DiskEventForwarder.swift         internal, DA notification callbacks
│   │   ├── FirstResult.swift                first of several racing results wins
│   │   ├── SystemProcessInspector.swift
│   │   ├── SystemPowerEvents.swift
│   │   ├── PowerChangeAcknowledgement.swift internal, allows one sleep once
│   │   ├── SystemScreenLockEvents.swift
│   │   ├── SystemSignalEvents.swift
│   │   ├── SystemClock.swift
│   │   ├── SystemFileSystem.swift
│   │   ├── TerminalPassphraseReader.swift
│   │   ├── StreamPassphraseReader.swift
│   │   ├── PassphraseLine.swift             internal, shared line reading of both readers
│   │   ├── Terminal.swift
│   │   └── SystemLog.swift
│   ├── VaultAgentCore/                      measured
│   │   ├── VaultService.swift               the actor that owns all state
│   │   ├── ServiceEvent.swift
│   │   ├── AgentRequestHandler.swift        wire packet in, wire packet out
│   │   └── AgentRuntime.swift               startup and event wiring
│   ├── VaultCLICore/                        measured
│   │   ├── VaultCLI.swift                   parse, dispatch, exit code
│   │   ├── VaultCommand.swift               the root ParsableCommand
│   │   ├── VaultSubcommand.swift            internal protocol of the four commands
│   │   ├── CLIContext.swift                 injected ports and output
│   │   ├── CLIReport.swift                  internal, the messages and exit codes of 8.4
│   │   ├── AgentClient.swift                request/reply with timeout over AgentTransport
│   │   ├── InitCommand.swift
│   │   ├── OpenCommand.swift
│   │   ├── CloseCommand.swift
│   │   └── StatusCommand.swift
│   ├── vault-agent/                         exempt · XPC wiring only
│   │   ├── main.swift
│   │   └── XPCAgentListener.swift
│   └── vault/                               exempt · XPC wiring only
│       ├── main.swift
│       └── XPCAgentTransport.swift
└── Tests/
    ├── TestSupport/                         one file per fake (11.3), LoopbackTransport, ThrowawayImage
    ├── VaultKitTests/                       unit
    ├── VaultSystemTests/                    system, in-process, real macOS
    ├── VaultAgentCoreTests/                 unit and in-process end-to-end
    ├── VaultCLICoreTests/                   unit and in-process end-to-end
    └── IntegrationTests/                    built binaries under a throwaway launchd agent
```

`Package.swift` requirements:

- `platforms: [.macOS(.v14)]`. Products: `.library(name: "VaultKit", targets: ["VaultKit"])`, `.executable(name: "vault", targets: ["vault"])`, `.executable(name: "vault-agent", targets: ["vault-agent"])`.
- Every own target: `.treatAllWarnings(as: .error)` and `.enableUpcomingFeature("NonisolatedNonsendingByDefault")`. VaultSystem links DiskArbitration and IOKit.
- The hyphenated executable directory needs `path: "Sources/vault-agent"`. `TestSupport` is a regular target with `path: "Tests/TestSupport"`, used only by test targets.

| Target | Depends on |
| --- | --- |
| `VaultKit` | nothing |
| `VaultSystem` | VaultKit |
| `VaultAgentCore` | VaultKit, VaultSystem |
| `VaultCLICore` | VaultKit, VaultSystem, `ArgumentParser` |
| `vault-agent` | VaultAgentCore |
| `vault` | VaultCLICore |
| `TestSupport` | VaultKit, VaultSystem, VaultAgentCore |
| `VaultKitTests` | VaultKit, TestSupport |
| `VaultSystemTests` | VaultSystem, TestSupport |
| `VaultAgentCoreTests` | VaultAgentCore, TestSupport |
| `VaultCLICoreTests` | VaultCLICore, VaultAgentCore, TestSupport |
| `IntegrationTests` | TestSupport |

The file names above are binding. Every Swift file holds exactly one top-level type, and the file is named after it; nested types (such as `AutoClosePolicy.Trigger` or `AgentRuntime.Sources`) stay in their parent's file. The implementer may add files to the measured libraries and to `Tests/` under the same rule. Test files hold one suite each, named `<Subject>Tests.swift`. The exempt directories MUST contain exactly the two files listed each; `build.sh` enforces this.

## 4. Configuration

All settings live in one plain-text file read by both the agent and the CLI. There are no environment-variable overrides of individual settings.

**Location.** `~/.config/vault/vault.conf`. The environment variable `VAULT_CONFIG`, when set and non-empty, replaces this path with an absolute path; tests use it. A missing file means all defaults; a missing directory is not an error. Only `vault init` writes this file: always `name` and `image`, and `mount` and `timeout` when given (section 8.2). It replaces the line that sets a key, appends a key that is not set yet, and keeps comments and every other line as they are (`VaultConfiguration.updatedText`). The file is written atomically, creating missing directories.

**Format.** UTF-8 text, one setting per line as `key = value`. Whitespace around the key, the `=` and the value is trimmed. A line whose first non-blank character is `#` is a comment; blank lines are ignored. Values are taken literally, with no quoting or escapes. A value starting with `~/` has `~` replaced by the user's home directory.

```
# ~/.config/vault/vault.conf
image = ~/Keys/Vault.sparsebundle
timeout = 20
```

| Key | Type | Default | Rules |
| --- | --- | --- | --- |
| `name` | Text | `Vault` | The vault's name, which `open`, `close` and `status` accept, and the volume name; not empty, without `/`, `:` or a line break (`VaultConfiguration.nameProblem`) |
| `image` | Path | `~/Vault.sparsebundle` | Absolute after `~` expansion; MUST end in `.sparsebundle` |
| `mount` | Path | unset: macOS chooses, normally `/Volumes/<name>`, the vault's name | Absolute after `~` expansion. When set, the directory is created with `mkdir -p` before attaching and passed as `-mountpoint` |
| `timeout` | Integer, minutes | `15` | 1 to 1440 |
| `test_timeout_seconds` | Integer, seconds | unset | Debug builds only; replaces `timeout`. 1 to 3600 |
| `test_retry_seconds` | Integer, seconds | unset | Debug builds only; replaces the 60 s busy retry. 1 to 3600 |

**Errors.** Parsing fails on: an unknown key, a key given twice, a line without `=`, an empty value, a relative path, an `image` not ending in `.sparsebundle`, a non-integer or out-of-range number. In release builds the two `test_` keys are unknown keys. Each error carries the 1-based line number and a message, rendered as `vault.conf line 3: timeout must be an integer from 1 to 1440`. The first invalid line is reported.

| Error | Message |
| --- | --- |
| Line without `=` | `expected a line of the form key = value` |
| Unknown key | `unknown key "<key>"` |
| Empty value | `<key> has no value` |
| Key given twice | `<key> is already set on line <n>` |
| Relative path | `<key> must be an absolute path or start with ~/` |
| `image` without `.sparsebundle` | `image must end in .sparsebundle` |
| Bad number | `<key> must be an integer from <min> to <max>` |
| Unreadable file (no line) | `cannot read <path>: <system message>` |
| Not UTF-8 (no line) | `<path> is not valid UTF-8` |

**When it is read.**

- The CLI reads it in `init`, which then writes it, and in `open`, `close` and `status` when they are given a vault name, to check that name.
- The agent reads it at startup and again at the start of every XPC request, so edits take effect without restarting the agent.
- An open session keeps the image, mount point and timeout it was opened or adopted with until it closes; `extend` uses the timeout from the current file. An `open` or `extend` request that carries a timeout (`vault open --timeout`) uses that one instead, for this session only.
- When the file is invalid, the agent stays running, keeps serving the active session's timers and power events, and answers every request with `invalidConfiguration`.

## 5. Targets and API

The code is layered so that every decision can be reached by an in-process test:

- **VaultKit decides.** It imports only Foundation and calls nothing in the system directly. Every side effect goes through a port from 5.1, so unit tests drive every branch with the fakes in `TestSupport`.
- **VaultSystem does.** Each adapter calls one system API and returns its raw result: an exit status, a DiskArbitration status code, a list of PIDs. Mapping those results to `VaultError` and every other branch lives in VaultKit. System tests run each adapter against the real macOS API in the test process.
- **The cores wire.** VaultAgentCore and VaultCLICore combine VaultKit with ports and are unit-tested with fakes, plus in-process end-to-end tests over real adapters.
- **The executables only connect XPC.** They hold no decisions (5.6).

The signatures below are the required public surface; internal helpers are free. Because all targets enable `NonisolatedNonsendingByDefault`, nonisolated `async` functions run on the caller's actor and can take the non-`Sendable` `Passphrase`.

### 5.1 Ports

```swift
// Processes
public struct ProcessResult: Sendable, Equatable {
    public let status: Int32; public let stdout: Data; public let stderr: Data
}
public enum ProcessLaunchError: Error, Sendable, Equatable { case launchFailed(String), timedOut }
public protocol ProcessRunning: Sendable {
    /// Closes stdin at once, waits for exit. Terminates the process and throws timedOut after `timeout`.
    func run(_ executable: URL, arguments: [String],
             timeout: Duration) async throws(ProcessLaunchError) -> ProcessResult
    /// Writes the passphrase followed by one NUL byte to stdin, closes stdin, waits for exit.
    /// Terminates the process and throws timedOut after `timeout`.
    func run(_ executable: URL, arguments: [String], passphrase: borrowing Passphrase,
             timeout: Duration) async throws(ProcessLaunchError) -> ProcessResult
}

// DiskArbitration
public enum DiskOperationResult: Sendable, Equatable { case success, dissented(status: Int32) }
public enum DiskEvent: Sendable, Equatable {
    case volumeMounted(bsdName: String)   // volume path became set
    case disappeared(bsdName: String)
}
public protocol DiskArbitrating: Sendable {
    func unmount(bsdName: String) async -> DiskOperationResult
    func eject(bsdName: String) async -> DiskOperationResult
    var events: AsyncStream<DiskEvent> { get }
}

// libproc
public protocol ProcessInspecting: Sendable {
    func pids(usingVolumeAt path: String) -> [Int32]
    func name(of pid: Int32) -> String?
    var currentPID: Int32 { get }
}

// Power, screen lock, stop signal
public protocol PowerAcknowledging: Sendable { func allow() }   // idempotent
public enum PowerEvent: Sendable { case willSleep(any PowerAcknowledging), hasPoweredOn }
public protocol PowerEventSource: Sendable { var events: AsyncStream<PowerEvent> { get } }
public protocol EventSource: Sendable { var events: AsyncStream<Void> { get } }

// Time
public protocol WallClock: Sendable {
    func now() -> Date
    /// Returns at `deadline` in wall-clock time, also across system sleep.
    /// Throws CancellationError when the calling task is cancelled.
    func sleep(until deadline: Date) async throws
}

// Files
public struct FileSystemError: Error, Sendable, Equatable { public let message: String }
public protocol FileSystem: Sendable {
    var homeDirectory: URL { get }
    func fileExists(at url: URL) -> Bool
    func readFile(at url: URL) throws(FileSystemError) -> Data
    func createDirectory(at url: URL) throws(FileSystemError)     // with intermediates
    func writeFile(_ data: Data, to url: URL) throws(FileSystemError)   // atomic, creates missing parents
    func setPermissions(_ mode: UInt16, at url: URL) throws(FileSystemError)
    func resolvingSymlinks(_ url: URL) -> URL
}

// Passphrase input
public enum PassphraseInputError: Error, Sendable, Equatable {
    case empty, tooLong, unavailable(String)
}
public protocol PassphraseReading: Sendable {
    func readPassphrase(prompt: String) throws(PassphraseInputError) -> Passphrase
}

// Logging
public protocol VaultLogging: Sendable {
    func notice(_ message: String)
    func error(_ message: String)
}

// Agent transport (CLI side)
public struct TransportError: Error, Sendable, Equatable { public let message: String }
public protocol AgentTransport: Sendable {
    func exchange(_ packet: AgentPacket) async throws(TransportError) -> AgentPacket
}
```

### 5.2 VaultKit types

**Configuration.** Build-kind decisions are parameters, never `#if`, so both paths are testable.

```swift
public struct VaultConfiguration: Sendable, Equatable {
    public var imageURL: URL                  // absolute, ~ expanded
    public var mountPoint: URL?               // nil: macOS chooses
    public var timeout: Duration              // timeout, or test_timeout_seconds when allowed
    public var busyRetryInterval: Duration    // 60 s, or test_retry_seconds when allowed

    public static func defaults(home: URL) -> VaultConfiguration
    public static func fileURL(environment: [String: String], home: URL) -> URL
    public static func load(environment: [String: String], fileSystem: any FileSystem,
                            allowTestKeys: Bool) throws(ConfigurationError) -> VaultConfiguration
    public static func parse(_ text: String, home: URL,
                             allowTestKeys: Bool) throws(ConfigurationError) -> VaultConfiguration
}

public struct ConfigurationError: Error, Sendable, Equatable, CustomStringConvertible {
    public let line: Int?        // nil for file-level errors, e.g. unreadable or not UTF-8
    public let message: String
    public var description: String   // "vault.conf line 3: …" or "vault.conf: …"
}
```

With `allowTestKeys == false`, the `test_` keys are unknown keys. Only the two `main.swift` files set it, to `true` in debug builds; the CLI needs it too, because `init` reads the same file.

**Passphrase.**

```swift
public struct Passphrase: ~Copyable {
    public init(consumingZeroing data: inout Data)       // copies bytes in, then zeroes data
    public init(consumingZeroing bytes: inout [UInt8])
    public var count: Int { get }
    public func withBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R
    public func matches(_ other: borrowing Passphrase) -> Bool   // constant-time compare
    deinit                                                // memset_s over the buffer, then free
}
```

The buffer is allocated with `UnsafeMutableRawBufferPointer.allocate`. `Passphrase` is deliberately not `Sendable`, not `Codable`, not `CustomStringConvertible`, and has no API that returns its contents as `String` or `Data`.

No API takes a `Passphrase?`. Converting a `Passphrase` to an optional consumes it, so a borrowed value can never be passed to a `borrowing Passphrase?` parameter, and an owned one would be moved away. An operation that may or may not carry a passphrase is two methods instead, one without and one with `passphrase: borrowing Passphrase` (see `ProcessRunning` and `AgentClient`).

**Errors and images.**

```swift
public struct HoldingProcess: Sendable, Equatable, Codable { public let pid: Int32; public let name: String }

public enum VaultError: Error, Sendable, Equatable {
    case imageExists(path: String)
    case notFound(path: String)
    case wrongPassphrase
    case busy([HoldingProcess])
    case timedOut
    case hdiutilFailed(status: Int32, message: String)   // first non-empty stderr line, else "exited with status <n>"
    case diskArbitration(status: Int32)
    case io(String)
}

public struct AttachedImage: Sendable, Equatable {
    public let imagePath: URL      // as hdiutil reports it; Vault resolves symlinks when matching
    public let wholeDisk: String   // lowest-numbered entity without a slice suffix, e.g. "disk4"
    public let volumeDisk: String? // BSD name of the entity that has a mount-point
    public let mountPoint: URL?    // nil when attached but not mounted
    public static func decodeInfo(_ plist: Data) throws(VaultError) -> [AttachedImage]
    public static func decodeAttach(_ plist: Data, imagePath: URL) throws(VaultError) -> AttachedImage
}

public protocol DiskImages: Sendable {
    func create(at image: URL, volumeName: String, passphrase: borrowing Passphrase) async throws(VaultError)
    func attach(_ image: URL, mountPoint: URL?, passphrase: borrowing Passphrase) async throws(VaultError) -> AttachedImage
    func attached() async throws(VaultError) -> [AttachedImage]
}
public struct HdiutilDiskImages: DiskImages {
    public init(runner: any ProcessRunning, hdiutil: URL = URL(filePath: "/usr/bin/hdiutil"))
}
```

`HdiutilDiskImages` builds these argument lists and maps the results. Every `hdiutil` call has a 60 s timeout; `ProcessLaunchError` becomes `timedOut` or `io`.

| Operation | Arguments | Result mapping |
| --- | --- | --- |
| create | `create -type SPARSEBUNDLE -fs APFS -encryption AES-256 -size 1g -volname <volume name> -stdinpass -quiet <image>` | Exit 0: success. Otherwise `hdiutilFailed` |
| attach | `attach -plist -owners on -stdinpass [-mountpoint <mount>] <image>` | Exit 0: `decodeAttach(stdout, imagePath: <image>)`, since the attach plist names no image path. stderr containing `authentication error` (case-insensitive): `wrongPassphrase`. Otherwise `hdiutilFailed` |
| info | `info -plist` | Exit 0: `decodeInfo(stdout)`: `images[]` → `image-path`, `system-entities[]` → `dev-entry`, optional `mount-point`. BSD name = `dev-entry` without `/dev/`. Images without a whole disk (still attaching) are left out. Otherwise `hdiutilFailed` |

Undecodable plist output, and an attach plist without a whole disk, become `hdiutilFailed(status: 0, message: "unreadable plist")`.

**Whole disk.** `hdiutil` lists two whole disks per encrypted APFS image: the image's own device and the APFS container synthesized on top of it, for example `disk8` and `disk9`. Ejecting the image's device ejects both. The order of `system-entities` differs between `attach` (a slice first) and `info` (the device first), but the image's device is always created first, so `wholeDisk` is the lowest-numbered entity named `disk<n>` without a slice suffix. `volumeDisk` is the entity with a `mount-point`, normally the container's slice such as `disk9s1`.

**Detacher.**

```swift
public enum DiskArbitrationStatus {
    public static let busy = Int32(bitPattern: 0xF8DA_0002)     // kDAReturnBusy
    public static let unixBusy = Int32(0xC000 | 16)            // unix_err(EBUSY)
    public static func isBusy(_ status: Int32) -> Bool         // either of the two
}

public struct Detacher: Sendable {
    public init(arbitrator: any DiskArbitrating, inspector: any ProcessInspecting, clock: any WallClock)
    public func detach(_ image: AttachedImage, timeout: Duration) async throws(VaultError)
}
```

1. If `volumeDisk` is set: `unmount(volumeDisk)`. Then `eject(wholeDisk)`.
2. A busy dissent on either step (`DiskArbitrationStatus.isBusy`): throw `busy(holders)`, where holders are `inspector.pids(usingVolumeAt: mountPoint)` without `currentPID`, named by `inspector.name(of:)` or `?`, sorted by PID. Any other dissent: `diskArbitration(status:)`.
3. The two steps race `clock.sleep(until: now + timeout)` in a task group; the sleep winning throws `timedOut`. A task group waits for every child, so `SystemDiskArbitration` returns from `unmount` and `eject` as soon as the calling task is cancelled.

`DiskArbitrationStatus.busy` MUST equal `kDAReturnBusy`, and `unixBusy` MUST equal `unix_err(EBUSY)`; a VaultSystem test asserts both, since VaultKit does not import DiskArbitration. An unmount refused because a process holds a file reports `unixBusy`, not `kDAReturnBusy`, as the system tests showed.

**Facade.**

```swift
public struct Vault: Sendable {
    public init(configuration: VaultConfiguration, images: any DiskImages, detacher: Detacher,
                fileSystem: any FileSystem)
    public func imageExists() -> Bool
    public func attachedImage() async throws(VaultError) -> AttachedImage?   // matching resolved path
    public static let defaultVolumeName = "Vault"
    public func create(volumeName: String, passphrase: borrowing Passphrase) async throws(VaultError)   // exists → imageExists
    public func attach(passphrase: borrowing Passphrase) async throws(VaultError) -> AttachedImage
    public func restrictMountPoint(_ image: AttachedImage) throws(VaultError)  // mode 700
    public func detach(_ image: AttachedImage, timeout: Duration) async throws(VaultError)
}
```

`attach` throws `notFound` when the image does not exist and creates the configured `mountPoint` first. `FileSystemError` becomes `io`.

**Auto-close policy.**

```swift
public struct AutoClosePolicy: Sendable, Equatable {
    public enum Trigger: String, Sendable, Codable { case deadline, retry, sleep, wake, screenLock, agentStop }
    public enum Action: Sendable, Equatable { case idle, wait(until: Date), detach(Trigger) }
    public private(set) var deadline: Date?
    public private(set) var retryAt: Date?
    public private(set) var holders: [HoldingProcess]
    public private(set) var hasNotified: Bool
    public init()
    public static let maximumWait: Duration                     // 30 s
    @discardableResult
    public mutating func start(now: Date, timeout: Duration) -> Date   // open, adopt and extend; returns the deadline
    public func nextAction(now: Date) -> Action
    public mutating func busy(now: Date, holders: [HoldingProcess], retryInterval: Duration) -> Bool
    public mutating func end()
}
```

- `start` sets `deadline = now + timeout` and clears `retryAt`, `holders` and `hasNotified`.
- `nextAction`: no deadline → `idle`. With `retryAt`: `detach(.retry)` once `now >= retryAt`, else `wait(until: min(retryAt, now + 30 s))`. Without: `detach(.deadline)` once `now >= deadline`, else `wait(until: min(deadline, now + 30 s))`.
- `busy` sets `retryAt = now + retryInterval` and `holders`, and returns `true` only the first time per session.
- `end` returns to the initial state.

**Texts and notifications.**

```swift
public enum StatusFormatter {
    public static func line(for status: VaultStatus, now: Date) -> String   // section 8.3
}

public struct Notifier: Sendable {
    public init(runner: any ProcessRunning, log: any VaultLogging,
                osascript: URL = URL(filePath: "/usr/bin/osascript"))
    public static func busyMessage(holders: [HoldingProcess]) -> String    // section 7.6
    public static func arguments(title: String, message: String) -> [String]
    public func post(message: String) async   // title "vault", 5 s timeout, never throws
}
```

`arguments` returns `["-e", "on run argv", "-e", "display notification (item 2 of argv) with title (item 1 of argv)", "-e", "end run", title, message]`. `post` logs a launch failure, a timeout and a non-zero exit with `log.error`.

### 5.3 VaultSystem adapters

Each adapter is a public type conforming to one port. Its default initializer uses the real system; extra initializer parameters exist only so that system tests can reach every line without touching the user's real vault, agent or screen.

| Adapter | Port | System API | How system tests reach every line |
| --- | --- | --- | --- |
| `SystemProcessRunner` | `ProcessRunning` | `Foundation.Process`, `Pipe`, `terminationHandler` | `/bin/cat` echoes passphrase plus NUL; `/usr/bin/false` returns status 1; a missing path throws `launchFailed`; `/bin/sleep 5` with a 100 ms timeout throws `timedOut` and the process is gone |
| `SystemDiskArbitration` | `DiskArbitrating` | `DASession` on a private serial queue; `DADiskUnmount`, `DADiskEject`; description-changed callback on `kDADiskDescriptionVolumePathKey` and disappeared callback, bridged into one `AsyncStream` | A `ThrowawayImage` yields `volumeMounted`, then `unmount` and `eject` succeed and `disappeared` arrives; a held `FileHandle` gives `dissented(unixBusy)`; a BSD name DiskArbitration cannot use gives `kDAReturnBadArgument`; a caller cancelled before DiskArbitration answers gets `kDAReturnError` at once; ejecting `disk999` gives another dissent; an unmount event (volume path cleared) yields nothing |
| `SystemProcessInspector` | `ProcessInspecting` | `proc_listpidspath` with `PROC_LISTPIDSPATH_PATH_IS_VOLUME`, `proc_name`, `getpid` | The test's own PID is listed while it holds a file on a throwaway volume; an unused path gives `[]`; `name(of: Int32.max)` is `nil` |
| `SystemPowerEvents` | `PowerEventSource` | `IORegisterForSystemPower`, `IONotificationPortSetDispatchQueue`, `IOAllowPowerChange` | Registration runs in the test process; `isRegistered` tells the runtime whether it succeeded. Tests also call the C callback directly. The C callback forwards to an internal `handle(messageType:argument:)`, which tests call directly with `kIOMessageCanSystemSleep`, `kIOMessageSystemWillSleep`, `kIOMessageSystemHasPoweredOn` and an unknown message. `allow()` is called twice (idempotent). An injected `fallbackDelay` (default 20 s) of 50 ms proves the adapter allows sleep on its own. An injected registration function that fails proves the failure path |
| `SystemScreenLockEvents` | `EventSource` | `DistributedNotificationCenter` observer | An injected notification name (default `com.apple.screenIsLocked`) unique to the test is posted, so the real agent never sees it |
| `SystemSignalEvents` | `EventSource` | `signal(_, SIG_IGN)` plus a `DispatchSource` signal source | An injected signal (default `SIGTERM`); tests use `SIGUSR2` and `raise` |
| `SystemClock` | `WallClock` | `Date()`, `DispatchSourceTimer` scheduled with `wallDeadline` | Sleeping until now + 50 ms returns; a deadline in the past returns at once; cancelling the task throws `CancellationError` |
| `SystemFileSystem` | `FileSystem` | `FileManager`, `chmod` | Every method on a temp directory, plus each failure (missing file, unwritable parent, missing path for `chmod`) |
| `TerminalPassphraseReader` | `PassphraseReading` | `open(path, O_RDWR \| O_NOCTTY)`, `termios` with `ECHO` off and restored, `read` up to newline. Default path `/dev/tty` | An `openpty` pair: the test writes to the master and the reader opens the slave's path. Covers prompt output, echo restored, empty input, 1024 bytes, a missing path |
| `StreamPassphraseReader` | `PassphraseReading` | `read(2)` on a file descriptor, default stdin | A `pipe` with a line, with `\r\n`, with EOF and no newline, empty, too long |
| `Terminal` | (helper) | `isatty` | `isInteractive(fileDescriptor:)` is `true` for a pty slave and `false` for a pipe |
| `SystemLog` | `VaultLogging` | `os.Logger(subsystem: "com.panjas.vault", category:)` | Both levels are called |

The termios reader replaces `readpassphrase(3)`, which can only read the controlling terminal. A test process has no controlling terminal, so `readpassphrase` could never be covered.

Adapters contain no `switch`, `if` or `guard` beyond what the API's own error reporting forces. Any branch on a result belongs in VaultKit. A VaultSystem test also asserts that `DiskArbitrationStatus.busy` and `unixBusy` match the framework.

### 5.4 VaultAgentCore

```swift
public enum ServiceEvent: Sendable {
    case diskMounted(bsdName: String), diskDisappeared(bsdName: String)
    case willSleep(any PowerAcknowledging), hasPoweredOn, screenLocked
}

public actor VaultService {
    public init(environment: [String: String], allowTestKeys: Bool, images: any DiskImages,
                detacher: Detacher, fileSystem: any FileSystem, clock: any WallClock,
                notifier: Notifier, log: any VaultLogging)
    public var status: VaultStatus { get }
    public func handle(_ request: AgentRequest, secret: Data) async -> AgentReply
    public func handle(_ event: ServiceEvent) async
    public func adoptIfMounted() async
    public func stop() async                     // one detach, 15 s, then returns
}

public struct AgentRequestHandler: Sendable {
    public init(service: VaultService)
    /// nil: the XPC message could not be decoded as AgentPacket.
    public func handle(_ packet: AgentPacket?) async -> AgentPacket
}

public struct AgentRuntime: Sendable {
    public struct Sources: Sendable {
        public var disk: any DiskArbitrating, power: any PowerEventSource
        public var screenLock: any EventSource, stop: any EventSource
    }
    public let serviceName: String
    /// powerRegistered: whether the power source registered with IOKit; a failure is logged at start.
    public init(service: VaultService, sources: Sources, log: any VaultLogging, serviceName: String, powerRegistered: Bool = true)
    public static func live(environment: [String: String], allowTestKeys: Bool,
                            stopSignal: Int32 = SIGTERM,
                            screenLockName: String = "com.apple.screenIsLocked") -> AgentRuntime
    /// Logs the start, adopts a mounted vault, starts one task per event source, returns the handler.
    public func start(onStop: @escaping @Sendable (Int32) -> Void) async -> AgentRequestHandler
    /// Logs why the XPC listener could not start; returns the exit status 69.
    public func listenFailed(_ error: any Error) -> Int32
}
```

`VaultService` owns its auto-close timer as a `Task` that awaits `clock.sleep(until:)` and then evaluates the policy. The timer wakes at `retryAt ?? deadline`, at most `AutoClosePolicy.maximumWait` from now; when it fires, `policy.nextAction` decides between detaching and waiting again. Rescheduling cancels the previous task.

Actor reentrancy would let operations interleave at their suspension points, so every request, event, adoption and stop runs through one serial chain of tasks inside the actor: an operation starts only when the previous one has finished. Because of that, a disappearance caused by the agent's own detach is processed after the session has ended and needs no special case. A `will sleep` budget is measured from the moment the event arrives, so time spent waiting behind another operation counts against it.

VaultKit helpers the cores use: `Date.adding(_: Duration) -> Date`, `HoldingProcess.listing(_:) -> String` (`Terminal (812), ssh (901)`), and `Data.zeroBytes()`, which every holder of a `secret` calls on its copy. With a manual clock from `TestSupport`, every row of the state machine in 7.3 runs in microseconds.

### 5.5 VaultCLICore

```swift
public struct CLIContext: Sendable {
    public var environment: [String: String]
    public var currentDirectory: URL                     // init resolves a relative IMAGE against it
    public var transport: any AgentTransport
    public var runner: any ProcessRunning
    public var fileSystem: any FileSystem
    public var clock: any WallClock
    public var arbitrator: any DiskArbitrating           // for the detach at the end of init
    public var inspector: any ProcessInspecting
    public var isInteractive: Bool                       // stdin is a terminal
    public var terminalReader: any PassphraseReading
    public var stdinReader: any PassphraseReading
    public var stdout: @Sendable (String) -> Void
    public var stderr: @Sendable (String) -> Void
    public var setUmask: @Sendable (UInt16) -> Void
    public var allowTestKeys: Bool                       // for init's configuration
    public static func live(transport: any AgentTransport, allowTestKeys: Bool) -> CLIContext
}

public enum VaultCLI {
    public static func run(arguments: [String], context: CLIContext) async -> Int32
}

public struct AgentClient: Sendable {
    public init(transport: any AgentTransport, clock: any WallClock, timeout: Duration = .seconds(60))
    public func send(_ request: AgentRequest) async throws(TransportError) -> AgentReply
    public func send(_ request: AgentRequest, passphrase: borrowing Passphrase) async throws(TransportError) -> AgentReply
}
```

`init` detaches the image it attached, through `Vault.detach`, so the context carries a disk arbitrator and a process inspector; `live` uses the VaultSystem adapters. `AgentClient` races the exchange and the timeout through VaultSystem's `FirstResult`, which returns the first result without waiting for the other, because an XPC exchange cannot be cancelled. `init` runs `sudo mdutil` only when the attached volume is mounted; when `restrictMountPoint` fails, it detaches the image again before reporting the error.

```swift
```

`VaultCLI.run` parses with `VaultCommand.parseAsRoot(arguments)` and never calls ArgumentParser's `main()` or `exit`. A parse error or help request is printed with `VaultCommand.fullMessage(for:)`: to stdout for exit code 0, to stderr otherwise. The exit code comes from `VaultCommand.exitCode(for:)`. Each subcommand conforms to an internal `VaultSubcommand` protocol with `execute(in: CLIContext) async -> Int32`. A parse result that is not a `VaultSubcommand` is either the root command (no arguments) or ArgumentParser's built-in help command, which `parseAsRoot` returns for `vault help <subcommand>` and `vault <subcommand> --help`. `VaultCLI.run` calls its `run()`: the help command reports the subcommand's help as a clean exit, printed like a parse result to stdout with exit 0; the root command's `run()` does nothing, after which the root help text is printed and 0 returned. `AgentClient` races each exchange against `clock.sleep` for the timeout and zeroes its copy of the secret after the exchange. A busy failure lists one holder per line as two spaces, the PID, one space and the name. A reply that does not fit the request (for example `closed` to `status`) is reported as `vault: internal error: unexpected reply …`, exit 1.

### 5.6 Exempt executables

The two executables are the only code outside the gate, because an XPC Mach-service listener only works inside a process that launchd started for that service. Their four files are given here in full. The implementer writes them as shown and may change them only where the installed SDK's Swift XPC API forces it. Such a change adds no condition, loop or decision. The integration tests (11.9) exercise these files end to end.

`Sources/vault-agent/main.swift`:

```swift
import Foundation
import VaultAgentCore
import XPC

#if DEBUG
let allowTestKeys = true
#else
let allowTestKeys = false
#endif

let runtime = AgentRuntime.live(environment: ProcessInfo.processInfo.environment, allowTestKeys: allowTestKeys)
let handler = await runtime.start(onStop: { status in exit(status) })
let listener: XPCListener
do {
    listener = try XPCAgentListener.start(serviceName: runtime.serviceName, handler: handler)
}
catch {
    exit(runtime.listenFailed(error))
}
withExtendedLifetime(listener) {
    // Without an input source the main run loop returns at once and the agent would exit.
    RunLoop.main.add(NSMachPort(), forMode: .default)
    RunLoop.main.run()  // distributed notifications need the main run loop
}
```

`Sources/vault-agent/XPCAgentListener.swift`:

```swift
import VaultAgentCore
import VaultKit
@preconcurrency import XPC

enum XPCAgentListener {
    static func start(serviceName: String, handler: AgentRequestHandler) throws -> XPCListener {
        try XPCListener(service: serviceName) { request in
            request.accept { (message: XPCReceivedMessage) -> (any Encodable)? in
                let packet = try? message.decode(as: AgentPacket.self)
                Task { message.reply(await handler.handle(packet)) }
                return nil
            }
        }
    }
}
```

`XPCReceivedMessage` is not `Sendable` in the macOS SDK, so under strict concurrency the `Task` that replies to it is rejected. `@preconcurrency import XPC` is the SDK-forced change that lets the file compile; it adds no logic. `nonisolated(unsafe)` does not help here, and `@unchecked Sendable` wrappers are forbidden.

`Sources/vault/main.swift`:

```swift
import Foundation
import VaultCLICore
import VaultKit

#if DEBUG
let allowTestKeys = true
#else
let allowTestKeys = false
#endif

let environment = ProcessInfo.processInfo.environment
let transport = XPCAgentTransport(serviceName: AgentProtocol.serviceName(environment: environment))
let context = CLIContext.live(transport: transport, allowTestKeys: allowTestKeys)
exit(await VaultCLI.run(arguments: Array(CommandLine.arguments.dropFirst()), context: context))
```

`Sources/vault/XPCAgentTransport.swift`:

```swift
import VaultKit
import XPC

struct XPCAgentTransport: AgentTransport {
    let serviceName: String

    func exchange(_ packet: AgentPacket) async throws(TransportError) -> AgentPacket {
        do {
            let session = try XPCSession(machService: serviceName)
            defer { session.cancel(reason: "vault request finished") }
            return try await withCheckedThrowingContinuation { continuation in
                do {
                    try session.send(packet) { result in
                        continuation.resume(with: Result { try result.get().decode(as: AgentPacket.self) })
                    }
                }
                catch {
                    continuation.resume(throwing: error)
                }
            }
        }
        catch {
            throw TransportError(message: String(describing: error))
        }
    }
}
```

The timeout, error messages and exit codes for an unreachable agent all live in `AgentClient` and `VaultCLI`, where they are measured.

`RunLoop.main.run()` returns at once when the main run loop has no input source, and neither the XPC listener nor the distributed notification observer adds one; the integration tests showed the agent exiting with status 0 right after start. `main.swift` therefore adds an `NSMachPort` to the main run loop before running it. This is the only change to the listings beyond the agreed `@preconcurrency import XPC` and `swift format` line breaks.

## 6. Wire protocol

XPC carries exactly one type, `AgentPacket`, in both directions. All encoding, decoding and versioning happens in VaultKit's `AgentWire`, so it is measured; the XPC adapters only move packets. The passphrase never goes into JSON: it travels as raw bytes in `secret`, so no base64 `String` of it ever exists.

```swift
public enum VaultKitInfo { public static let version = "0.17.0" }   // the project version, kept current

public enum AgentProtocol {
    public static let version = 2   // 2: open and extend carry an optional timeout
    public static let defaultServiceName = "com.panjas.vault-agent"
    /// VAULT_AGENT_SERVICE when set and non-empty, else defaultServiceName.
    public static func serviceName(environment: [String: String]) -> String
}

public struct AgentPacket: Codable, Sendable, Equatable {
    public var json: Data     // an AgentEnvelope or an AgentReply, JSON-encoded
    public var secret: Data   // the passphrase for .open; empty otherwise
}

public struct AgentVersionProbe: Codable, Sendable { public let version: Int }
public struct AgentEnvelope: Codable, Sendable { public let version: Int; public let request: AgentRequest }

public enum AgentRequest: Codable, Sendable, Equatable {
    case open(timeoutMinutes: Int?)     // nil: the configured timeout
    case extend(timeoutMinutes: Int?)
    case close, status
    public var timeoutMinutes: Int? { get }
}

public struct VaultSession: Codable, Sendable, Equatable {
    public let imagePath: String
    public let mountPoint: String
    public let deadline: Date
}

public enum VaultStatus: Codable, Sendable, Equatable {
    case closed
    case open(VaultSession)
    case closing(VaultSession, holders: [HoldingProcess])   // auto-close failed as busy, retrying
}

public enum AgentReply: Codable, Sendable, Equatable {
    case opened(VaultSession)
    case closed
    case status(VaultStatus)
    case failure(AgentFailure)
}

public enum AgentFailure: Error, Codable, Sendable, Equatable {
    case notFound(path: String)
    case wrongPassphrase
    case notOpen
    case busy([HoldingProcess])
    case invalidConfiguration(String)   // ConfigurationError.description
    case hdiutilFailed(String)
    case diskArbitration(Int32)
    case timedOut
    case versionMismatch(agent: Int)
    case internalError(String)
}

public protocol JSONCoding: Sendable {
    func encode<T: Encodable>(_ value: T) throws -> Data
    func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T
}
public struct FoundationJSONCoding: JSONCoding { public init() }   // sorted keys, dates as seconds since 1970

public struct AgentWire: Sendable {
    public init(coding: any JSONCoding = FoundationJSONCoding())
    public func packet(for request: AgentRequest, secret: Data) throws(TransportError) -> AgentPacket
    public func request(from packet: AgentPacket) -> Result<AgentRequest, AgentFailure>
    public func packet(for reply: AgentReply) throws(TransportError) -> AgentPacket
    public func reply(from packet: AgentPacket) throws(TransportError) -> AgentReply
}
```

`VaultKitInfo.version` is the single source of the project version. It follows semantic versioning, starts at `0.1.0`, is bumped with every code change, and becomes `1.0.0` when the acceptance criteria of section 13 pass.

`JSONCoding` is injected so tests can make encoding and decoding fail; without that, those error paths could never be reached and the gate could not pass.

| Request | Success reply | Possible failures |
| --- | --- | --- |
| `.open(timeoutMinutes:)` (passphrase in `secret`) | `.opened(session)` | `notFound`, `wrongPassphrase`, `invalidConfiguration`, `hdiutilFailed`, `timedOut`, `internalError` |
| `.extend(timeoutMinutes:)` | `.opened(session)` with the new deadline | `notOpen`, `invalidConfiguration` |

A timeout outside 1 to 1440 minutes is answered with `internalError("timeout must be an integer from 1 to 1440")` before anything else happens; the CLI rejects such values itself as a usage error.
| `.close` | `.closed` (also when already closed) | `busy`, `diskArbitration`, `timedOut`, `invalidConfiguration` |
| `.status` | `.status(…)` | `invalidConfiguration` |

`VaultError` maps to `AgentFailure` case by case with the same names, through `AgentFailure.init(_: VaultError)`; `io` becomes `internalError`, and `imageExists`, which cannot occur in the agent, becomes `internalError("<path> already exists")`.

**Versioning.** `request(from:)` first decodes `json` as `AgentVersionProbe`. A version other than `AgentProtocol.version` gives `.failure(.versionMismatch(agent: AgentProtocol.version))` without decoding further. Only then does it decode `AgentEnvelope`. Any decoding failure gives `.failure(.internalError("malformed request"))`.

**Handling rules.**

- `AgentRequestHandler.handle(nil)` (the XPC message was not an `AgentPacket`) replies `internalError("malformed request")`.
- When encoding a reply fails, the handler encodes `.failure(.internalError("reply encoding failed"))` instead. When that also fails, it returns a packet with empty `json`, which the client reports as `malformed reply`.
- Every holder of a `secret` zeroes its own `Data` with `withUnsafeMutableBytes` before releasing it: the CLI's `AgentClient` after the exchange, the handler after passing it on, `VaultService` after building the `Passphrase`.
- The CLI uses one `XPCSession` per invocation. `AgentClient` enforces a 60 s timeout per exchange; any `TransportError` or timeout means the agent is unreachable (exit 69).

## 7. vault-agent

The agent is the only process that opens or closes the vault after `init`. All mutable state lives in one actor, `VaultService`: the last valid configuration, the current session (attached image, the configuration it was opened with, the `AutoClosePolicy`) and the timer. Every event is funnelled into that actor, so no two vault operations overlap.

### 7.1 Startup

1. `AgentRuntime.live` builds the real adapters from VaultSystem, `HdiutilDiskImages`, `Detacher`, `Notifier` and the `VaultService`. The stop source is `SystemSignalEvents` for SIGTERM, which ignores SIGTERM's default action.
2. `start(onStop:)` logs `vault-agent <VaultKitInfo.version> started, pid <pid>, service <name>`.
3. The service loads the configuration. On failure it logs the error and continues without one.
4. One `Task` per event source (disk, power, screen lock, stop) forwards its `AsyncStream` into the service.
5. With a valid configuration, `adoptIfMounted()` adopts a matching image if its volume is mounted (7.3). A matching image attached without a mounted volume is logged and left alone.
6. `start` returns the `AgentRequestHandler`; `main.swift` starts the XPC listener with it (5.6) and runs the main run loop, which distributed notifications need.

### 7.2 Event sources

| Event | Source (adapter) | Delivery |
| --- | --- | --- |
| Request | `XPCAgentListener` (exempt) | `AgentRequestHandler.handle(packet)`; reply when the service is done |
| Timer | `VaultService`'s own `Task` awaiting `WallClock.sleep(until:)` at the policy's next date | `SystemClock` schedules with `wallDeadline`, so the wait keeps counting while the Mac sleeps |
| Can sleep | `SystemPowerEvents`, `kIOMessageCanSystemSleep` | The adapter calls `IOAllowPowerChange` at once. Never vetoed; never reaches the service |
| Will sleep | `SystemPowerEvents`, `kIOMessageSystemWillSleep` | `.willSleep(ack)`. The service detaches within a 20 s budget measured with `WallClock`, then calls `ack.allow()`. The adapter itself allows sleep after its 20 s fallback, whatever the service does |
| Has woken | `SystemPowerEvents`, `kIOMessageSystemHasPoweredOn` | `.hasPoweredOn` |
| Screen locked | `SystemScreenLockEvents`, `com.apple.screenIsLocked` | `.screenLocked` |
| Volume mounted | `SystemDiskArbitration`, volume path became set | `.diskMounted(bsdName:)` |
| Disk disappeared | `SystemDiskArbitration` | `.diskDisappeared(bsdName:)` |
| Stop | `SystemSignalEvents`, SIGTERM from launchd (logout, shutdown, `bootout`, `kickstart -k`) | Handled as in 7.5 |

No callback blocks while waiting for the service. Adapters hand events over through `AsyncStream`s and return at once. `IOAllowPowerChange` may legally be called after the will-sleep callback has returned, so no semaphore is needed.

### 7.3 State machine

The agent is in one of three states. *Closed*: no session. *Open*: a session with a deadline. *Closing*: an automatic close failed as busy and is being retried.

| State | Event | Action | Next state |
| --- | --- | --- | --- |
| Closed | `open`, attach succeeds | Attach; `policy.start(now, timeout)` with the requested or the configured timeout | Open |
| Closed | `open` fails | Reply the failure | Closed |
| Closed | `extend` | Reply `notOpen` | Closed |
| Closed | `close` | Reply `closed` | Closed |
| Closed | Volume mounted, belonging to a matching image | Adopt: `policy.start`, log `adopted` | Open |
| Closed | Timer, sleep, wake, screen lock | Nothing | Closed |
| Open | `open` | Zero and drop the passphrase, then act as `extend` | Open |
| Open | `extend` | `policy.start` with the requested timeout, else the current file's; reply `opened` | Open |
| Open | `close` | Detach (15 s). Success: reply `closed`. Busy: reply `busy`, deadline unchanged | Closed or Open |
| Open | Timer says `detach(.deadline)` | Detach (15 s) | Closed, or Closing on busy |
| Open | Will sleep | Detach (within the 20 s window) | Closed, or Closing on busy or timeout |
| Open | Screen locked | Detach (15 s) | Closed, or Closing on busy |
| Open | Has woken | Re-evaluate the policy at once | per policy |
| Closing | Timer says `detach(.retry)` | Detach (15 s); busy again: `policy.busy`, no new notification | Closed or Closing |
| Closing | Has woken | Detach at once | Closed or Closing |
| Closing | Will sleep, screen locked | Detach | Closed or Closing |
| Closing | `open`, `extend` | `policy.start`: a fresh session, busy state cleared | Open |
| Closing | `close` | Detach (15 s); reply `closed` or `busy` | Closed or Closing |
| Open, Closing | Volume mounted | Ignored; this is normally the agent's own attach | unchanged |
| Open, Closing | Disk disappeared for the session's whole disk or volume | `policy.end`, cancel the timer, log `closed (external)` unless the agent's own detach caused it | Closed |
| any | Stop | 7.5 | process exits |

"Closing on busy" means: `policy.busy(now, holders, retryInterval)`; when it returns `true`, post the busy notification (7.6). A detach that ends in `timedOut` is treated like busy with an empty holder list. Any other detach error is logged at `.error` and treated like busy, so the agent keeps trying. After every transition the actor reschedules the timer from `policy.nextAction(now: Date())`.

A matching image is one whose resolved `image-path` equals the configuration's resolved image path. Adoption uses the current file's timeout. Adoption is triggered only by a mount, never by a disk merely appearing, so the agent never acts on an image that \`init\` or \`hdiutil\` is still attaching.

### 7.4 Request handling

Every request starts by re-reading the configuration. Invalid: reply `invalidConfiguration` and change nothing. For `open`, `AgentRequestHandler` passes `secret` to `VaultService.handle(_:secret:)`, which builds a `Passphrase(consumingZeroing:)` from its copy before doing anything else. The handler then zeroes its own copy, so both are zeroed even when the request fails. `status` replies `closed`, `open(session)` or `closing(session, holders:)` from the actor's state without touching the disk.

### 7.5 Stop

On the stop event in state Open or Closing, `VaultService.stop()` tries one detach with a 15 s limit and logs the result: `closed (agentStop)` or the failure. `AgentRuntime` then calls `onStop(0)`, which `main.swift` turns into `exit(0)`, whatever the outcome. In state Closed it calls `onStop(0)` at once. launchd's `ExitTimeOut` is 30 s, so the detach always has its full window. A vault left mounted because it was busy at stop is adopted by the next agent start.

### 7.6 Notifications

One notification per session, on the first busy failure of an automatic close (deadline, retry, sleep, screen lock). Title `vault`, message:

```
Could not close the vault: in use by Terminal (812), ssh (901). Retrying until it is free.
```

With no holder list (timeout): `Could not close the vault. Retrying until it is free.` A `close` request never posts a notification; the CLI prints the holders instead. The first run may prompt macOS to ask for notification permission for Script Editor, which `osascript` notifications are attributed to; the README says so.

### 7.7 Logging

`Logger(subsystem: "com.panjas.vault", category: "agent")`. Log at `.notice`: start, open (mount point, deadline), adopt, extend, close with its trigger, busy with trigger and holders, stop. Log configuration and unexpected errors at `.error`. Paths, process names and triggers are `privacy: .public`. Request payloads are never logged.

## 8. vault CLI

`VaultCLI.run` (5.5) implements the CLI. The root `VaultCommand` is a `ParsableCommand` with abstract `Keep keys and certificates in an encrypted vault.`, version `VaultKitInfo.version`, and subcommands `init`, `open`, `close`, `status`. `vault` without arguments prints the help text and exits 0. Every subcommand's `execute` first calls `context.setUmask(0o077)`. All external processes, including `sudo mdutil`, run through `context.runner`.

### 8.1 Passphrase input

- `context.isInteractive` (stdin is a terminal): read with `context.terminalReader`, a `TerminalPassphraseReader` on `/dev/tty`. It writes the prompt to the terminal, turns echo off and restores it on every path.
- Otherwise: read with `context.stdinReader`, a `StreamPassphraseReader` on stdin, up to the first `\n` or EOF, dropping a trailing `\r`. This is for tests and scripts.
- Both read into a buffer that is zeroed after the `Passphrase` is built. `empty`: `vault: empty passphrase`, exit 1. `tooLong` (more than 1023 bytes): `vault: passphrase longer than 1023 bytes`, exit 1. `unavailable(m)`: `vault: cannot read the passphrase: m`, exit 1.

### 8.2 Commands

| Command | Steps | stdout on success |
| --- | --- | --- |
| `vault init <name> --image <path> [--mount <path>] [--timeout <minutes>]` | Runs locally through VaultKit, without the agent. `name` and `--image` are required. 0. Usage errors (exit 64): a missing `name` or `--image`; a name `nameProblem` rejects; `--image` not ending in `.sparsebundle` or containing a line break; an empty `--mount` or one containing a line break; a `--timeout` outside 1 to 1440. 1. Load the configuration (error: exit 78). The name replaces the configured name, `--image` the configured image and `--mount` the configured mount point: `~/` is the home directory, a relative path starts at the working directory. 2. Image exists: exit 1. 3. Prompt ` New passphrase:  ` and ` Repeat passphrase:  `; no match: exit 1. 4. `Vault.create` with the name as the volume name. 5. `Vault.attach`, `restrictMountPoint`; if that fails, detach again and exit 1. 6. Run `/usr/bin/sudo /usr/bin/mdutil -i off <mount>`, adding `-n` after `sudo` when stdin is not a TTY. If it fails, print to stderr `vault: could not turn off Spotlight indexing; run: sudo mdutil -i off "<mount>"` and continue. 7. `Vault.detach` with a 15 s limit. A running agent may adopt the brief mount; that is harmless, as it sees the volume disappear again. 8. Write `name`, `image` and, when given, `mount` and `timeout` to `vault.conf`, with absolute paths (section 4); if that fails: `vault: the image was created, but <path> could not be written: <message>`, exit 1. | `created <image path>`, then `wrote <vault.conf path>` |
| `vault open [name] [--timeout <minutes>]` | 0. Check the name (below). 1. Send `.status`. 2. Open or Closing: send `.extend`. Closed: read the passphrase with prompt ` Passphrase:  ` and send `.open`. Both carry `--timeout` (1 to 1440, else exit 64), which replaces the configured timeout for this session. | The mount point, as the only line |
| `vault close [name]` | Check the name (below). Send `.close`. | Nothing |
| `vault status [name]` | Check the name (below). Send `.status`; print `StatusFormatter.line`. | One status line |

There is one vault for now, but the commands that address a vault already take its name, so that a later version can manage several without changing the CLI. Without a name, a command means the configured vault. With a name, the CLI loads `vault.conf` (invalid: exit 78) and compares the name with its `name` setting, `Vault` when unset; on a mismatch it prints `vault: no vault named <name>; the configured vault is <configured name>` and exits 1 before contacting the agent. The agent knows nothing of names.

`open`'s output makes `cd "$(vault open)"` work. Nothing else is ever written to stdout by `open`; prompts go to `/dev/tty` and messages to stderr.

### 8.3 Status line

| State | Line |
| --- | --- |
| Closed | `closed` |
| Open | `open at <mount point> — auto-close in <N> min`, N = remaining seconds / 60 rounded up, at least 1 |
| Closing with holders | `open at <mount point> — closing, in use by Terminal (812), ssh (901)` |
| Closing without holders | `open at <mount point> — closing, retrying` |

The dash is U+2014 with one space on each side.

### 8.4 Errors and exit codes

All error messages go to stderr, start with ` vault:  ` and end with a newline.

| Condition | Message | Exit |
| --- | --- | --- |
| Usage error (ArgumentParser) | ArgumentParser's own text | 64 |
| Configuration invalid (`init`, or `invalidConfiguration` from the agent) | `vault: <ConfigurationError.description>` | 78 |
| Agent unreachable or no reply within 60 s | `vault: cannot reach vault-agent (<service>); check launchctl print gui/<uid>/<service> or run ./build.sh install` | 69 |
| `versionMismatch(agent:)` | `vault: vault-agent speaks protocol <n>, this vault speaks <m>; run ./build.sh install` | 69 |
| `notFound` | `vault: no vault at <path>; run vault init` | 1 |
| `imageExists` | `vault: <path> already exists` | 1 |
| `wrongPassphrase` | `vault: wrong passphrase` | 1 |
| Passphrases differ (`init`) | `vault: passphrases do not match` | 1 |
| `busy(holders)` | `vault: the vault is in use by:` then one line per holder, `   <pid> <name> ` | 1 |
| `timedOut` | `vault: the operation timed out` | 1 |
| `hdiutilFailed(m)` | `vault: hdiutil: <m>` | 1 |
| `diskArbitration(s)` | `vault: disk arbitration error <s as 0x%08x>` | 1 |
| `notOpen` | Not shown; `open` only sends `extend` after seeing Open or Closing, and retries with a passphrase prompt if it gets `notOpen` | — |
| `internalError(m)` | `vault: internal error: <m>` | 1 |

## 9. Build and installation

All build, test and install tasks go through `build.sh` at the repository root, a Bash 3.2 script around the Swift build driver. There is no Makefile and no installer package.

| Command | What it does |
| --- | --- |
| `./build.sh build` | `swift build -c release` |
| `./build.sh test` | `swift build`, then `swift test --enable-code-coverage` with `VAULT_BIN_DIR` set to the debug bin path, then the coverage gate (11.1). Any test failure or any miss fails the command |
| `./build.sh test <args…>` | The same with extra arguments for `swift test`, e.g. `--filter VaultKitTests`. A filtered run skips the gate and never counts as passing it |
| `./build.sh coverage` | Re-evaluates the gate against the last full test run |
| `./build.sh lint` | `swift format lint --strict --recursive Package.swift Sources Tests` |
| `./build.sh format` | Reformats the same paths in place |
| `./build.sh install` | Builds release, stops a running agent and waits until it is gone (at most 35 s), copies `vault` and `vault-agent` to `$PREFIX/bin` (default `~/.local/bin`), renders the plist, checks it with `plutil -lint`, loads it with `launchctl bootstrap` |
| `./build.sh uninstall` | Stops the agent, removes both binaries and the plist |
| `./build.sh clean` | `swift package clean` |
| `./build.sh help` | Prints the usage text |

Usage errors exit 64; failures exit 1 with a ` build.sh:  ` message. Stopping the old agent first gives it time to close an open vault (7.5), so `install` and `uninstall` both close an open vault. Neither touches the image or the configuration file.

`build.sh`, verbatim. It MUST pass `shellcheck -s bash` with no findings.

```bash
#!/bin/bash
#
# build.sh — build, test, lint, install and uninstall vault.
#
# Wraps the Swift build driver and installs vault, vault-agent and the
# launch agent that runs vault-agent at login. Compatible with the
# Bash 3.2 that ships with macOS.

set -euo pipefail

readonly LABEL="com.panjas.vault-agent"
readonly PREFIX="${PREFIX:-$HOME/.local}"
readonly BINDIR="$PREFIX/bin"
readonly AGENTS_DIR="$HOME/Library/LaunchAgents"
readonly PLIST="$AGENTS_DIR/$LABEL.plist"
readonly TEMPLATE="Resources/$LABEL.plist.in"
readonly STOP_TIMEOUT=35
readonly MEASURED_TARGETS="VaultKit VaultSystem VaultAgentCore VaultCLICore"
readonly EXEMPT_MAX_LINES=60
readonly COVERAGE_IGNORE='(/\.build/|/Tests/|/Sources/vault/|/Sources/vault-agent/)'
# Atomic coverage counters: Swift Testing runs tests in parallel, and a lost increment of a
# function's entry counter makes the regions derived from it read as never executed.
COVERAGE_FLAGS=(-Xswiftc -Xllvm -Xswiftc -instrprof-atomic-counter-update-all)
readonly COVERAGE_FLAGS
DOMAIN="gui/$(id -u)"
readonly DOMAIN

usage() {
    cat <<EOF
Usage: ./build.sh <command> [arguments]

Commands:
  build              Build release binaries
  test [args...]     Build debug binaries, run all tests with code coverage
                     and enforce the 100% coverage gate; extra arguments go
                     to 'swift test' (e.g. --filter Unit) and skip the gate
  coverage           Re-check the coverage gate against the last full test run
  lint               Check formatting with swift format
  format             Reformat Package.swift, Sources and Tests in place
  install            Build release binaries, install vault and vault-agent
                     to \$PREFIX/bin and (re)load the launch agent
  uninstall          Unload the launch agent and remove installed files
  clean              Remove build artifacts
  help               Show this text

Environment:
  PREFIX             Install prefix (default: ~/.local)
EOF
}

die() {
    echo "build.sh: $*" >&2
    exit 1
}

require_macos() {
    [[ "$(uname -s)" == "Darwin" ]] || die "vault builds and installs on macOS only"
    command -v swift >/dev/null 2>&1 || die "swift not found; install the Swift 6.4 toolchain"
}

agent_loaded() {
    launchctl print "$DOMAIN/$LABEL" >/dev/null 2>&1
}

# Stops a running agent and waits until launchd has removed the job, so an
# open vault gets its full close window (vault-agent detaches on SIGTERM).
agent_unload() {
    agent_loaded || return 0
    echo "stopping $LABEL"
    launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
    local waited=0
    while agent_loaded; do
        ((waited >= STOP_TIMEOUT)) && die "$LABEL did not stop within $STOP_TIMEOUT s"
        sleep 1
        waited=$((waited + 1))
    done
}

cmd_build() {
    swift build -c release
}

cmd_test() {
    swift build "${COVERAGE_FLAGS[@]}"
    VAULT_BIN_DIR="$(swift build --show-bin-path)" swift test --enable-code-coverage "${COVERAGE_FLAGS[@]}" ${1+"$@"}
    if [[ $# -eq 0 ]]; then
        coverage_gate
    else
        echo "coverage gate skipped: a filtered test run does not count"
    fi
}

# Fails unless an exempt executable directory holds exactly the given files,
# each at most EXEMPT_MAX_LINES lines long.
check_exempt_dir() {
    local dir="$1"
    shift
    local actual expected file lines
    actual="$(cd "$dir" && find . -type f -print | sed 's|^\./||' | LC_ALL=C sort | tr '\n' ' ')"
    expected="$(printf '%s\n' "$@" | LC_ALL=C sort | tr '\n' ' ')"
    [[ "$actual" == "$expected" ]] || die "coverage gate failed: $dir must contain exactly: $*"
    for file in "$@"; do
        lines="$(wc -l <"$dir/$file" | tr -d ' ')"
        ((lines <= EXEMPT_MAX_LINES)) ||
            die "coverage gate failed: $dir/$file has $lines lines (limit $EXEMPT_MAX_LINES)"
    done
}

coverage_gate() {
    check_exempt_dir Sources/vault main.swift XPCAgentTransport.swift
    check_exempt_dir Sources/vault-agent main.swift XPCAgentListener.swift

    local bin profdata bundle report measured target misses
    local objects=()
    bin="$(swift build --show-bin-path)"
    profdata="$bin/codecov/default.profdata"
    # SwiftPM builds one test bundle per test target; llvm-cov reads them all.
    for bundle in "$bin"/*.xctest; do
        [[ -d "$bundle" ]] || continue
        objects+=(-object "$bundle/Contents/MacOS/$(basename "$bundle" .xctest)")
    done
    [[ -f "$profdata" && ${#objects[@]} -gt 0 ]] || die "no coverage data; run ./build.sh test"

    report="$(xcrun llvm-cov report "${objects[@]}" -instr-profile="$profdata" \
        -ignore-filename-regex="$COVERAGE_IGNORE" \
        -show-region-summary=true -show-branch-summary=false -use-color=false)"
    echo "$report"

    # A measured target with executable code must show up in the coverage
    # data; otherwise its code never ran inside the test process. The report
    # strips the common path prefix, so the check reads the full paths that
    # llvm-cov export prints.
    measured="$(xcrun llvm-cov export -summary-only "${objects[@]}" -instr-profile="$profdata" \
        -ignore-filename-regex="$COVERAGE_IGNORE" | grep -o '"filename":"[^"]*"' || true)"
    for target in $MEASURED_TARGETS; do
        if grep -rqwE '(func|init)' "Sources/$target" 2>/dev/null; then
            grep -q "/Sources/$target/" <<<"$measured" || die "coverage gate failed: no coverage data for $target"
        fi
    done

    # Columns counted from the right, so paths with spaces still parse:
    # missed regions $(NF-7), missed functions $(NF-4), missed lines $(NF-1).
    misses="$(awk '$NF ~ /%$/ && ($(NF-7) != 0 || $(NF-4) != 0 || $(NF-1) != 0)' <<<"$report")"
    if [[ -n "$misses" ]]; then
        echo "build.sh: coverage gate FAILED; below 100%:" >&2
        echo "$misses" >&2
        exit 1
    fi
    echo "coverage gate passed: 100% of regions, functions and lines"
}

cmd_coverage() {
    coverage_gate
}

cmd_lint() {
    swift format lint --strict --recursive Package.swift Sources Tests
}

cmd_format() {
    swift format format --in-place --recursive Package.swift Sources Tests
}

cmd_install() {
    [[ -f "$TEMPLATE" ]] || die "missing $TEMPLATE"
    case "$BINDIR" in
        /*) ;;
        *) die "PREFIX must be an absolute path" ;;
    esac
    case "$BINDIR" in
        *[\&\<\>\|\\]*) die "PREFIX must not contain & < > | or \\" ;;
    esac

    cmd_build
    local bin
    bin="$(swift build -c release --show-bin-path)"

    agent_unload

    mkdir -p "$BINDIR" "$AGENTS_DIR"
    install -m 755 "$bin/vault" "$BINDIR/vault"
    install -m 755 "$bin/vault-agent" "$BINDIR/vault-agent"

    sed "s|@AGENT_PATH@|$BINDIR/vault-agent|" "$TEMPLATE" >"$PLIST"
    chmod 644 "$PLIST"
    plutil -lint -s "$PLIST" || die "generated $PLIST is not a valid plist"

    launchctl bootstrap "$DOMAIN" "$PLIST"
    agent_loaded || die "$LABEL did not load; check: launchctl print $DOMAIN/$LABEL"

    echo "installed $BINDIR/vault and $BINDIR/vault-agent"
    echo "loaded $LABEL from $PLIST"
}

cmd_uninstall() {
    agent_unload
    rm -f "$BINDIR/vault" "$BINDIR/vault-agent" "$PLIST"
    echo "uninstalled vault; the vault image and ~/.config/vault were left untouched"
}

cmd_clean() {
    swift package clean
}

main() {
    cd "$(dirname "$0")"

    if [[ $# -eq 0 ]]; then
        usage >&2
        exit 64
    fi

    local command="$1"
    shift

    case "$command" in
        help | -h | --help)
            usage
            return 0
            ;;
        test) ;;
        build | coverage | lint | format | install | uninstall | clean)
            if [[ $# -ne 0 ]]; then
                echo "build.sh: '$command' takes no arguments" >&2
                exit 64
            fi
            ;;
        *)
            echo "build.sh: unknown command '$command'" >&2
            usage >&2
            exit 64
            ;;
    esac

    require_macos

    case "$command" in
        build) cmd_build ;;
        test) cmd_test ${1+"$@"} ;;
        coverage) cmd_coverage ;;
        lint) cmd_lint ;;
        format) cmd_format ;;
        install) cmd_install ;;
        uninstall) cmd_uninstall ;;
        clean) cmd_clean ;;
    esac
}

main "$@"
```

`Resources/com.panjas.vault-agent.plist.in`, verbatim:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.panjas.vault-agent</string>
    <key>ProgramArguments</key>
    <array>
        <string>@AGENT_PATH@</string>
    </array>
    <key>MachServices</key>
    <dict>
        <key>com.panjas.vault-agent</key>
        <true/>
    </dict>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>LimitLoadToSessionType</key>
    <string>Aqua</string>
    <key>ExitTimeOut</key>
    <integer>30</integer>
</dict>
</plist>
```

No `ProcessType` key: the default keeps the agent from being throttled while it closes the vault before sleep. On first install macOS shows a "Background Items Added" notice; the README says so and that the item appears under System Settings → General → Login Items & Extensions.

**README.md** MUST cover: requirements; `./build.sh install` and `./build.sh uninstall`; the four commands with examples, including `cd "$(vault open)"`; the configuration file with every key; when the vault closes automatically; backing up the image (copy it while closed); resizing with `hdiutil resize -size <n>g <image>` and changing the passphrase with `hdiutil chpass <image>`, both while closed; the Script Editor notification permission; reading the log with `log stream --predicate 'subsystem == "com.panjas.vault"'`; restarting the agent with `launchctl kickstart -k gui/$(id -u)/com.panjas.vault-agent`.

## 10. Security requirements

1. The passphrase exists only in a `Passphrase` value, in the raw `secret` bytes of the `open` packet (zeroed by every holder, section 6), never in its JSON, and in the stdin pipe to `hdiutil`. It MUST NOT be put in a `String`, argv, the environment, a file, a log, a crash message or the Keychain.
2. `hdiutil` MUST NOT be called with `-agentpass`, `-keychain` or `-force`. DiskArbitration calls MUST NOT use `kDADiskUnmountOptionForce`.
3. Product code MUST NOT send signals to any process. Only `./build.sh install`, `./build.sh uninstall` and the tests control processes, through `launchctl`.
4. The agent MUST call `IOAllowPowerChange` for every `kIOMessageCanSystemSleep` and `kIOMessageSystemWillSleep` message, on every path including errors and timeouts, and MUST NOT hold up sleep longer than 20 s.
5. The CLI sets `umask(0o077)`; `init` sets the mount point to mode 700 and every attach uses `-owners on`, so file modes are enforced inside the vault.
6. All external tools are run by absolute path through `Process`, never through a shell.
7. The busy notification passes its text as an `osascript` argument, never inside the script text.
8. No network access of any kind. No dependencies beyond `swift-argument-parser`.
9. During development and tests, nothing may touch `~/Vault.sparsebundle`, `~/.config/vault/vault.conf`, or the installed `com.panjas.vault-agent` job. Only `./build.sh install`, run by the user, installs the real agent.

Known and accepted limits: XPC's internal buffers holding the `open` request cannot be wiped. Any process running as the same user can connect to the agent's Mach service. Such a process could read the mounted vault anyway, so v1 does not check peer code signatures.

## 11. Testing and the coverage gate

### 11.1 Coverage gate

The gate is the definition of done, for the product and for every feature in it.

- **Measured:** every source file of VaultKit, VaultSystem, VaultAgentCore and VaultCLICore. Nothing in these targets is excluded; there is no ignore mechanism and none may be added.
- **Run:** `./build.sh test`, one `swift test --enable-code-coverage` run over all test targets, with atomic coverage counters (`-instrprof-atomic-counter-update-all`). Swift Testing runs tests in parallel; with plain counters a lost increment of a function's entry counter makes derived regions read as never executed, so the gate would fail on covered code. Integration tests run too, but their binaries are separate processes and add nothing to the numbers.
- **Threshold:** 100% of regions, 100% of functions and 100% of lines, for every file and in total, as `xcrun llvm-cov report` reports them. 99.9% fails.
- **Exempt:** only the four files of 5.6. `build.sh` fails when an exempt directory holds any other file or a file longer than 60 lines.
- **Enforcement:** `./build.sh test` exits 1 on any miss and lists the files below 100%. A filtered run never counts.
- **Consequence:** a feature below 100% is not done, and no later step starts (section 12). The product is delivered only when the final full run prints `coverage gate passed: 100% of regions, functions and lines`. Missing the gate means the product was not delivered.

### 11.2 Designing for the gate

1. Decisions live in VaultKit and the two cores; adapters only call the system (section 5).
2. Every side effect goes through a port. A new kind of side effect means a new port, never a direct system call from VaultKit or a core.
3. Every error path must be reachable from a test. Where a call can fail only in theory (JSON encoding, the IOKit registration), the call is injected so a test can make it fail.
4. No unreachable code in measured targets: no `fatalError`, `preconditionFailure`, `assertionFailure`, `try!`, no `default:` in a switch over an own enum, and no `#if`. Build-kind decisions are parameters, such as `allowTestKeys`.
5. Every region is exercised: both outcomes of each `if`, `guard`, ternary, `??`, `&&` and `||`, every `catch`, every `case`. Code no test can reach is deleted, not worked around.
6. Time is a port. Unit tests advance a `ManualClock` and never sleep; a system test waits at most 2 s.
7. Tests are never skipped or disabled: no `.disabled`, `.enabled(if:)` or `withKnownIssue` anywhere in `Tests/`.
8. The gate is not negotiable: the threshold is never lowered, no exemption is added, and no logic moves into the exempt files. Code that seems untestable is redesigned until it is testable.

### 11.3 Test tiers

| Tier | Where | Runs against | Counts for the gate |
| --- | --- | --- | --- |
| Unit | `VaultKitTests`, `VaultAgentCoreTests`, `VaultCLICoreTests` | Fakes from `TestSupport` | Yes |
| System | `VaultSystemTests`, and the end-to-end suites in `VaultAgentCoreTests` and `VaultCLICoreTests` | Real macOS inside the test process: `hdiutil`, DiskArbitration, libproc, IOKit, ptys, throwaway images in temp directories | Yes |
| Integration | `IntegrationTests` | The built binaries under a throwaway launchd agent (11.4) | No, they run in separate processes; they exercise the exempt XPC files |

`TestSupport` provides a fake for every port: `FakeProcessRunner` (scripted results, recorded calls), `FakeDiskArbitration` (scripted results, injectable events), `FakeProcessInspector`, `FakePowerEvents` with a recording acknowledgement, `FakeEventSource`, `ManualClock`, `InMemoryFileSystem`, `FakePassphraseReader`, `RecordingLog` and `FailingJSONCoding`. It also provides `LoopbackTransport`, an `AgentTransport` that calls an `AgentRequestHandler` directly, and `ThrowawayImage`, which creates a small image with real `hdiutil` in a temp directory and always detaches and deletes it.

All tests use Swift Testing (`import Testing`, `@Test`, `@Suite`, `#expect`, `#require`); no XCTest. Suites that touch real disk images are `.serialized`. They never touch `~/Vault.sparsebundle`, `/Volumes`, the user's configuration or the installed agent. The integration tier needs a logged-in GUI session, because its agent is loaded into `gui/<uid>`.

### 11.4 Integration harness

`withHarness(config:_:)` sets up, runs the body, and always cleans up, also when the body throws or an expectation fails.

- **Binaries.** From `VAULT_BIN_DIR`. When it is unset, every integration test fails with `run integration tests with ./build.sh test`; none are skipped.
- **Directory.** A fresh `FileManager.default.temporaryDirectory/vault-test-<UUID>`.
- **Configuration.** `<tmp>/vault.conf` with `image = <tmp>/test.sparsebundle`, `mount = <tmp>/mnt`, plus the test's extra lines (e.g. `test_timeout_seconds = 2`).
- **Agent.** `<tmp>/agent.plist`, identical to the real template except: `Label` and the `MachServices` key are `com.panjas.vault-agent.test.<UUID>`, `ProgramArguments` is `$VAULT_BIN_DIR/vault-agent`, and `EnvironmentVariables` holds `VAULT_CONFIG=<tmp>/vault.conf` and `VAULT_AGENT_SERVICE=<label>`. Loaded with `launchctl bootstrap gui/<uid> <plist>`.
- **CLI.** `run(_ arguments:, stdin:)` starts `$VAULT_BIN_DIR/vault` with an environment of only `HOME`, `PATH`, `VAULT_CONFIG` and `VAULT_AGENT_SERVICE`, feeds `stdin` (passphrase lines end in `\n`), and returns exit status, stdout and stderr. Test passphrase: `test-passphrase`.
- **Waiting.** `waitUntil(timeout:_:)` polls every 250 ms.
- **Cleanup.** `launchctl bootout` of the test label and wait until `launchctl print` fails (at most 35 s). Then, if the test image is still attached, plain `hdiutil detach <whole disk>`, retried every 500 ms for 5 s because file watchers such as Spotlight or third-party tools briefly hold new volumes, and `hdiutil detach -force` as a last resort, so no test leaves an image attached. `ThrowawayImage` cleans up the same way. `-force` appears only in `Tests/`; product code never uses it (section 10). Then delete the directory.

### 11.5 VaultKit unit cases

The cases in 11.5–11.8 are the minimum. The gate decides completeness: whatever further tests 100% needs are required too.

1. Configuration: missing file gives defaults; every key parses; comments, blank lines and whitespace are handled; `~/` expands; errors carry the right line number for unknown key, duplicate key, missing `=`, empty value, relative path, `image` without `.sparsebundle`, `timeout` values `0`, `-5`, `abc`, `1.5`, `1441`. With `allowTestKeys: false` the `test_` keys are unknown; with `true` they override. An unreadable file and a non-UTF-8 file give file-level errors. `loadText` gives an empty text without a file; `updatedText` adds settings to an empty text, replaces set keys while keeping comments (also a commented-out key), blank lines and other keys, and appends to a text without a final newline.
2. `ConfigurationError.description` renders `vault.conf line <n>: <message>` and `vault.conf: <message>`.
3. `AttachedImage`: `decodeInfo` and `decodeAttach` on fixtures captured once from real `hdiutil` output (user names removed) give the right whole disk, volume disk and mount point; an attached-but-unmounted entry has `nil`s; an image without a whole disk is left out of `decodeInfo`; malformed plists and an attach plist without a whole disk give `hdiutilFailed`.
4. `HdiutilDiskImages` with `FakeProcessRunner`: the exact argument lists of 5.2, with and without `-mountpoint`; every result-mapping row; `launchFailed` → `io`; `timedOut` → `timedOut`; create and attach hand the passphrase to the runner, info uses the method without one.
5. `Detacher`: success with and without `volumeDisk`; busy on unmount and on eject, with the own PID filtered out and an unnamed PID shown as `?`; another dissent gives `diskArbitration`; a hanging arbitrator gives `timedOut` when the `ManualClock` passes the timeout.
6. `Vault`: `imageExists`; `attachedImage` with a match through a symlink, without a match, with none; `create` on an existing image; `attach` on a missing image; mount-point creation and its failure; `restrictMountPoint` success and failure.
7. `AutoClosePolicy`: idle without a session; `wait(until:)` capped at 30 s; `detach(.deadline)` at and after the deadline, including 60 s in the past; `busy` returns `true` once, then `false`; `detach(.retry)` after the retry interval; `start` after `busy` clears holders, retry and `hasNotified`.
8. `StatusFormatter`: all four line shapes; 59 s remaining shows `1 min`, 61 s shows `2 min`, 0 s shows `1 min`.
9. `Notifier`: `arguments` keeps a message containing `"` and `\` unchanged as the last argument and out of the script lines; `busyMessage` with and without holders; `post` with success, non-zero exit, launch failure and timeout, the last three logged.
10. `AgentWire`: every request and reply round-trips; version 2 gives `versionMismatch(agent: 1)`; garbage JSON gives `malformed request`; `FailingJSONCoding` makes each encode and decode path fail; `serviceName` for missing, empty and set `VAULT_AGENT_SERVICE`.
11. `Passphrase`: both initializers zero their source; `count`, `withBytes`; `matches` for equal bytes, different bytes and different lengths.

### 11.6 VaultSystem system cases

Every row of the adapter table in 5.3, as described there, plus `DiskArbitrationStatus.busy == kDAReturnBusy` and `unixBusy == unix_err(EBUSY)`.

### 11.7 VaultAgentCore cases

1. `VaultService` with fakes and a `ManualClock`: every row of the 7.3 table. Also: the notification once per session; the sleep budget (acknowledged after a fast detach, and when the budget runs out on a hanging detach); `invalidConfiguration` for each request; adoption at start for mounted, attached-but-unmounted, non-matching and no image; `secret` zeroed after `open`.
2. `AgentRequestHandler`: `nil` packet; version mismatch; each request; reply-encoding failure and double failure with `FailingJSONCoding`. The handler zeroes its own `secret` copy on every path; `Data` has value semantics, so that copy cannot be observed from a test and is checked by review.
3. `AgentRuntime` with fake sources: the start log line; a failed power registration logged; each source forwarded to the service; stop runs `service.stop()` and then `onStop(0)`; `listenFailed` logs and returns 69.
4. `AgentRuntime.live` (system tier): built with a temporary `VAULT_CONFIG`, `stopSignal: SIGUSR2` and a unique screen-lock name. `start` returns a handler that answers `.status` with `closed`; raising SIGUSR2 leads to `onStop(0)`.
5. End to end (system tier): `AgentRequestHandler` over real adapters and a `ThrowawayImage`. Covers open, status, extend, close, busy close with a held file, and auto-close with `test_timeout_seconds = 1`.

### 11.8 VaultCLICore cases

1. Parsing: no arguments prints help to stdout and returns 0; `--help` and `--version` return 0; `vault help`, `vault help <subcommand>` and `vault <subcommand> --help` print the right help to stdout and return 0; an unknown subcommand and an extra argument print to stderr and return 64.
2. Each command with fakes: every row of 8.2, 8.3 and 8.4. Includes the prompts, mismatching passphrases, `empty`, `tooLong` and `unavailable` input, the `sudo` failure warning, the interactive and non-interactive reader choice, and `setUmask(0o077)` before anything else. For `init`: the name as `-volname` and in `vault.conf`, an absolute, `~/`, relative and `..` image path, `--mount` as `-mountpoint` with its directory created, every setting written into an existing `vault.conf`, a failed write, and every usage error. For the name of `open`, `close` and `status`: a matching name, another name rejected before the agent is asked, an unset name meaning `Vault`, and an invalid configuration. For `open`: `--timeout` sent with `open`, with `extend` and with the fallback `open`, and invalid values as usage errors.
3. `AgentClient`: success, `TransportError`, timeout through the `ManualClock`, a reply with empty `json` (`malformed reply`); the secret copy zeroed.
4. `CLIContext.live`, built with a fake transport: the stdout and stderr closures write; `setUmask` takes effect and the test restores the umask; the readers are the VaultSystem types.
5. End to end (system tier): `VaultCLI.run` over `LoopbackTransport` into a real `AgentRequestHandler`, `VaultService` and adapters with a `ThrowawayImage`. Covers `init` with non-interactive stdin, `open` printing exactly the mount point, `status`, `close`.

### 11.9 Integration cases

1. `init` exits 0 and prints `created <path>`; a second `init` exits 1 and leaves the image's modification date unchanged.
2. `init` with two different passphrases exits 1 and creates no image.
3. `open` exits 0 and stdout is exactly the mount point plus `\n`; `status` reports open.
4. The mount point is owned by the test user with mode 700.
5. `close` exits 0 and the image is no longer attached; `status` prints `closed`; a second `close` exits 0.
6. `close` while the test holds a `FileHandle` on a file in the vault exits 1, stderr lists the test's own PID; the volume stays mounted. After closing the handle, `close` exits 0.
7. `test_timeout_seconds = 2`: the image is detached within 10 s of `open`.
8. `test_timeout_seconds = 2`, `test_retry_seconds = 3`, file held open: after 5 s the image is still attached and `status` contains `closing, in use by`. After releasing the file, the image is detached within 10 s.
9. A plain `hdiutil detach` by the test makes `status` print `closed` within 5 s.
10. A plain `hdiutil attach -stdinpass -mountpoint <tmp>/mnt` of the test image by the test makes `status` report open within 5 s (adoption).
11. `launchctl kickstart -k` on the test agent while open: the image is detached within 35 s, and `status` then prints `closed`.
12. `launchctl kill SIGKILL` on the test agent while open: launchd restarts it, and within 15 s `status` reports open (adoption at start).
13. A second `open` with empty stdin exits 0 and the new deadline is later than the first. The CLI prints no deadline, so the test compares the `auto-close at` timestamps the test agent logged for the open and the extend.
14. `open` with a wrong passphrase exits 1, stderr is `vault: wrong passphrase`, nothing is attached.
15. A config line `timeout = abc`: `status` exits 78 and stderr names `timeout`.
16. `VAULT_AGENT_SERVICE` set to an unregistered name: `status` exits 69. `vault frobnicate` exits 64. `vault` without arguments exits 0.
17. With a `vault.conf` holding only a comment, `vault init Keys --image <image> --mount <tmp>/mnt --timeout 7` exits 0 and leaves the comment in place, followed by `name = Keys`, `image = <image>`, `mount = <tmp>/mnt` and `timeout = 7`; `open Home` exits 1 with `no vault named Home`; after `open Keys`, `status` shows `auto-close in 7 min` and `diskutil info` names the volume `Keys`; `open --timeout 3` makes `status` show `auto-close in 3 min`.

### 11.10 Manual checks by the user

Sleep, screen lock and logout cannot be triggered safely from tests; posting a fake screen-lock notification would also close the user's real vault.

1. **Timeout:** set `timeout = 1`, `vault open`, wait 90 s: the volume is gone.
2. **Sleep:** `vault open`, Apple menu → Sleep, wake: `vault status` prints `closed`; the agent log shows `closed (sleep)` timestamped before the sleep entry in `pmset -g log`.
3. **Screen lock:** `vault open`, lock with Control-Command-Q: within 5 s the volume is gone and the log shows `closed (screenLock)`.
4. **Logout:** log out with the vault open and log back in: `vault status` prints `closed`; the log shows `closed (agentStop)`.
5. **Busy at sleep:** `vault open`, run `tail -f` on a file in the vault, sleep, wake: one notification appears and `status` shows `closing, in use by tail (…)`. Quit `tail`: the vault closes within 60 s.

## 12. Implementation order

Work in this order. A step is done only when `./build.sh build`, `./build.sh lint` and `./build.sh test` pass, the last including the coverage gate over all code written so far. No step starts before the previous one is done.

1. Scaffold: `Package.swift` with every target of section 3, `.swift-format`, `build.sh`, plist template. Both exempt directories get their two files with an empty body for now.
2. `TestSupport` skeleton; `VaultConfiguration.swift`, `ConfigurationError.swift` with 11.5 cases 1–2.
3. `Passphrase.swift`, `VaultError.swift`, `HoldingProcess.swift` with 11.5 case 11.
4. The files in `Ports/` and the matching fakes in `TestSupport`.
5. `AttachedImage.swift`, `DiskImages.swift`, `HdiutilDiskImages.swift`. Capture the `hdiutil` plist fixtures from a throwaway image under `/tmp`; 11.5 cases 3–4.
6. `DiskArbitrationStatus.swift`, `Detacher.swift`, `Vault.swift` with 11.5 cases 5–6.
7. `AutoClosePolicy.swift`, `StatusFormatter.swift`, `Notifier.swift` with 11.5 cases 7–9.
8. The files in `Wire/` with 11.5 case 10.
9. VaultSystem, one adapter at a time, each with its 11.6 cases; `ThrowawayImage` with the first adapter that needs it.
10. `VaultService` with 11.7 case 1.
11. `AgentRequestHandler`, `AgentRuntime` with 11.7 cases 2–5.
12. VaultCLICore with 11.8 cases 1–5.
13. The four exempt files exactly as in 5.6.
14. Integration harness and 11.9 cases 1–16.
15. `./build.sh install` and `./build.sh uninstall` as in section 9; verify them by hand without a real vault image present.
16. `README.md` as required in section 9.

## 13. Acceptance criteria

- [ ] `./build.sh test` passes with every test green and prints `coverage gate passed: 100% of regions, functions and lines`.
- [ ] `./build.sh build` succeeds with zero warnings, and `./build.sh lint` reports nothing.
- [ ] After `./build.sh test`, no test image is attached, no `vault-test-*` directory remains, and `launchctl list | grep vault-agent.test` prints nothing.
- [ ] `grep -rnE 'OptionForce|"-force"|agentpass|"-keychain"' Sources` prints nothing.
- [ ] `grep -rnE '@unchecked|nonisolated\(unsafe\)|fatalError|preconditionFailure|assertionFailure|try!|readpassphrase|^#if' Sources/VaultKit Sources/VaultSystem Sources/VaultAgentCore Sources/VaultCLICore` prints nothing.
- [ ] `grep -rnE '\.disabled|\.enabled\(if:|withKnownIssue' Tests` prints nothing.
- [ ] The four exempt files match section 5.6, apart from changes the SDK's XPC API forced, which add no logic.
- [ ] `./build.sh install` installs both binaries and the plist, and `launchctl print gui/$(id -u)/com.panjas.vault-agent` shows the job running.
- [ ] `./build.sh uninstall` removes the binaries, the plist and the job, and leaves the image and configuration file untouched.
- [ ] `README.md` covers every item listed in section 9.
- [ ] The user has passed manual checks 1–5 in 11.10.

The first criterion overrides all others. If the coverage gate does not pass, the product has not been delivered, whatever else passes.

## 14. Out of scope

- Shell integration (`cd` into the vault automatically, a prompt indicator).
- Syncing keys into `~/.ssh`, or importing `.p8` and `.p12` files into the Keychain.
- Touch ID or Keychain-held passphrases.
- More than one vault per user. The CLI already takes vault names (section 8.2); the likely design is one agent per vault, each with its own configuration file and Mach service.
- Extending the deadline on file activity; only `vault open` extends it.
- A menu bar app or any GUI. It would be another XPC client of the agent.
- Registering the agent through `SMAppService`, which needs an app bundle.
- Checking peer code signatures on the XPC connection.
- Resizing the image or changing its passphrase; the README documents the `hdiutil` commands.
- Notarization, code signing beyond the linker's ad-hoc signature, and distribution packages.
