# Project Instructions for AI Coding Agents

**Last updated:** 2026-11-29 20:11 CET

<!-- {preamble} -->

# ⚠️ Before You Start

Run `/init-session` at the beginning of each new session, OR read this entire file before proceeding.

**DO NOT** make code changes or commits until you have done one of the above.

<!-- {mission} -->

## Mission Statement

vault keeps certificates and private keys in an encrypted APFS sparse bundle (`~/Vault.sparsebundle` by default) that is mounted only while in use. A launchd login agent (`vault-agent`) owns the mounted vault and closes it after a timeout, before the Mac sleeps, when the screen locks, and when the agent stops. The `vault` CLI talks to the agent over XPC and offers four commands: `init`, `open`, `close`, `status`. The passphrase lives in the user's password manager, is typed at each open, and is never stored.

The binding specification is `docs/SPECIFICATION.md`. It defines the public API, file names, wire protocol, error texts, exit codes and `build.sh` verbatim. When this file and the spec disagree, the spec wins; ask before deviating from it.

Components:

- **VaultKit** (library, measured): all decisions, Foundation only, every side effect behind a port protocol
- **VaultSystem** (library, measured): thin adapters implementing the ports against macOS APIs, no decisions
- **VaultAgentCore** (library, measured): the `VaultService` actor, request handling, agent startup and event wiring
- **VaultCLICore** (library, measured): argument parsing, the four commands, passphrase input, output and exit codes
- **vault-agent**, **vault** (executables, exempt): `main.swift` plus one XPC adapter each, no logic

## Technology Stack

- **Language:** Swift 6.4 (`// swift-tools-version: 6.4`), Swift 6 language mode with complete strict concurrency checking
- **Platform:** macOS 14 or later, Apple Silicon and Intel
- **Frameworks:** Foundation, DiskArbitration, IOKit, os, Darwin (VaultSystem only), XPC (executables only)
- **Dependencies:** `swift-argument-parser` from `1.5.0` up to the next major, linked into `VaultCLICore` only; no other packages
- **Build:** SwiftPM driven through `./build.sh`; no Xcode project, no Makefile
- **Formatting:** `swift format` with `.swift-format` (line length 187, 4-space indentation)
- **Version Control:** Git
- **Package Manager:** Swift Package Manager
- **License:** MIT (see `LICENSE`). Copyright notices never carry a year: `Copyright (c) Heiko Panjas`

## Session Protocol

When starting a new session, read this entire file and confirm you have
understood the project instructions before proceeding. Summarize the project
purpose and key conventions briefly. Do not make changes until you have
confirmed your understanding.

<!-- {principles} -->

## Primary Instructions

- Avoid making assumptions. If you need additional context to accurately answer the user, ask the user for the missing information. Be specific about which context you need.
- Always provide the name of the file in your response so the user knows where the code goes.
- Always break code up into modules and components so that it can be easily reused across the project.
- All code you write MUST be fully optimized. ‘Fully optimized’ includes maximizing algorithmic big-O efficiency for memory and runtime, following proper style conventions for the code, language (e.g. maximizing code reuse (DRY)), and no extra code beyond what is absolutely necessary to solve the problem the user provides (i.e. no technical debt). If the code is not fully optimized, you will be fined $100.

### Working Together

This file (`AGENTS.md`) is the primary instructions file for AI coding assistants working on this project. Agent-specific instruction files (such as `CLAUDE.md`, `.github/copilot-instructions.md`, `.cursorrules`) reference this document, maintaining a single source of truth.

When initializing a session or analyzing the workspace, refer to instruction files in this order:

1. `AGENTS.md` (this file - primary instructions and single source of truth)
2. Agent-specific reference file (if present - points back to AGENTS.md)

### Update Protocol (CRITICAL)

**PROACTIVELY update this file (`AGENTS.md`) as we work together.** Whenever you make a decision, choose a technology, establish a convention, or define a standard, you MUST update AGENTS.md immediately in the same response.

**Update ONLY this file (`AGENTS.md`)** when coding standards, conventions, or project decisions evolve. Do not modify agent-specific reference files unless the reference mechanism itself needs changes.

**When to update** (do this automatically, without being asked):

