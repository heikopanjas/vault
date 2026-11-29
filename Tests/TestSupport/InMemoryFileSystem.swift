import Foundation
import VaultKit
import os

/// A `FileSystem` held in memory, with scripted failures and recorded changes.
public final class InMemoryFileSystem: FileSystem {
    private struct State: Sendable {
        var files: [String: Data] = [:]
        var directories: Set<String> = []
        var permissions: [String: UInt16] = [:]
        var symlinks: [String: URL] = [:]
        var readFailures: [String: FileSystemError] = [:]
        var createFailures: [String: FileSystemError] = [:]
        var writeFailures: [String: FileSystemError] = [:]
        var permissionFailures: [String: FileSystemError] = [:]
    }

    public let homeDirectory: URL
    private let state = OSAllocatedUnfairLock(initialState: State())

    public init(homeDirectory: URL = URL(filePath: "/Users/tester")) {
        self.homeDirectory = homeDirectory
    }

    // MARK: Scripting

    public func addFile(at url: URL, contents: Data) -> Void {
        self.state.withLock { $0.files[Self.key(url)] = contents }
    }

    public func addFile(at url: URL, text: String) -> Void {
        self.addFile(at: url, contents: Data(text.utf8))
    }

    public func addSymlink(at url: URL, destination: URL) -> Void {
        self.state.withLock { $0.symlinks[Self.key(url)] = destination }
    }

    public func failReading(at url: URL, message: String) -> Void {
        self.state.withLock { $0.readFailures[Self.key(url)] = FileSystemError(message: message) }
    }

    public func failCreatingDirectory(at url: URL, message: String) -> Void {
        self.state.withLock { $0.createFailures[Self.key(url)] = FileSystemError(message: message) }
    }

    public func failWriting(at url: URL, message: String) -> Void {
        self.state.withLock { $0.writeFailures[Self.key(url)] = FileSystemError(message: message) }
    }

    /// The text of a file, or `nil` when there is none.
    public func text(at url: URL) -> String? {
        return self.state.withLock { $0.files[Self.key(url)] }.map { String(decoding: $0, as: UTF8.self) }
    }

    public func failSettingPermissions(at url: URL, message: String) -> Void {
        self.state.withLock { $0.permissionFailures[Self.key(url)] = FileSystemError(message: message) }
    }

    // MARK: Inspection

    public func directoryExists(at url: URL) -> Bool {
        return self.state.withLock { $0.directories.contains(Self.key(url)) }
    }

    public func permissions(at url: URL) -> UInt16? {
        return self.state.withLock { $0.permissions[Self.key(url)] }
    }

    // MARK: FileSystem

    public func fileExists(at url: URL) -> Bool {
        let key = Self.key(url)
        return self.state.withLock { state in
            return state.files[key] != nil || state.directories.contains(key) || state.readFailures[key] != nil
        }
    }

    public func readFile(at url: URL) throws(FileSystemError) -> Data {
        let key = Self.key(url)
        let result: Result<Data, FileSystemError> = self.state.withLock { state in
            if let failure = state.readFailures[key] {
                return .failure(failure)
            }
            if let contents = state.files[key] {
                return .success(contents)
            }
            return .failure(FileSystemError(message: "No such file or directory"))
        }
        return try result.get()
    }

    public func createDirectory(at url: URL) throws(FileSystemError) -> Void {
        let key = Self.key(url)
        let failure: FileSystemError? = self.state.withLock { state in
            if let failure = state.createFailures[key] {
                return failure
            }
            state.directories.insert(key)
            return nil
        }
        if let failure {
            throw failure
        }
    }

    public func writeFile(_ data: Data, to url: URL) throws(FileSystemError) -> Void {
        let key = Self.key(url)
        let failure: FileSystemError? = self.state.withLock { state in
            if let failure = state.writeFailures[key] {
                return failure
            }
            state.files[key] = data
            return nil
        }
        if let failure {
            throw failure
        }
    }

    public func setPermissions(_ mode: UInt16, at url: URL) throws(FileSystemError) -> Void {
        let key = Self.key(url)
        let failure: FileSystemError? = self.state.withLock { state in
            if let failure = state.permissionFailures[key] {
                return failure
            }
            state.permissions[key] = mode
            return nil
        }
        if let failure {
            throw failure
        }
    }

    public func resolvingSymlinks(_ url: URL) -> URL {
        return self.state.withLock { $0.symlinks[Self.key(url)] } ?? url
    }

    /// The lookup key of a URL: its standardized path without a trailing slash.
    private static func key(_ url: URL) -> String {
        var path = url.standardizedFileURL.path(percentEncoded: false)
        while path.count > 1, path.hasSuffix("/") == true {
            path.removeLast()
        }
        return path
    }
}
