import Darwin
import Foundation
import VaultKit

/// `FileSystem` over `FileManager` and `chmod`.
public struct SystemFileSystem: FileSystem {
    public let homeDirectory: URL

    public init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeDirectory = homeDirectory
    }

    public func fileExists(at url: URL) -> Bool {
        return FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    public func readFile(at url: URL) throws(FileSystemError) -> Data {
        do {
            return try Data(contentsOf: url)
        }
        catch {
            throw FileSystemError(message: error.localizedDescription)
        }
    }

    public func createDirectory(at url: URL) throws(FileSystemError) -> Void {
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        catch {
            throw FileSystemError(message: error.localizedDescription)
        }
    }

    public func writeFile(_ data: Data, to url: URL) throws(FileSystemError) -> Void {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        }
        catch {
            throw FileSystemError(message: error.localizedDescription)
        }
    }

    public func setPermissions(_ mode: UInt16, at url: URL) throws(FileSystemError) -> Void {
        if chmod(url.path(percentEncoded: false), mode_t(mode)) != 0 {
            throw FileSystemError(message: String(cString: strerror(errno)))
        }
    }

    public func resolvingSymlinks(_ url: URL) -> URL {
        return url.resolvingSymlinksInPath()
    }
}
