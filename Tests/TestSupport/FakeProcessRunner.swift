import Foundation
import VaultKit
import os

/// A `ProcessRunning` that returns scripted results in order and records every call.
public final class FakeProcessRunner: ProcessRunning {
    /// One recorded `run` call. `passphrase` holds a copy of the bytes written to stdin, or `nil` for the variant without one.
    public struct Call: Sendable, Equatable {
        public let executable: URL
        public let arguments: [String]
        public let passphrase: [UInt8]?
        public let timeout: Duration

        public init(executable: URL, arguments: [String], passphrase: [UInt8]?, timeout: Duration) {
            self.executable = executable
            self.arguments = arguments
            self.passphrase = passphrase
            self.timeout = timeout
        }
    }

    private struct State: Sendable {
        var results: [Result<ProcessResult, ProcessLaunchError>] = []
        var calls: [Call] = []
        var onRun: (@Sendable (Call) -> Void)?
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    public init() {}

    public var calls: [Call] {
        return self.state.withLock { $0.calls }
    }

    /// Runs `action` for every call before it is answered, for side effects such as creating the image file.
    public func onRun(_ action: @escaping @Sendable (Call) -> Void) -> Void {
        self.state.withLock { $0.onRun = action }
    }

    /// Queues the result of the next unanswered call.
    public func enqueue(_ result: Result<ProcessResult, ProcessLaunchError>) -> Void {
        self.state.withLock { $0.results.append(result) }
    }

    /// Queues a finished process with the given status and output.
    public func enqueue(status: Int32, stdout: String = "", stderr: String = "") -> Void {
        self.enqueue(.success(ProcessResult(status: status, stdout: Data(stdout.utf8), stderr: Data(stderr.utf8))))
    }

    public func run(_ executable: URL, arguments: [String], timeout: Duration) async throws(ProcessLaunchError) -> ProcessResult {
        return try self.record(Call(executable: executable, arguments: arguments, passphrase: nil, timeout: timeout))
    }

    public func run(_ executable: URL, arguments: [String], passphrase: borrowing Passphrase, timeout: Duration) async throws(ProcessLaunchError) -> ProcessResult {
        let bytes = passphrase.withBytes { Array($0) }
        return try self.record(Call(executable: executable, arguments: arguments, passphrase: bytes, timeout: timeout))
    }

    /// Records the call and answers it with the next queued result; an unscripted call fails to launch.
    private func record(_ call: Call) throws(ProcessLaunchError) -> ProcessResult {
        let onRun = self.state.withLock { $0.onRun }
        onRun?(call)
        let result: Result<ProcessResult, ProcessLaunchError> = self.state.withLock { state in
            state.calls.append(call)
            if state.results.isEmpty == true {
                return .failure(.launchFailed("unscripted call to \(call.executable.path(percentEncoded: false))"))
            }
            return state.results.removeFirst()
        }
        return try result.get()
    }
}
