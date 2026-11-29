import ArgumentParser
import Foundation

/// Parses the arguments, runs the subcommand and returns the exit status; never calls `exit` itself.
public enum VaultCLI {
    public static func run(arguments: [String], context: CLIContext) async -> Int32 {
        let command: any ParsableCommand
        do {
            command = try VaultCommand.parseAsRoot(arguments)
        }
        catch {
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
        if let subcommand = command as? any VaultSubcommand {
            return await subcommand.execute(in: context)
        }
        context.stdout(VaultCommand.helpMessage() + "\n")
        return 0
    }
}
