import Foundation
import Testing
import VaultKit

/// Argument parsing (spec 11.8 case 1).
@Suite struct VaultCLITests {
    @Test func noArgumentsPrintsHelp() async {
        let fixture = CLIFixture()
        #expect(await fixture.run() == 0)
        #expect(fixture.stdout.contains("Keep keys and certificates in an encrypted vault.") == true)
        #expect(fixture.stdout.contains("USAGE: vault <subcommand>") == true)
        #expect(fixture.stderr.isEmpty == true)
    }

    @Test func helpGoesToStdout() async {
        let fixture = CLIFixture()
        #expect(await fixture.run("--help") == 0)
        #expect(fixture.stdout.contains("SUBCOMMANDS:") == true)
    }

    @Test(arguments: [
        (["init", "--help"], "Create an encrypted vault.", "USAGE: vault init <name> --image <image>"),
        (["help", "init"], "Create an encrypted vault.", "USAGE: vault init <name> --image <image>"),
        (["open", "-h"], "Open the vault, or extend it when it is open", "USAGE: vault open [<name>]"),
        (["help", "close"], "Close the vault now.", "USAGE: vault close"),
        (["status", "--help"], "Show whether the vault is open and when it closes.", "USAGE: vault status")
    ])
    func subcommandHelpGoesToStdout(arguments: [String], overview: String, usage: String) async {
        let fixture = CLIFixture()
        #expect(await VaultCLICoreRunner.run(arguments, fixture) == 0)
        #expect(fixture.stdout.contains(overview) == true)
        #expect(fixture.stdout.contains(usage) == true)
        #expect(fixture.stdout.contains("SUBCOMMANDS:") == false)
        #expect(fixture.stderr.isEmpty == true)
        #expect(fixture.transport.packets.isEmpty == true)
    }

    @Test func helpWithoutASubcommandShowsTheOverview() async {
        let fixture = CLIFixture()
        #expect(await VaultCLICoreRunner.run(["help"], fixture) == 0)
        #expect(fixture.stdout.contains("SUBCOMMANDS:") == true)
    }

    @Test func versionIsTheProjectVersion() async {
        let fixture = CLIFixture()
        #expect(await fixture.run("--version") == 0)
        #expect(fixture.stdout == VaultKitInfo.version + "\n")
    }

    @Test(arguments: [["frobnicate"], ["status", "Work", "extra"]])
    func usageErrorsExitWith64(arguments: [String]) async {
        let fixture = CLIFixture()
        #expect(await VaultCLITests.run(fixture, arguments) == 64)
        #expect(fixture.stdout.isEmpty == true)
        #expect(fixture.stderr.isEmpty == false)
    }

    private static func run(_ fixture: CLIFixture, _ arguments: [String]) async -> Int32 {
        return await VaultCLICoreRunner.run(arguments, fixture)
    }
}
