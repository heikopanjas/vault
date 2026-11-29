import ArgumentParser
import Foundation
import VaultKit

/// `vault status`: prints one status line (spec 8.3).
struct StatusCommand: ParsableCommand, VaultSubcommand {
    static let configuration = CommandConfiguration(commandName: "status", abstract: "Show whether the vault is open and when it closes.")

    @Argument(help: "The vault's name. Without it, the configured vault.")
    var name: String?

    func execute(in context: CLIContext) async -> Int32 {
        context.setUmask(0o077)
        if let failure = VaultSelection.failure(selecting: self.name, context: context) {
            return failure
        }
        let reply: AgentReply
        do {
            reply = try await AgentClient(transport: context.transport, clock: context.clock).send(.status)
        }
        catch {
            return CLIReport.unreachable(context: context)
        }
        switch reply {
            case .status(let status):
                context.stdout(StatusFormatter.line(for: status, now: context.clock.now()) + "\n")
                return 0
            case .failure(let failure):
                return CLIReport.failure(failure, context: context)
            case .opened:
                return CLIReport.unexpected(reply, context: context)
            case .closed:
                return CLIReport.unexpected(reply, context: context)
        }
    }
}
