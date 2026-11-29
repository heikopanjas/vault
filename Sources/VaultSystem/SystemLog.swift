import Foundation
import VaultKit
import os

/// `VaultLogging` over the unified log, subsystem `com.panjas.vault`. Messages never contain a passphrase or a
/// request payload; they carry paths, process names and triggers, so they are logged as public.
public struct SystemLog: VaultLogging {
    private let logger: Logger

    public init(category: String) {
        self.logger = Logger(subsystem: "com.panjas.vault", category: category)
    }

    public func notice(_ message: String) -> Void {
        self.logger.notice("\(message, privacy: .public)")
    }

    public func error(_ message: String) -> Void {
        self.logger.error("\(message, privacy: .public)")
    }
}
