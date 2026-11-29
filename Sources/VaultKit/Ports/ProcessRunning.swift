import Foundation

/// The port for running external tools by absolute path, never through a shell.
///
/// The operation comes in two methods because a `Passphrase` cannot be passed as an optional (spec 5.2).
public protocol ProcessRunning: Sendable {
    /// Closes stdin at once and waits for exit. Terminates the process and throws `timedOut` after `timeout`.
    func run(_ executable: URL, arguments: [String], timeout: Duration) async throws(ProcessLaunchError) -> ProcessResult

    /// Writes the passphrase followed by one NUL byte to stdin, closes stdin and waits for exit.
    /// Terminates the process and throws `timedOut` after `timeout`.
    func run(_ executable: URL, arguments: [String], passphrase: borrowing Passphrase, timeout: Duration) async throws(ProcessLaunchError) -> ProcessResult
}
