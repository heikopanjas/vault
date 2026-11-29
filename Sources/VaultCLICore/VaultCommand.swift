import ArgumentParser
import Foundation
import VaultKit

/// The root command. It has no behavior of its own; `vault` without arguments prints its help.
struct VaultCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "vault",
        abstract: "Keep keys and certificates in an encrypted vault.",
        version: VaultKitInfo.version,
        subcommands: [InitCommand.self, OpenCommand.self, CloseCommand.self, StatusCommand.self]
    )

    /// Does nothing; `VaultCLI` prints the help when `vault` runs without a subcommand.
    mutating func run() throws -> Void {}
}
