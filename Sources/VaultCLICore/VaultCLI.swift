import ArgumentParser
import Foundation

/// Parses the arguments, runs the subcommand and returns the exit status; never calls `exit` itself.
public enum VaultCLI {
    public static func run(arguments: [String], context: CLIContext) async -> Int32 {
        var command: any ParsableCommand
        do {
            command = try VaultCommand.parseAsRoot(arguments)
        }
        catch {
            return Self.report(error, context: context)
        }
        if let subcommand = command as? any VaultSubcommand {
            return await subcommand.execute(in: context)
        }
        // Not a vault subcommand: the root command, or ArgumentParser's help command for `vault help <subcommand>`
        // and `vault <subcommand> --help`, whose run() reports the requested help as a clean exit.
        do {
            try command.run()
        }
        catch {
            return Self.report(error, context: context)
        }
        context.stdout(VaultCommand.helpMessage() + "\n")
        return 0
    }

    /// Prints ArgumentParser's message for a parse error or help request: to stdout for exit code 0, else to stderr.
    private static func report(_ error: any Error, context: CLIContext) -> Int32 {
        let exitCode = VaultCommand.exitCode(for: error)
        let message = VaultCommand.fullMessage(for: error) + "\n"
        if exitCode == .success {
            context.stdout(message)
        }
        else {
            context.stderr(message)
        }
        return exitCode.rawValue
    }
}
