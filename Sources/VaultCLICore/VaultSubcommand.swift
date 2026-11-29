import Foundation

/// A `vault` subcommand. `VaultCLI` runs it with the injected context instead of ArgumentParser's `run()`.
protocol VaultSubcommand {
    /// Runs the command and returns the exit status. Calls `context.setUmask(0o077)` before anything else.
    func execute(in context: CLIContext) async -> Int32
}
