import Foundation

/// The port for every file system access VaultKit needs.
public protocol FileSystem: Sendable {
    var homeDirectory: URL { get }

    func fileExists(at url: URL) -> Bool

    func readFile(at url: URL) throws(FileSystemError) -> Data

    /// Creates the directory and any missing intermediate directories.
    func createDirectory(at url: URL) throws(FileSystemError) -> Void

    /// Replaces the file atomically, creating missing parent directories.
    func writeFile(_ data: Data, to url: URL) throws(FileSystemError) -> Void

    func setPermissions(_ mode: UInt16, at url: URL) throws(FileSystemError) -> Void

    func resolvingSymlinks(_ url: URL) -> URL
}
