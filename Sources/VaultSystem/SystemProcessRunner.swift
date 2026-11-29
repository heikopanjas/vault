import Darwin
import Foundation
import VaultKit

/// `ProcessRunning` over `Foundation.Process`: by absolute path, never through a shell.
public struct SystemProcessRunner: ProcessRunning {
    /// A started process with its pipes and a stream that finishes when it exits.
    private struct Launched: Sendable {
        let process: Process
        let stdin: FileHandle
        let stdout: FileHandle
        let stderr: FileHandle
        let terminated: AsyncStream<Void>
    }

    public init() {}

    public func run(_ executable: URL, arguments: [String], timeout: Duration) async throws(ProcessLaunchError) -> ProcessResult {
        let launched = try Self.launch(executable, arguments: arguments)
        try? launched.stdin.close()
        return try await Self.finish(launched, timeout: timeout)
    }

    public func run(_ executable: URL, arguments: [String], passphrase: borrowing Passphrase, timeout: Duration) async throws(ProcessLaunchError) -> ProcessResult {
        let launched = try Self.launch(executable, arguments: arguments)
        let descriptor = launched.stdin.fileDescriptor
        // Straight from the passphrase buffer into the pipe, so no other copy of it exists.
        passphrase.withBytes { bytes in
            _ = Darwin.write(descriptor, bytes.baseAddress, bytes.count)
        }
        var terminator: UInt8 = 0
        _ = Darwin.write(descriptor, &terminator, 1)
        try? launched.stdin.close()
        return try await Self.finish(launched, timeout: timeout)
    }

    private static func launch(_ executable: URL, arguments: [String]) throws(ProcessLaunchError) -> Launched {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        let input = Pipe()
        let output = Pipe()
        let errors = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors
        // A child that exits without reading stdin must not kill this process with SIGPIPE.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        let (terminated, continuation) = AsyncStream.makeStream(of: Void.self)
        process.terminationHandler = { _ in
            continuation.yield()
            continuation.finish()
        }
        do {
            try process.run()
        }
        catch {
            throw ProcessLaunchError.launchFailed(error.localizedDescription)
        }
        return Launched(
            process: process,
            stdin: input.fileHandleForWriting,
            stdout: output.fileHandleForReading,
            stderr: errors.fileHandleForReading,
            terminated: terminated
        )
    }

    /// Waits for exit while draining both output pipes. Terminates the process when `timeout` passes first.
    private static func finish(_ launched: Launched, timeout: Duration) async throws(ProcessLaunchError) -> ProcessResult {
        async let stdout = Self.readAll(launched.stdout)
        async let stderr = Self.readAll(launched.stderr)
        let exitedInTime = await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                for await _ in launched.terminated {}
                return true
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return false
            }
            // Only the first child to finish counts; the other one is cancelled.
            var first = false
            for await exited in group {
                first = exited
                break
            }
            group.cancelAll()
            return first
        }
        if exitedInTime == false {
            launched.process.terminate()
            launched.process.waitUntilExit()
            throw ProcessLaunchError.timedOut
        }
        return ProcessResult(status: launched.process.terminationStatus, stdout: await stdout, stderr: await stderr)
    }

    /// Reads a pipe to its end on a dispatch queue, so the blocking read never holds a Swift concurrency thread.
    private static func readAll(_ handle: FileHandle) async -> Data {
        return await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: handle.readDataToEndOfFile())
            }
        }
    }
}
