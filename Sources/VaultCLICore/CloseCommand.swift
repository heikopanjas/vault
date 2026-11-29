import ArgumentParser
import Foundation
import VaultKit

/// `vault close`: closes the vault now; prints nothing on success.
struct CloseCommand: ParsableCommand, VaultSubcommand {
    static let configuration = CommandConfiguration(commandName: "close", abstract: "Close the vault now.")

    @Argument(help: "The vault's name. Without it, the configured vault.")
    var name: String?

    func execute(in context: CLIContext) async -> Int32 {
        context.setUmask(0o077)
        if let failure = VaultSelection.failure(selecting: self.name, context: context) {
            return failure
        }
        let reply: AgentReply
        do {
            reply = try await AgentClient(transport: context.transport, clock: context.clock).send(.close)
        }
        catch {
            return CLIReport.unreachable(context: context)
        }
        switch reply {
            case .closed:
                return 0
            case .failure(let failure):
                return CLIReport.failure(failure, context: context)
            case .opened:
                return CLIReport.unexpected(reply, context: context)
            case .status:
                return CLIReport.unexpected(reply, context: context)
        }
    }
}
