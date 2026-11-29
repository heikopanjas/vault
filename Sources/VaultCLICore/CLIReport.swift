import Darwin
import Foundation
import VaultKit

/// The error messages and exit codes of spec 8.4. Every message goes to stderr and starts with `vault: `.
enum CLIReport {
    static func failure(_ failure: AgentFailure, context: CLIContext) -> Int32 {
        switch failure {
            case .notFound(let path):
                return Self.error("no vault at \(path); run vault init", context: context)
            case .wrongPassphrase:
                return Self.error("wrong passphrase", context: context)
            case .notOpen:
                return Self.error("the vault is not open", context: context)
            case .busy(let holders):
                let lines = holders.map { "  \($0.pid) \($0.name)\n" }.joined()
                context.stderr("vault: the vault is in use by:\n\(lines)")
                return 1
            case .invalidConfiguration(let description):
                return Self.error(description, context: context, status: 78)
            case .hdiutilFailed(let message):
                return Self.error("hdiutil: \(message)", context: context)
            case .diskArbitration(let status):
                return Self.error(String(format: "disk arbitration error 0x%08x", UInt32(bitPattern: status)), context: context)
            case .timedOut:
                return Self.error("the operation timed out", context: context)
            case .versionMismatch(let agent):
                return Self.error("vault-agent speaks protocol \(agent), this vault speaks \(AgentProtocol.version); run ./build.sh install", context: context, status: 69)
            case .internalError(let message):
                return Self.error("internal error: \(message)", context: context)
        }
    }

    /// No reply from the agent: it is not loaded, not answering, or answered garbage.
    static func unreachable(context: CLIContext) -> Int32 {
        let service = context.serviceName
        return Self.error("cannot reach vault-agent (\(service)); check launchctl print gui/\(getuid())/\(service) or run ./build.sh install", context: context, status: 69)
    }

    static func input(_ error: PassphraseInputError, context: CLIContext) -> Int32 {
        switch error {
            case .empty:
                return Self.error("empty passphrase", context: context)
            case .tooLong:
                return Self.error("passphrase longer than 1023 bytes", context: context)
            case .unavailable(let message):
                return Self.error("cannot read the passphrase: \(message)", context: context)
        }
    }

    static func configuration(_ error: ConfigurationError, context: CLIContext) -> Int32 {
        return Self.error(error.description, context: context, status: 78)
    }

    static func unexpected(_ reply: AgentReply, context: CLIContext) -> Int32 {
        return Self.error("internal error: unexpected reply \(reply)", context: context)
    }

    static func error(_ message: String, context: CLIContext, status: Int32 = 1) -> Int32 {
        context.stderr("vault: \(message)\n")
        return status
    }
}
