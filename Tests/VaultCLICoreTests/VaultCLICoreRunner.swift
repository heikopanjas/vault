import Foundation
import VaultCLICore

/// Runs the CLI with an argument array, for parameterized tests.
enum VaultCLICoreRunner {
    static func run(_ arguments: [String], _ fixture: CLIFixture) async -> Int32 {
        return await VaultCLI.run(arguments: arguments, context: fixture.context)
    }
}