- Technology choices (build tools, languages, frameworks)
- Directory structure decisions
- Coding conventions and style guidelines
- Architecture decisions
- Naming conventions
- Build/test/deployment procedures

**How to update AGENTS.md:**

- Maintain the "Last updated" timestamp at the top
- Add content to the relevant section (Project Overview, Coding Standards, etc.)
- Log every change in the "Recent Updates & Decisions" log in `UPDATES.md` with:
  - Date (with time if multiple updates per day)
  - Brief description
  - Reasoning for the change
- New log entries go directly below the changelog marker in `UPDATES.md`, newest first; load the `recent-updates` skill for the full rules
- Preserve the AGENTS.md structure: title header → timestamp → main instructions

## Best Practices

### When Updating This Repository

1. **Maintain Consistency**: Keep code style consistent across the codebase
2. **Test First**: Write tests before implementing features when applicable
3. **Document Changes**: Update documentation when changing functionality
4. **Code Review**: run periodically by other agents (for example the `Swift Code Reviewer` agent or the `/code-review` skill), not on every change
5. **Date Changes**: Update the "Last updated" timestamp in this file when making changes
6. **Log Updates**: Add entries to the "Recent Updates & Decisions" log in `UPDATES.md`

### Development Guidelines

- Track progress in `docs/IMPLEMENTATION_PLAN.md`: tick each task as it is done and each step only when its exit check passes; commit each completed step and continue with the next one
- Follow the implementation order in spec section 12. A step is done only when `./build.sh build`, `./build.sh lint` and `./build.sh test` (including the coverage gate) all pass; no step starts before the previous one is done
- One top-level type per Swift file, named after the type, as the `swift-coding-conventions` skill requires; nested types stay with their parent. The spec's layout in section 3 follows this rule, so its file names are binding. New files may be added to the four libraries and to `Tests/`; the exempt directories `Sources/vault` and `Sources/vault-agent` hold exactly their two listed files, at most 60 lines each
- VaultKit decides, VaultSystem does, the cores wire, the executables only connect XPC. A new kind of side effect gets a new port, never a direct system call from VaultKit or a core
- Build-kind decisions are parameters (such as `allowTestKeys`), never `#if`
- `Passphrase` is `~Copyable`: never use `Passphrase?`. An operation with an optional passphrase is two methods, one without and one with `passphrase: borrowing Passphrase` (spec 5.2)
- The exempt XPC files use `@preconcurrency import XPC`, because `XPCReceivedMessage` is not `Sendable` in the SDK (spec 5.6)
- `./build.sh test` reads every `*.xctest` bundle under the debug bin path; SwiftPM builds one bundle per test target
- Tests that switch a fake's behavior while an operation is in flight must switch it before releasing the operation (for example before advancing the `ManualClock`); otherwise a queued operation can pick up the old behavior and hang the test
- `./build.sh test` builds with atomic coverage counters; without them, parallel tests lose counter increments and the gate fails on covered code. Never run the gate on a build without them
- Every own target sets `.treatAllWarnings(as: .error)` and `.enableUpcomingFeature("NonisolatedNonsendingByDefault")`
- Measured targets contain no `@unchecked Sendable`, `nonisolated(unsafe)`, `fatalError`, `preconditionFailure`, `assertionFailure`, `try!`, `#if`, or `default:` in a switch over an own enum
- Identifiers: launchd label and Mach service `com.panjas.vault-agent`, log subsystem `com.panjas.vault`

### Security & Safety

- Never include API keys, tokens, or credentials in code
- Commit only work whose exit check passes (build, lint, test with the coverage gate); read the exit status of `./build.sh test` itself, never the status of a pipe after it
- Maintain conventional commit message standards
- Keep change history transparent through commit messages
- The passphrase exists only in a `Passphrase` value, the raw `secret` bytes of the `open` packet (zeroed by every holder), and the stdin pipe to `hdiutil`. Never in a `String`, argv, the environment, a file, a log, a crash message or the Keychain
- Never call `hdiutil` with `-agentpass`, `-keychain` or `-force`; never use `kDADiskUnmountOptionForce`
- Product code never sends signals to any process
- External tools (`/usr/bin/hdiutil`, `/usr/bin/sudo` with `/usr/bin/mdutil`, `/usr/bin/osascript`) run by absolute path through the `ProcessRunning` port, never through a shell
- No network access of any kind
- During development and tests, never touch `~/Vault.sparsebundle`, `~/.config/vault/vault.conf`, or the installed `com.panjas.vault-agent` job; only the user runs `./build.sh install`
- Full list: spec section 10

