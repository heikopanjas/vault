# Recent Updates & Decisions

This file is the append-only log of project decisions and notable changes, maintained by coding agents following the `recent-updates` skill. Everything below the marker line is user-owned history: slopctl never overwrites it during init or merge.

<!-- {changelog} -->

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
