import ArgumentParser
import Foundation
import VaultKit

/// `vault open`: opens the vault, or extends an open one, and prints only the mount point, so that
/// `cd "$(vault open)"` works. Prompts go to the terminal, messages to stderr.
struct OpenCommand: ParsableCommand, VaultSubcommand {
    static let configuration = CommandConfiguration(commandName: "open", abstract: "Open the vault, or extend it when it is open, and print its mount point.")

    func execute(in context: CLIContext) async -> Int32 {
        context.setUmask(0o077)
        let client = AgentClient(transport: context.transport, clock: context.clock)
        let reply: AgentReply
        do {
            reply = try await client.send(.status)
        }
        catch {
            return CLIReport.unreachable(context: context)
        }
        switch reply {
            case .status(.closed):
                return await Self.open(client: client, context: context)
            case .status(.open):
                return await Self.extend(client: client, context: context)
            case .status(.closing):
                return await Self.extend(client: client, context: context)
            case .failure(let failure):
                return CLIReport.failure(failure, context: context)
            case .opened:
                return CLIReport.unexpected(reply, context: context)
            case .closed:
                return CLIReport.unexpected(reply, context: context)
        }
    }

    private static func extend(client: AgentClient, context: CLIContext) async -> Int32 {
        let reply: AgentReply
        do {
            reply = try await client.send(.extend)
        }
        catch {
            return CLIReport.unreachable(context: context)
        }
        // The vault closed between the status and the extend: open it with a passphrase.
        if reply == .failure(.notOpen) {
            return await Self.open(client: client, context: context)
        }
        return Self.finish(reply, context: context)
    }

    private static func open(client: AgentClient, context: CLIContext) async -> Int32 {
        let passphrase: Passphrase
        do {
            passphrase = try context.passphraseReader.readPassphrase(prompt: "Passphrase: ")
        }
        catch {
            return CLIReport.input(error, context: context)
        }
        let reply: AgentReply
        do {
            reply = try await client.send(.open, passphrase: passphrase)
        }
        catch {
            return CLIReport.unreachable(context: context)
        }
        return Self.finish(reply, context: context)
    }

    private static func finish(_ reply: AgentReply, context: CLIContext) -> Int32 {
        switch reply {
            case .opened(let session):
                context.stdout(session.mountPoint + "\n")
                return 0
            case .failure(let failure):
                return CLIReport.failure(failure, context: context)
            case .closed:
                return CLIReport.unexpected(reply, context: context)
            case .status:
                return CLIReport.unexpected(reply, context: context)
        }
    }
}