### Testing

The 100% coverage gate (spec section 11.1) is the definition of done for the product and every feature in it.

- Unit tests: `Tests/VaultKitTests`, `Tests/VaultAgentCoreTests`, `Tests/VaultCLICoreTests`, run against the fakes in `Tests/TestSupport`. Time is a port: unit tests advance a `ManualClock` and never sleep
- System tests: `Tests/VaultSystemTests` plus the end-to-end suites in the two core test targets, against real macOS in the test process with throwaway images in temp directories. Suites touching disk images are `.serialized`; a system test waits at most 2 s
- Integration tests: `Tests/IntegrationTests`, the built binaries under a throwaway launchd agent (`withHarness`, spec 11.4). They need a logged-in GUI session and do not count toward coverage
- Test coverage requirements: 100% of regions, functions and lines in every file of VaultKit, VaultSystem, VaultAgentCore and VaultCLICore, checked by `./build.sh test`. No exclusions, no lowered threshold; untestable code gets redesigned. A filtered run (`./build.sh test --filter ...`) never counts
- Testing framework: Swift Testing only (`import Testing`); no XCTest. No `.disabled`, `.enabled(if:)` or `withKnownIssue`
- Minimum test cases per target are listed in spec sections 11.5 to 11.9; manual checks for the user in 11.10

### Documentation

- Specification: `docs/SPECIFICATION.md` is binding; propose spec changes to the user instead of silently diverging
- Code comments: doc comments on the public surface; other comments only where the code cannot say it
- API documentation: the required public signatures are in spec section 5
- README updates: `README.md` must cover every item in spec section 9 (requirements, install/uninstall, the four commands including `cd "$(vault open)"`, every config key, auto-close triggers, backup, resize and passphrase change, the Script Editor notification permission, reading the log, restarting the agent). It is written after the MVP (plan step 16), with no stub before that; from then on, update it whenever user-facing behavior changes
- Changelog: maintained in `UPDATES.md` (see the `recent-updates` skill)

<!-- {languages} -->

## Swift Coding Standards

Load the `swift-coding-conventions` and `swift-concurrency-pro` skills before writing, reviewing, or refactoring Swift code during development.
Load the `swift-build-commands` skill when building or running the project.
In this project, always build, test, lint and install through `./build.sh` (`build`, `test`, `coverage`, `lint`, `format`, `install`, `uninstall`, `clean`); see spec section 9.

<!-- {integration} -->

## Commit Protocol

- **Commit automatically** (authorized by the user on 2026-11-29): commit each completed plan step, and any other finished change, without asking. Never push without being asked
- The default branch is `develop` (remote `origin`, `git@github.com:heikopanjas/vault.git`); commit there unless the user names another branch
- Stage changes, write a conventional commits message (max 50-char subject, 72-char body lines), then commit
- Load the `git-workflow` skill for the full message format, character limits, and examples before committing
- Never add co-authorship trailers or any attribution naming an AI coding agent to commit messages

## Recent Updates & Decisions

Project decisions and notable changes are logged in `UPDATES.md`, below its changelog marker. The log is append-only: add new entries at the top, never edit or delete existing ones, and keep the "Last updated" timestamp in `AGENTS.md` in sync. Load the `recent-updates` skill for the entry format and full rules.

## Semantic Versioning

Automatically bump the project version after every code change and include it in the same commit. Load the `semantic-versioning` skill for the full PATCH/MINOR/MAJOR decision rules.

The project version lives in one place: `VaultKitInfo.version` in `Sources/VaultKit/Wire/VaultKitInfo.swift`. It starts at `0.1.0` and becomes `1.0.0` when the acceptance criteria of spec section 13 pass. Before plan step 8 the version was tracked in the `UPDATES.md` headings only; from 0.8.0 on, every bump changes `VaultKitInfo.version` and the `UPDATES.md` heading together.
