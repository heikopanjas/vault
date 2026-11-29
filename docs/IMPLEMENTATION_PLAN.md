# vault — Implementation Plan

Created 2026-11-29. Source: `docs/SPECIFICATION.md` (the spec). When this plan and the spec disagree, the spec wins.

This plan breaks the 16 steps of spec section 12 into 8 phases with concrete tasks. Work strictly in order. Tick a box when its task is done, and tick a step only when its exit check passes.

## How every step ends

Each step has the same exit check, taken from spec section 12:

- [ ] `./build.sh build` succeeds with zero warnings
- [ ] `./build.sh lint` reports nothing
- [ ] `./build.sh test` passes and prints `coverage gate passed: 100% of regions, functions and lines` for all code written so far

A step that misses the gate is not done, and the next step does not start. Filtered runs (`./build.sh test --filter …`) are fine while working but never count.

Before writing Swift code, load the `swift-coding-conventions` and `swift-concurrency-pro` skills. When a step is done, commit it and continue with the next step. Agent code reviews run periodically, not after each phase or step.

## Rules that apply to every step

- **Files:** one top-level type per file, named after the type (spec section 3); nested types stay in their parent's file.
- **Layering:** VaultKit decides (Foundation only, all side effects behind ports), VaultSystem does (no branches beyond what the API's error reporting forces), the cores wire, the executables only connect XPC.
- **Forbidden in measured targets:** `#if`, `fatalError`, `preconditionFailure`, `assertionFailure`, `try!`, `@unchecked Sendable`, `nonisolated(unsafe)`, `default:` in a switch over an own enum, and unreachable code.
- **Forbidden in `Tests/`:** `.disabled`, `.enabled(if:)`, `withKnownIssue`, XCTest.
- **Passphrase:** only in `Passphrase`, the `secret` bytes and the `hdiutil` stdin pipe. Never in a `String`, argv, the environment, a log or a file.
- **Hands off:** never touch `~/Vault.sparsebundle`, `~/.config/vault/vault.conf`, `/Volumes`, or the installed `com.panjas.vault-agent` job.
- **Testability:** every error path is reachable from a test. If a call can only fail in theory, inject it.

---

## Phase 1 — Scaffold

### Step 1: Package, tooling, empty targets (spec 3, 9, 12.1) — done 2026-11-29

- [x] Rewrite `Package.swift` to spec section 3:
  - [x] `// swift-tools-version: 6.4`, `platforms: [.macOS(.v14)]`
  - [x] products: library `VaultKit`, executables `vault` and `vault-agent`
  - [x] targets `VaultKit`, `VaultSystem`, `VaultAgentCore`, `VaultCLICore`, `vault`, `vault-agent` (`path: "Sources/vault-agent"`), `TestSupport` (`path: "Tests/TestSupport"`), and test targets `VaultKitTests`, `VaultSystemTests`, `VaultAgentCoreTests`, `VaultCLICoreTests`, `IntegrationTests`, with the dependency table of section 3
  - [x] `swift-argument-parser` `from: "1.5.0"`, linked into `VaultCLICore` only
  - [x] every own target: `.treatAllWarnings(as: .error)`, `.enableUpcomingFeature("NonisolatedNonsendingByDefault")`
  - [x] VaultSystem: `.linkedFramework("DiskArbitration")`, `.linkedFramework("IOKit")`
- [x] Remove the template `Sources/vault/vault.swift` and `Tests/vaultTests/`
- [x] Create `Sources/vault/main.swift`, `Sources/vault/XPCAgentTransport.swift`, `Sources/vault-agent/main.swift` and `Sources/vault-agent/XPCAgentListener.swift`, each with an empty body
- [x] Add one placeholder source file per library and test target so SwiftPM builds. It holds no functions, so the gate does not expect coverage data yet
- [x] Keep `build.sh` unchanged (it already matches the spec exactly); `chmod +x build.sh`; check that `shellcheck -s bash build.sh` reports nothing
- [x] Create `Resources/com.panjas.vault-agent.plist.in` exactly as given in spec section 9
- [x] Update `.gitignore` if new build outputs appear (none did)
- [x] Check that `./build.sh test` runs with zero tests and empty libraries, and that the gate passes (verified in a prototype: empty test targets pass and a target without functions is skipped by the gate)
- [x] Exit check

---

## Phase 2 — VaultKit foundations

### Step 2: TestSupport skeleton and configuration (spec 4, 5.2, 11.5 cases 1–2) — done 2026-11-29

- [x] `Tests/TestSupport/InMemoryFileSystem.swift` (the configuration loader needs `FileSystem`; write `Ports/FileSystem.swift` and `Ports/FileSystemError.swift` now)
- [x] `Sources/VaultKit/VaultConfiguration.swift` and `Sources/VaultKit/ConfigurationError.swift`:
  - [x] `VaultConfiguration` with `defaults(home:)`, `fileURL(environment:home:)` (honors `VAULT_CONFIG`), `load(environment:fileSystem:allowTestKeys:)`, `parse(_:home:allowTestKeys:)`
  - [x] parsing: `key = value`, trimming, `#` comments, blank lines, `~/` expansion
  - [x] keys `image`, `mount`, `timeout` (1–1440 min), `test_timeout_seconds` and `test_retry_seconds` (1–3600 s, only with `allowTestKeys`)
  - [x] errors: unknown key, duplicate key, missing `=`, empty value, relative path, `image` without `.sparsebundle`, non-integer or out-of-range number, unreadable file, non-UTF-8 file
  - [x] `ConfigurationError` with `line: Int?`, `message`, and `description` rendered as `vault.conf line <n>: …` or `vault.conf: …`
- [x] `Tests/VaultKitTests/VaultConfigurationTests.swift` and `ConfigurationErrorTests.swift`: every case in 11.5.1 and 11.5.2, including `timeout` values `0`, `-5`, `abc`, `1.5`, `1441`
- [x] Exit check

### Step 3: Passphrase and errors (spec 5.2, 11.5 case 11) — done 2026-11-29

- [x] `Sources/VaultKit/Passphrase.swift`: `~Copyable` struct, a buffer from `UnsafeMutableRawBufferPointer.allocate`, both `init(consumingZeroing:)` initializers zeroing their source, `count`, `withBytes`, constant-time `matches`, and a `deinit` that runs `memset_s` and frees. Not `Sendable`, `Codable` or `CustomStringConvertible`
- [x] `Sources/VaultKit/VaultError.swift` and `Sources/VaultKit/HoldingProcess.swift`
- [x] Tests: both initializers zero their source; `count`; `withBytes`; `matches` for equal bytes, different bytes and different lengths
- [x] Exit check

### Step 4: Ports and fakes (spec 5.1, 11.3) — done 2026-11-29

- [x] `Sources/VaultKit/Ports/`: one file per protocol and type of 5.1 (`ProcessRunning` with its two `run` methods, without and with `passphrase: borrowing Passphrase`, `ProcessResult`, `ProcessLaunchError`, `DiskArbitrating`, `DiskOperationResult`, `DiskEvent`, `ProcessInspecting`, `PowerAcknowledging`, `PowerEvent`, `PowerEventSource`, `EventSource`, `WallClock`, `FileSystem`, `PassphraseReading`, `PassphraseInputError`, `VaultLogging`). `AgentTransport` and `TransportError` move to step 8, because the transport exchanges `AgentPacket` values from the wire protocol
- [x] `Tests/TestSupport/` fakes: `FakeProcessRunner` (scripted results, recorded calls, records the passphrase bytes it receives), `FakeDiskArbitration` (scripted results, injectable events, optional hang), `FakeProcessInspector`, `FakePowerEvents` with a recording acknowledgement, `FakeEventSource`, `ManualClock` (advance and wake sleepers, honor cancellation), `FakePassphraseReader`, `RecordingLog`
- [x] `ManualClockTests` and `ProcessResultTests` in VaultKitTests; the clock drives every later timer test, so its own behavior is tested (20 repeated runs, no flakes)
- [x] Exit check. TestSupport is not measured, but every fake must be usable from the next steps

---

## Phase 3 — VaultKit logic

### Step 5: Disk images over hdiutil (spec 5.2, 11.5 cases 3–4) — done 2026-11-29

- [x] Capture `hdiutil attach -plist` and `hdiutil info -plist` fixtures once from a throwaway image under `/tmp`, remove user names, and store them under `Tests/VaultKitTests/Fixtures/` (add them as test resources). Also make an attached-but-unmounted fixture and malformed ones
- [x] `Sources/VaultKit/AttachedImage.swift`: `AttachedImage`, `decodeInfo`, `decodeAttach` (whole disk = first system entity, volume disk = the entity with a mount point, `/dev/` stripped). Undecodable input becomes `hdiutilFailed(status: 0, message: "unreadable plist")`
- [x] `Sources/VaultKit/DiskImages.swift` (protocol) and `Sources/VaultKit/HdiutilDiskImages.swift` with the exact argument lists for create, attach (with and without `-mountpoint`) and info; 60 s timeout; result mapping (exit 0, `authentication error` gives `wrongPassphrase`, other failures give `hdiutilFailed` with the first non-empty stderr line); `launchFailed` becomes `io`, `timedOut` becomes `timedOut`
- [x] Tests: 11.5.3 and 11.5.4, including that the passphrase reaches the runner
- [x] Exit check

### Step 6: Detacher and Vault facade (spec 5.2, 11.5 cases 5–6) — done 2026-11-29

- [x] `Sources/VaultKit/DiskArbitrationStatus.swift` (`busy`) and `Sources/VaultKit/Detacher.swift`: unmount (when there is a `volumeDisk`) then eject, racing `clock.sleep(until:)` in a task group; busy gives `busy(holders)`, leaving out the own PID, naming PIDs with `?` as a fallback and sorting by PID; another dissent gives `diskArbitration`; the timeout gives `timedOut`
- [x] `Sources/VaultKit/Vault.swift`: `imageExists`, `attachedImage` (match by resolved path), `create` (an existing image gives `imageExists`), `attach` (a missing image gives `notFound`; creates `mountPoint` first), `restrictMountPoint` (mode 700), `detach`; `FileSystemError` becomes `io`
- [x] Extend `InMemoryFileSystem` with symlink resolution and injectable failures (done in step 2); add `FakeDiskImages` to TestSupport
- [x] Tests: 11.5.5 and 11.5.6, including the hanging arbitrator with `ManualClock`
- [x] Exit check

### Step 7: Policy, status texts, notifier (spec 5.2, 7.6, 8.3, 11.5 cases 7–9) — done 2026-11-29

- [x] `Sources/VaultKit/AutoClosePolicy.swift`: `start`, `nextAction` (waits capped at 30 s), `busy` (`true` once per session), `end`
- [x] `Sources/VaultKit/StatusFormatter.swift`: the four line shapes from 8.3, minutes rounded up with a minimum of 1, an em dash with spaces. Needs `VaultStatus` and `VaultSession`; write `Wire/VaultStatus.swift` and `Wire/VaultSession.swift` now
- [x] `Sources/VaultKit/Notifier.swift`: `busyMessage` (with and without holders), `arguments` (the message is passed as an argv item, never in the script text), and `post` (title `vault`, 5 s timeout, logs launch failure, timeout and non-zero exit, never throws)
- [x] Tests: 11.5.7, 11.5.8 (59 s gives `1 min`, 61 s gives `2 min`, 0 s gives `1 min`), 11.5.9 (a message with `"` and `\`)
- [x] Exit check

### Step 8: Wire protocol (spec 6, 11.5 case 10) — done 2026-11-29

- [x] `Sources/VaultKit/Wire/`, one file per type: `VaultKitInfo.version = "0.1.0"` (the single project version; bump it from here on with every code change), `AgentProtocol` (version 1, `serviceName(environment:)`), `AgentPacket`, `AgentVersionProbe`, `AgentEnvelope`, `AgentRequest`, `VaultSession`, `VaultStatus`, `AgentReply`, `AgentFailure`, `JSONCoding`, `FoundationJSONCoding` (sorted keys, dates as seconds since 1970), `AgentWire` (probe the version first, then the envelope; `malformed request` on any decode failure)
- [x] `VaultError` to `AgentFailure` mapping (`io` becomes `internalError`); decide where it lives (VaultKit, so it is measured here)
- [x] `Ports/AgentTransport.swift` and `Ports/TransportError.swift` (moved here from step 4)
- [x] `Tests/TestSupport/FailingJSONCoding`
- [x] Tests: every request and reply round-trips; version 2 gives `versionMismatch(agent: 1)`; garbage JSON; each encode and decode failure path; `serviceName` when the variable is missing, empty or set
- [x] Exit check

---

## Phase 4 — VaultSystem adapters

### Step 9: Real adapters, one at a time (spec 5.3, 11.6) — done 2026-11-29

Each adapter gets its system test exactly as in the 5.3 table, followed by a gate run. Suites that touch disk images are `.serialized`, and no system test waits longer than 2 s.

- [x] `SystemProcessRunner`: `Process` and `Pipe`; writes the passphrase plus NUL to stdin, closes stdin, enforces the timeout by terminating. Tests: `/bin/cat`, `/usr/bin/false`, a missing path, `/bin/sleep 5` with 100 ms
- [x] `Tests/TestSupport/ThrowawayImage`: creates a small image with real `hdiutil` in a temp directory, always detaches and deletes it
- [x] `SystemFileSystem`: every method on a temp directory, plus each failure
- [x] `SystemClock`: `wallDeadline` timer; tests for 50 ms, a past deadline, cancellation
- [x] `SystemProcessInspector`: `proc_listpidspath`, `proc_name`, `getpid`; tests with a held file on a throwaway volume, an unused path, `Int32.max`
- [x] `SystemDiskArbitration`: `DASession` on a private queue, unmount and eject, volume-path and disappeared callbacks bridged into one `AsyncStream`; tests for mount event, success, busy with a held file, `disk999`, unmount event yielding nothing. Also assert `DiskArbitrationStatus.busy == kDAReturnBusy`
- [x] `SystemSignalEvents`: `SIG_IGN` plus a `DispatchSource`; test with `SIGUSR2` and `raise`
- [x] `SystemScreenLockEvents`: `DistributedNotificationCenter` with an injected, test-unique name
- [x] `SystemPowerEvents`: IOKit registration, `handle(messageType:argument:)` reachable from tests, idempotent `allow()`, injected `fallbackDelay` and an injected registration function that can fail
- [x] `StreamPassphraseReader`: `read(2)` on a file descriptor; tests over a `pipe` with a line, `\r\n`, EOF without a newline, empty input, too long (more than 1023 bytes); zeroes its buffer
- [x] `TerminalPassphraseReader`: `open(O_RDWR | O_NOCTTY)`, termios echo off and restored on every path; tests over an `openpty` pair covering the prompt, echo restored, empty input, 1024 bytes, a missing path
- [x] `Terminal.swift`, `Terminal.isInteractive(fileDescriptor:)`: pty slave gives `true`, pipe gives `false`
- [x] `SystemLog`: `os.Logger(subsystem: "com.panjas.vault", category:)`, both levels called, paths and names `privacy: .public`
- [x] Exit check

---

## Phase 5 — Agent core

### Step 10: VaultService state machine (spec 7, 11.7 case 1) — done 2026-11-29

- [x] `Sources/VaultAgentCore/VaultService.swift`: an actor that owns the last valid configuration, the session (attached image, its configuration, the `AutoClosePolicy`) and the timer task
  - [x] re-reads the configuration on each request; an invalid file gives `invalidConfiguration` and changes nothing
  - [x] `handle(_:secret:)`: builds the `Passphrase` from `secret` first, then zeroes it
  - [x] every row of the 7.3 table, including "closing on busy", timeout treated as busy, other detach errors logged and treated as busy
  - [x] one notification per session; the sleep budget of 20 s with `ack.allow()` on every path
  - [x] the timer `Task` rescheduled after every transition from `policy.nextAction`
  - [x] `adoptIfMounted()` (mounted, attached-but-unmounted, non-matching, no image) and adoption on `diskMounted`
  - [x] `closed (external)` on a disappearance that the agent's own detach did not cause
  - [x] `stop()`: one detach with a 15 s limit, logged
  - [x] logging as in 7.7
- [x] Tests: every 7.3 row with fakes and `ManualClock`, plus the extra cases listed in 11.7.1
- [x] Exit check

### Step 11: Request handler and runtime (spec 5.4, 6, 7.1, 11.7 cases 2–5) — done 2026-11-29

- [x] `Sources/VaultAgentCore/AgentRequestHandler.swift`: a `nil` packet gives `malformed request`; version mismatch; dispatch; reply-encoding fallback, and an empty `json` when that also fails; zeroes its own `secret` copy
- [x] `Sources/VaultAgentCore/AgentRuntime.swift`: `Sources`, `start(onStop:)` (start log line, adoption, one task per source, stop calls `service.stop()` then `onStop(0)`), `listenFailed` (logs, returns 69), `live(environment:allowTestKeys:stopSignal:screenLockName:)`
- [x] Tests: 11.7.2 and 11.7.3 with fakes; 11.7.4 `live` with a temporary `VAULT_CONFIG`, `SIGUSR2` and a unique screen-lock name; 11.7.5 end to end over real adapters with a `ThrowawayImage` (open, status, extend, close, busy close, auto-close with `test_timeout_seconds = 1`)
- [x] Exit check

---

## Phase 6 — CLI core

### Step 12: VaultCLICore (spec 5.5, 8, 11.8) — done 2026-11-29

- [x] `CLIContext.swift`: the context struct and `live(transport:allowTestKeys:)`, which uses the VaultSystem readers, `Terminal.isInteractive`, real stdout and stderr, and `umask`
- [x] `AgentClient.swift`: two `send` methods, without and with `passphrase: borrowing Passphrase`; races the exchange against `clock.sleep` (60 s), zeroes its secret copy, and treats an empty `json` reply as `malformed reply`
- [x] `VaultCLI.swift`, `VaultCommand.swift` (abstract, version, four subcommands), `VaultSubcommand.swift`: `parseAsRoot`, help to stdout with exit 0, errors to stderr with ArgumentParser's exit codes (usage gives 64), no arguments prints help. Map `AgentFailure` and transport errors to the messages and exit codes of 8.4
- [x] `InitCommand.swift`: the 7 steps of 8.2, local through VaultKit, including the `sudo -n` choice and the Spotlight warning
- [x] `OpenCommand.swift`: status, then extend or prompt and open; retries with a prompt on `notOpen`; prints only the mount point to stdout
- [x] `CloseCommand.swift`, `StatusCommand.swift`
- [x] Every `execute` calls `setUmask(0o077)` first
- [x] Tests: 11.8.1 to 11.8.5, including the end-to-end run over `LoopbackTransport` (add it to TestSupport) with a `ThrowawayImage`
- [x] Exit check

---

## Phase 7 — Executables and integration

### Step 13: Exempt executables (spec 5.6) — done 2026-11-29

- [x] Write the four files exactly as given in 5.6
- [x] `XPCAgentListener.swift` uses `@preconcurrency import XPC`, as the spec now lists it (verified to compile against the macOS 26.2 SDK)
- [x] If the installed SDK forces any further change, make the smallest change possible, add no logic, and note it in `UPDATES.md` (none needed; only `swift format` line breaks, copied back into the spec)
- [x] Each file is at most 60 lines; `build.sh` checks this
- [x] Exit check

### Step 14: Integration harness and cases (spec 11.4, 11.9) — done 2026-11-29

- [x] `Tests/IntegrationTests/Harness.swift`: `withHarness(config:_:)` with a temp directory, `vault.conf`, a test plist with a unique label, `launchctl bootstrap`, `run(_:stdin:)` with a minimal environment, `waitUntil(timeout:_:)` polling every 250 ms, and cleanup on every path (bootout and wait, `hdiutil detach`, delete the directory). Fails without `VAULT_BIN_DIR`
- [x] Integration cases 1 to 16 from 11.9
- [x] Check that after a full run no test image is attached, no `vault-test-*` directory remains, and `launchctl list | grep vault-agent.test` prints nothing
- [x] Exit check (needs a logged-in GUI session)

---

## Phase 8 — Installation, documentation, acceptance

### Step 15: Install and uninstall (spec 9) — done 2026-11-29, verified by the user

- [x] With no real vault image present, the user runs `./build.sh install`: the binaries are in `~/.local/bin`, the plist is in `~/Library/LaunchAgents`, and `launchctl print gui/$(id -u)/com.panjas.vault-agent` shows the job running
- [x] The user runs `./build.sh uninstall`: binaries, plist and job are gone; the image and configuration file are untouched
- [x] Only the user runs these commands; the agent does not

### Step 16: README (spec 9) — done 2026-11-29

Written once the MVP is done (phases 1 to 7 complete: agent and CLI working, integration tests and the coverage gate passing). No README or stub exists before that.

- [x] `README.md` covers every item in spec section 9: requirements; install and uninstall; the four commands with examples, including `cd "$(vault open)"`; every config key; when the vault closes automatically; backups (copy the image while closed); `hdiutil resize` and `hdiutil chpass` while closed; the Script Editor notification permission; the "Background Items Added" notice and Login Items location; `log stream --predicate 'subsystem == "com.panjas.vault"'`; `launchctl kickstart -k gui/$(id -u)/com.panjas.vault-agent`
- [x] Add a License section pointing to `LICENSE` (MIT)
- [x] Exit check

### Acceptance (spec 13)

- [x] `./build.sh test`: all green and `coverage gate passed: 100% of regions, functions and lines`
- [x] `./build.sh build` has zero warnings; `./build.sh lint` reports nothing
- [x] No leftover test images, `vault-test-*` directories or test agents
- [x] `grep -rnE 'OptionForce|"-force"|agentpass|"-keychain"' Sources` prints nothing
- [x] `grep -rnE '@unchecked|nonisolated\(unsafe\)|fatalError|preconditionFailure|assertionFailure|try!|readpassphrase|^#if' Sources/VaultKit Sources/VaultSystem Sources/VaultAgentCore Sources/VaultCLICore` prints nothing
- [x] `grep -rnE '\.disabled|\.enabled\(if:|withKnownIssue' Tests` prints nothing
- [x] The exempt files match 5.6, apart from SDK-forced changes (the listings now include the run-loop port fix)
- [x] Install and uninstall verified (step 15)
- [x] The README is complete (step 16)
- [ ] The user passes manual checks 1 to 5 from 11.10 (timeout, sleep, screen lock, logout, busy at sleep)

---

## Known risks

| Risk | Where | Mitigation |
| --- | --- | --- |
| Racing task groups (Detacher, AgentClient) leave regions uncovered | Steps 6, 12 | Drive both outcomes with `ManualClock` and a hanging fake |
| A DiskArbitration call that ignores cancellation keeps the Detacher waiting after its timeout, because a task group awaits every child | Step 9 | `SystemDiskArbitration.unmount` and `eject` resume their continuation when the calling task is cancelled (`withTaskCancellationHandler`), so the timeout in `Detacher` really ends the wait |
| DiskArbitration and IOKit callbacks are hard to cover | Step 9 | Keep callbacks as one-line forwards into testable internal methods, as 5.3 describes |
| The Swift XPC API differs from the 5.6 listing in a later SDK | Step 13 | Make only API-forced changes, add no logic, log them in `UPDATES.md` |
| Other `~Copyable` limits around `Passphrase` (closures, task groups, actor calls) | Steps 3–12 | Keep every passphrase path synchronous or `borrowing`; never wrap it in an optional or a `Sendable` box |
| Integration tests need a GUI session and are slow | Step 14 | Run them from a logged-in Terminal; keep timeouts as given in 11.9 |
