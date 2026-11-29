import Foundation
import VaultKit
import os

/// A `VaultLogging` that keeps every message in order.
public final class RecordingLog: VaultLogging {
    /// One logged message with its level.
    public struct Entry: Sendable, Equatable {
        public enum Level: Sendable, Equatable {
            case notice
            case error
        }

        public let level: Level
        public let message: String

        public init(level: Level, message: String) {
            self.level = level
            self.message = message
        }
    }

    private let state = OSAllocatedUnfairLock(initialState: [Entry]())

    public init() {}

    public var entries: [Entry] {
        return self.state.withLock { $0 }
    }

    public var notices: [String] {
        return self.entries.filter { $0.level == .notice }.map(\.message)
    }

    public var errors: [String] {
        return self.entries.filter { $0.level == .error }.map(\.message)
    }

    public func notice(_ message: String) -> Void {
        self.state.withLock { $0.append(Entry(level: .notice, message: message)) }
    }

    public func error(_ message: String) -> Void {
        self.state.withLock { $0.append(Entry(level: .error, message: message)) }
    }
}
