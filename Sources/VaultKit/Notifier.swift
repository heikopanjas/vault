import Foundation

/// Posts the busy notification through `osascript` (spec 7.6).
public struct Notifier: Sendable {
    private static let title = "vault"
    private static let timeout: Duration = .seconds(5)

    private let runner: any ProcessRunning
    private let log: any VaultLogging
    private let osascript: URL

    public init(runner: any ProcessRunning, log: any VaultLogging, osascript: URL = URL(filePath: "/usr/bin/osascript")) {
        self.runner = runner
        self.log = log
        self.osascript = osascript
    }

    /// The text shown when an automatic close fails as busy.
    public static func busyMessage(holders: [HoldingProcess]) -> String {
        if holders.isEmpty == true {
            return "Could not close the vault. Retrying until it is free."
        }
        return "Could not close the vault: in use by \(HoldingProcess.listing(holders)). Retrying until it is free."
    }

    /// The `osascript` arguments. Title and message are passed as `argv` items, never inside the script text.
    public static func arguments(title: String, message: String) -> [String] {
        return ["-e", "on run argv", "-e", "display notification (item 2 of argv) with title (item 1 of argv)", "-e", "end run", title, message]
    }

    /// Posts `message` with the title `vault`. Never throws; every failure is logged.
    public func post(message: String) async -> Void {
        let result: ProcessResult
        do {
            result = try await self.runner.run(self.osascript, arguments: Self.arguments(title: Self.title, message: message), timeout: Self.timeout)
        }
        catch {
            self.log.error("notification failed: \(Self.describe(error))")
            return
        }
        if result.status != 0 {
            self.log.error("notification failed: osascript exited with status \(result.status)")
        }
    }

    private static func describe(_ error: ProcessLaunchError) -> String {
        switch error {
            case .launchFailed(let message):
                return message
            case .timedOut:
                return "osascript timed out"
        }
    }
}
