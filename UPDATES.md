# Recent Updates & Decisions

This file is the append-only log of project decisions and notable changes, maintained by coding agents following the `recent-updates` skill. Everything below the marker line is user-owned history: slopctl never overwrites it during init or merge.

<!-- {changelog} -->

### 2026-11-29 (v0.17.0, vault names in the cli 20:25)

- vault init now takes the vault's name as its required positional argument and the image path as a required --image option; --name is gone, the name is the volume name
- init writes name and image into vault.conf every time, mount and timeout when given; vault.conf has a new key name, default Vault, checked by VaultConfiguration.nameProblem (not empty, no / or :, no line break)
- open, close and status take an optional vault name; without it they mean the configured vault, with another name they exit 1 with no vault named before the agent is asked; the agent and the protocol are unchanged
- rationale: user decision to keep one vault but shape the CLI for several; the user chose an optional name for open, close and status, the name as volume name, and a name on status too
- version bump: 0.16.0 to 0.17.0 (MINOR - CLI change before 1.0; init's arguments are incompatible with 0.16)

### 2026-11-29 (v0.16.0, init mount option 20:11)

- vault init takes --mount, the mount point; init attaches the new image there, creating the directory, and writes mount into vault.conf together with image and timeout
- the path rules match IMAGE: ~/ is the home directory, a relative path starts at the working directory; an empty --mount or one with a line break is a usage error
- the settings to write are collected where each path is resolved, so no unreachable fallback is left for the coverage gate
- integration case 17 now starts from a config with only a comment and checks that init writes image, mount and timeout
- rationale: user request
- version bump: 0.15.0 to 0.16.0 (MINOR - new option)

### 2026-11-29 (v0.15.0, init image path, name and timeout; open timeout 20:06)

- vault init takes the image path as an optional positional argument, a --name option for the volume name (default Vault, passed to hdiutil -volname) and a --timeout option in minutes; a relative path starts at the working directory
- init now writes the given image path and timeout into vault.conf: it replaces the line that sets a key, appends a missing one and keeps comments and every other line; the spec rule that vault never writes the file became that only init writes it
- vault open takes --timeout, which replaces the configured timeout for that one session; open and extend requests carry an optional timeout, so the agent protocol version is now 2, and a mismatched CLI and agent report run ./build.sh install
- new APIs: FileSystem.writeFile, VaultConfiguration.loadText, updatedText and the public timeout range, Vault.defaultVolumeName, CLIContext.currentDirectory, AgentRequest.timeoutMinutes
- usage errors exit 64: IMAGE without .sparsebundle or with a line break, an empty --name or one with / or :, a timeout outside 1 to 1440
- new unit, system and integration tests, including integration case 17 for init and open --timeout against the real binaries
- rationale: user request; the user chose that init writes vault.conf and that --timeout exists on both commands
- version bump: 0.14.2 to 0.15.0 (MINOR - new features; the protocol change needs both binaries from the same install)

### 2026-11-29 (v0.14.2, subcommand help fix 18:57)

- fixed: vault help init, vault init --help and the other subcommand help requests printed the root help; parseAsRoot returns ArgumentParser's built-in help command for them, which VaultCLI treated like the root command
- VaultCLI now calls run() on any parse result that is not a vault subcommand and reports what it throws like a parse error; the root command's run() is empty, so vault without arguments still prints the overview
- six new parsing tests; spec 5.5, 11.8 case 1 and the README describe subcommand help
- found by the user while using the CLI
- version bump: 0.14.1 to 0.14.2 (PATCH - bug fix)

### 2026-11-29 (v0.14.1, acceptance checks 18:51)

- ran the automated acceptance criteria of spec 13 fresh: full test run with the gate at 100%, release build without warnings, clean lint, no leftover images, directories or test agents, all three forbidden-pattern greps empty, and the four exempt files identical to the spec listings
- remaining before 1.0.0: the user's manual checks 1 to 5 of spec 11.10
- rationale: close the acceptance checklist in the plan
- version bump: none, no code changed

### 2026-11-29 (v0.14.1, step 16 readme 18:49)

- wrote README.md with every item of spec section 9: requirements, install and uninstall with PREFIX, the four commands with examples including cd "$(vault open)", exit codes, every configuration key, when the vault closes on its own, backup, resize and passphrase change, the Script Editor notification permission, the Background Items notice, the log and restarting the agent, plus development notes and the MIT license
- rationale: plan step 16, written after the MVP as the user asked
- version bump: none, documentation only

### 2026-11-29 (v0.14.1, step 15 install verified 18:48)

- the user ran ./build.sh install and ./build.sh uninstall by hand without a real vault image; afterwards no binaries, plist or job remain
- rationale: plan step 15, which only the user runs
- version bump: none, no code changed

### 2026-11-29 (v0.14.1, test stability fixes 18:17)

- commit f721d2e was made although its test run had failed: the command chain read the exit status of a pipe instead of ./build.sh test; AGENTS.md now forbids that
- integration case 13 compared the wrong two log lines when the agent had also adopted the brief mount of init; it now compares the last opened and the last extended deadline
- the DiskArbitration system test demanded exactly one mount event, but under load DiskArbitration may report a new volume path twice; it now checks only that the unmount adds no mount event, which is what the spec requires
- a throwaway image stayed attached because a third-party file watcher (Hazel) held the new volume; ThrowawayImage and the integration harness now retry the plain detach for 5 s and use -force only as a last resort, in Tests only; spec 11.4 says so
- three and then two full runs pass the gate with no images, temp directories or test agents left
- rationale: the exit check must be trustworthy before the MVP is declared done
- version bump: 0.14.0 to 0.14.1 (PATCH - test fixes only)

### 2026-11-29 (v0.14.0, step 14 integration, mvp 18:01)

- added the integration harness and the 16 cases of spec 11.9: a throwaway launchd agent per test with a unique label and Mach service, the CLI run with only HOME, PATH, VAULT_CONFIG and VAULT_AGENT_SERVICE, and cleanup on every path
- found by the integration tests: the agent exited with status 0 right after start, because RunLoop.main.run returns at once without an input source; vault-agent main.swift now adds an NSMachPort first, and the spec listing and 5.6 say so
- case 13 compares the deadlines the agent logged for open and extend, since the CLI prints none
- reworded a doc comment so the acceptance grep for the libc passphrase function prints nothing
- full ./build.sh test: 292 tests in five bundles pass, the gate reports 100%, no images, temp directories or test agents are left; release build, lint and shellcheck clean
- rationale: plan step 14, end of phase 7; the MVP is complete
- version bump: 0.13.0 to 0.14.0 (MINOR - the product works end to end)

### 2026-11-29 (v0.13.0, step 13 xpc executables 17:51)

- wrote the four exempt files of spec 5.6: vault-agent main and XPCAgentListener, vault main and XPCAgentTransport; they compile against the macOS 26.2 SDK with no change beyond the agreed preconcurrency import
- swift format added line breaks before catch and adjusted one comment's spacing; the spec listings were updated to the formatted files, so code and spec stay identical, no logic changed
- smoke test of the release binaries: version, help, usage error 64, unreachable agent 69, and vault-agent started outside launchd exits 69 through listenFailed
- rationale: plan step 13
- version bump: 0.12.0 to 0.13.0 (MINOR - the two executables now work)

### 2026-11-29 (v0.12.0, step 12 cli core 17:49)

- added VaultCLICore: CLIContext with live, AgentClient, VaultCLI over ArgumentParser without exit, VaultCommand, VaultSubcommand, CLIReport with every message of spec 8.4, and the init, open, close and status commands
- CLIContext gained a disk arbitrator and a process inspector, since init detaches through Vault.detach; recorded in spec 5.5
- generalized the DiskArbitration completion into a public FirstResult in VaultSystem, now used by the DiskArbitration session and by AgentClient, so neither waits for a call that cannot be cancelled
- the DiskArbitration operation starts inside its cancellation handler again, after the refactor briefly made the cancelled result race a fast callback
- added FakeAgentTransport and LoopbackTransport to TestSupport and an onRun hook to FakeProcessRunner
- 43 new tests cover spec 11.8 cases 1 to 5, including init, open, status and close end to end over LoopbackTransport on a real image
- all four libraries at 100% coverage, three repeated full runs pass the gate
- rationale: plan step 12, end of phase 6
- version bump: 0.11.0 to 0.12.0 (MINOR - new public CLI API)

### 2026-11-29 (v0.11.0, step 11 handler and runtime 17:40)

- added AgentRequestHandler: decode, service, encode, with the reply-encoding fallbacks of spec 6 and its own secret copy zeroed on every path
- added AgentRuntime with Sources, live over the real adapters, start and listenFailed; a failed IOKit power registration is passed in as powerRegistered and logged at start, so the branch is reachable from a test
- end-to-end tests run the handler over the real adapters and a throwaway image: open, status, extend, close, busy close with a held file, wrong passphrase and auto-close after test_timeout_seconds = 1
- the live tests use SIGUSR1 and SIGUSR2 and unique screen-lock names, so the test process keeps its SIGTERM and the real agent never sees them
- the spec notes that the handler's zeroed secret copy cannot be observed by a test
- VaultAgentCore at 100% coverage, eight repeated runs without failures or hangs
- rationale: plan step 11, end of phase 5
- version bump: 0.10.0 to 0.11.0 (MINOR - new public handler and runtime API)

### 2026-11-29 (v0.10.0, step 10 vault service 17:36)

- added the VaultService actor and ServiceEvent: every row of the spec 7.3 state machine, adoption, the sleep budget, one notification per session and logging as in 7.7
- every operation runs through one serial chain of tasks inside the actor, so actor reentrancy cannot interleave two vault operations; recorded in spec 5.4
- the timer wakes at retryAt or the deadline, at most 30 s ahead, and the policy decides when it fires, which keeps every region reachable
- VaultKit: AutoClosePolicy.start returns the deadline, maximumWait, Date.adding and HoldingProcess.listing are public, and Data.zeroBytes wipes secrets
- 46 tests cover spec 11.7 case 1; a flaky hang in one test was traced with process samples to a fake whose behavior was switched after a queued operation could already use it, now fixed and recorded as a testing rule in AGENTS.md
- 20 repeated runs without failures; VaultAgentCore at 100% coverage
- rationale: plan step 10
- version bump: 0.9.0 to 0.10.0 (MINOR - new public VaultService API)

### 2026-11-29 (v0.9.0, step 9 power events 17:06)

- added SystemPowerEvents with PowerChangeAcknowledgement: can-sleep is allowed at once, will-sleep is delivered with an acknowledgement that allows the sleep only once, and a fallback allows it on its own after 20 s
- the IOKit message constants are computed from iokit_common_msg, since the macros are not imported; the registration is injected so a test can make it fail, and isRegistered reports it
- the spec layout lists the five internal VaultSystem helpers added in step 9
- all twelve adapters of spec 5.3 done; VaultKit and VaultSystem at 100% coverage, the gate passes on repeated runs
- rationale: plan step 9, end of phase 4
- version bump: 0.8.0 to 0.9.0 (MINOR - new public VaultSystem adapters)

### 2026-11-29 (v0.8.0, step 9 disk arbitration and gate fix 17:05)

- added SystemDiskArbitration: an internal actor owns the session, which is not Sendable; the C callbacks reach Swift through retained context objects, and each unmount or eject completes exactly once, from the callback or from cancellation of the caller
- found with the system tests: an unmount refused because a file is held reports unix_err(EBUSY), 0xC010, not kDAReturnBusy; DiskArbitrationStatus now has unixBusy and isBusy, the Detacher treats both as busy, and the spec says so
- the disk lookup is injected, since DADiskCreateFromBSDName returns nil only in theory (no name made it fail)
- fixed a flaky coverage gate: coverage counters are not atomic, parallel tests lost increments of a function entry counter, and a derived region read as never executed; build.sh test now builds with -instrprof-atomic-counter-update-all, script and spec copy kept identical
- three repeated full runs pass the gate without leftovers
- rationale: plan step 9
- version bump: none yet, step 9 bumps once when all adapters are done

### 2026-11-29 (v0.8.0, step 9 first adapters 16:57)

- added the VaultSystem adapters SystemProcessRunner, SystemFileSystem, SystemClock, SystemProcessInspector, SystemSignalEvents, SystemScreenLockEvents, StreamPassphraseReader, TerminalPassphraseReader, Terminal and SystemLog, each with system tests against real macOS
- the process runner writes the passphrase straight from its buffer into the stdin pipe, disables SIGPIPE on that pipe, and drains stdout and stderr in the background
- both passphrase readers share one internal line reader, so the length, empty and carriage return rules and the buffer zeroing live in one place
- SystemClock always activates its dispatch timer before releasing it: releasing a never-activated source crashes, which a sleep cancelled before it started did in the parallel test run
- added ThrowawayImage and EventRecorder to TestSupport; the recorder reads a stream once in the background, since cancelling an AsyncStream iteration ends the stream
- VaultSystem at 100% coverage, five repeated runs without flakes or leftovers
- rationale: plan step 9, checkpoint before the DiskArbitration and IOKit power adapters
- version bump: none yet, step 9 bumps once when all adapters are done

### 2026-11-29 (v0.8.0, step 8 wire protocol 16:27)

- added the wire protocol in Sources/VaultKit/Wire, one file per type: VaultKitInfo, AgentProtocol, AgentPacket, AgentVersionProbe, AgentEnvelope, AgentRequest, AgentReply, AgentFailure with the VaultError mapping, JSONCoding, FoundationJSONCoding and AgentWire
- added the AgentTransport port and TransportError, moved here from step 4
- VaultKitInfo.version now holds the project version, 0.8.0
- added FailingJSONCoding to TestSupport; it fails a chosen number of encodes or decodes
- moved four guard statements that had code before them into if statements, as the coding conventions require guards to come first
- new tests cover spec 11.5 case 10; VaultKit is complete at 100% coverage
- rationale: plan step 8, end of phase 3
- version bump: 0.7.0 to 0.8.0 (MINOR - new public wire protocol API)

### 2026-11-29 (v0.7.0, step 7 policy, status and notifier 16:25)

- added AutoClosePolicy with waits capped at 30 s and one notification per session
- added StatusFormatter for the four status lines and Notifier, which passes the message to osascript as an argv item and logs every failure
- added VaultSession and VaultStatus to Sources/VaultKit/Wire ahead of step 8, as the status line needs them
- the holder listing Terminal (812), ssh (901) lives in one internal helper on HoldingProcess, shared by the status line and the notification
- new tests cover spec 11.5 cases 7 to 9; VaultKit stays at 100% coverage
- rationale: plan step 7
- version bump: 0.6.0 to 0.7.0 (MINOR - new public API AutoClosePolicy, StatusFormatter, Notifier, VaultSession, VaultStatus)

### 2026-11-29 (v0.6.0, step 6 detacher and vault 16:23)

- added Detacher: unmount then eject raced against a WallClock deadline in a task group, busy mapped to the holding processes without the own PID, sorted, unnamed shown as a question mark
- added the Vault facade with symlink-aware image matching, mount point creation and mode 700
- added DiskArbitrationStatus.busy, an internal Date plus Duration helper, and FakeDiskImages in TestSupport
- spec and plan now require SystemDiskArbitration to return when its task is cancelled, since a task group waits for every child and the timeout would otherwise not end the wait
- 24 new tests cover spec 11.5 cases 5 and 6, 20 repeated runs without flakes; VaultKit stays at 100% coverage
- rationale: plan step 6
- version bump: 0.5.0 to 0.6.0 (MINOR - new public API Detacher, Vault, DiskArbitrationStatus)

### 2026-11-29 (v0.5.0, step 5 disk images 16:20)

- added AttachedImage, the DiskImages protocol and HdiutilDiskImages with the exact hdiutil argument lists and result mapping
- captured attach and info plists from a throwaway image as test fixtures, with user paths removed
- spec fixes from the real output: the whole disk is the lowest-numbered disk without a slice suffix, not the first system entity, since attach lists a slice first and every encrypted APFS image has a second whole disk for its container; decodeAttach takes the image path, which the attach plist does not contain; images still attaching are left out of decodeInfo; an empty stderr gives the message exited with status n
- 21 new tests cover spec 11.5 cases 3 and 4; VaultKit stays at 100% coverage
- rationale: plan step 5
- version bump: 0.4.0 to 0.5.0 (MINOR - new public API AttachedImage, DiskImages, HdiutilDiskImages)

### 2026-11-29 (v0.4.0, step 4 ports and fakes 16:16)

- added every port of spec 5.1 to Sources/VaultKit/Ports, one file per type, with ProcessRunning split into a method without and one with a passphrase
- AgentTransport and TransportError move to step 8, since the transport exchanges AgentPacket values from the wire protocol
- added the TestSupport fakes: FakeProcessRunner, FakeDiskArbitration with a cancellable hang, FakeProcessInspector, FakePowerEvents, RecordingPowerAcknowledgement, FakeEventSource, ManualClock, FakePassphraseReader and RecordingLog
- ManualClock has its own tests, since every later timer test depends on it
- rationale: plan step 4
- version bump: 0.3.0 to 0.4.0 (MINOR - new public port protocols)

### 2026-11-29 (v0.3.0, step 3 passphrase and errors 16:13)

- added Passphrase: noncopyable, copies into a private buffer and zeroes its source, constant-time matches, wiped with memset_s on deinit
- added VaultError and HoldingProcess
- 10 new tests cover spec 11.5 case 11 plus the HoldingProcess JSON round trip; VaultKit stays at 100% coverage
- rationale: plan step 3
- version bump: 0.2.0 to 0.3.0 (MINOR - new public API Passphrase, VaultError, HoldingProcess)

### 2026-11-29 (v0.2.0, automatic commits 16:12)

- agents now commit each completed step and other finished changes without asking, and continue with the next step; pushing still needs a request
- rationale: user decision; replaces the earlier rule to never commit automatically
- version bump: none, documentation only

### 2026-11-29 (v0.2.0, step 2 configuration 16:10)

- added VaultConfiguration and ConfigurationError in VaultKit, the FileSystem port with FileSystemError, and InMemoryFileSystem in TestSupport
- 19 tests cover spec 11.5 cases 1 and 2, with 100% coverage of VaultKit
- the configuration error messages and the empty VAULT_CONFIG rule are now written into spec section 4, so the spec stays binding
- fixed the build.sh coverage gate: llvm-cov report strips the common path prefix, so with only VaultKit measured the target check never matched; it now reads the full paths from llvm-cov export. script and spec copy kept identical, the 100% threshold is unchanged
- rationale: plan step 2; the gate fix was needed for any step where a single target holds all measured code
- version bump: 0.1.1 to 0.2.0 (MINOR - new public API VaultConfiguration and ConfigurationError)

### 2026-11-29 (v0.1.1, line length 187 16:04)

- swift format lineLength set to 187 in .swift-format, the spec and AGENTS.md
- rationale: user decision; matches the 187 character limit in the swift-coding-conventions skill, so the formatter and the conventions agree
- version bump: none, configuration only

### 2026-11-29 (v0.1.1, one type per file 16:01)

- one top-level type per swift file, named after the type, now applies to every target; nested types stay with their parent
- spec section 3 layout rewritten to match: Configuration.swift becomes VaultConfiguration.swift plus ConfigurationError.swift, the ports move to Sources/VaultKit/Ports and the wire protocol to Sources/VaultKit/Wire with one file per type, and HoldingProcess, DiskImages, DiskArbitrationStatus, ServiceEvent, VaultCommand, VaultSubcommand and Terminal get their own files
- spec section 12, the plan and AGENTS.md now use the new file names; the step 1 placeholders were renamed to match
- rationale: user decision; the swift-coding-conventions rule wins over the grouped files the spec had
- version bump: none, documentation and file names only

### 2026-11-29 (v0.1.1, step 1 scaffold 15:59)

- Package.swift now has every target, product and dependency of spec section 3, with warnings as errors and NonisolatedNonsendingByDefault on all own targets
- added the four exempt XPC files with empty bodies, one placeholder file per library and test target, and the launch agent plist template
- removed the swift package template sources; build.sh is now executable
- each placeholder is named after the first binding file of its target, so later steps fill it in rather than delete it
- rationale: plan step 1; build, lint and test with the coverage gate all pass on the empty scaffold
- version bump: 0.1.0 to 0.1.1 (PATCH - build structure only, no features or API)

### 2026-11-29 (v0.1.0, pre-coding spec fixes 15:56)

- build.sh coverage gate now passes every test bundle to llvm-cov as an object; swift 6.4 builds one bundle per test target, so the old single vaultPackageTests bundle no longer exists. script and spec copy kept identical
- ProcessRunning.run and AgentClient.send split into a method without and one with a borrowing Passphrase; converting a noncopyable Passphrase to an optional consumes it, so the old signatures could not be called
- XPCAgentListener uses @preconcurrency import XPC, since XPCReceivedMessage is not Sendable in the SDK
- TestSupport depends on VaultSystem directly, as ThrowawayImage uses the real process runner
- VaultKitInfo.version is the single project version, starting at 0.1.0 and set to 1.0.0 at acceptance
- implementation plan aligned: steps 1, 4, 8, 12 and 13 and the risks table reflect these fixes
- rationale: each issue was confirmed by a throwaway prototype under swift 6.4.2 and the macOS 26.2 SDK before coding starts
- version bump: none, documentation and build script only

### 2026-11-29 (v0.1.0, copyright without year 15:47)

- removed the year from the copyright notice in LICENSE
- copyright notices never carry a year, recorded in AGENTS.md
- rationale: user decision; the year has no legal effect
- version bump: none, documentation only

### 2026-11-29 (v0.1.0, readme after mvp 15:47)

- the README is written after the MVP (phases 1 to 7 of the plan), in step 16
- removed the README stub from plan step 1 and spec section 12 step 1
- rationale: user decision; document the product once it works end to end
- version bump: none, documentation only

### 2026-11-29 (v0.1.0, default branch develop 15:45)

- the default and working branch is now develop; main still exists
- rationale: user decision; recorded in the AGENTS.md commit protocol so commits land on the right branch
- version bump: none, documentation only

### 2026-11-29 (v0.1.0, toolchain 6.4, line length 167, review cadence 15:42)

- swift-tools-version and toolchain set to 6.4 in the spec, AGENTS.md, the plan and the build.sh error message (script and spec copy kept identical)
- swift format lineLength set to 167 in .swift-format, the spec and AGENTS.md
- removed the per-phase and final code reviews from the implementation plan; reviews stay periodic
- rationale: user decision; 6.4 matches the installed toolchain
- version bump: none, documentation and configuration only

### 2026-11-29 (v0.1.0, implementation plan 15:38)

- added docs/IMPLEMENTATION_PLAN.md: 8 phases covering the 16 steps of spec section 12, with tasks, exit checks, review points and known risks
- AGENTS.md now points to the plan for tracking progress
- rationale: lets the work move one gated step at a time with a clear, checkable definition of done
- version bump: none, documentation only

### 2026-11-29 (v0.1.0, license, code review and coding skills 15:34)

- licensed the project under MIT and added a LICENSE file
- code review is done periodically by other agents rather than on every change
- swift-coding-conventions and swift-concurrency-pro are both loaded before writing Swift code
- rationale: the user chose the license and review process left open from the spec; concurrency rules matter because the project uses strict Swift 6 concurrency
- version bump: none, documentation only

### 2026-11-29 (v0.1.0, fill agents.md from specification 15:31)

- filled the mission, technology stack, development guidelines, security, testing and documentation placeholders in AGENTS.md from docs/SPECIFICATION.md
- recorded build.sh as the only entry point for build, test, lint and install
- left license and code review process marked as not yet decided, since the spec does not define them
- rationale: give every session the spec's binding rules (layering, coverage gate, passphrase handling) without rereading the full spec
- version bump: none, documentation only

### 2025-10-05 (v0.1.0, initial setup)

- initial AGENTS.md setup
- established core coding standards and conventions
- defined repository structure and governance principles
