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
