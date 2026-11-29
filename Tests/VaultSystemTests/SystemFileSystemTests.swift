import Foundation
import Testing
import VaultKit
import VaultSystem

@Suite struct SystemFileSystemTests {
    /// A fresh temp directory, removed after `body`.
    private static func withDirectory(_ body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "vault-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }
        try body(directory)
    }

    @Test func homeDirectoryDefaultsToTheUsersHome() {
        #expect(SystemFileSystem().homeDirectory == FileManager.default.homeDirectoryForCurrentUser)
        #expect(SystemFileSystem(homeDirectory: URL(filePath: "/tmp")).homeDirectory == URL(filePath: "/tmp"))
    }

    @Test func readsAnExistingFile() throws {
        try Self.withDirectory { directory in
            let file = directory.appending(path: "vault.conf")
            try Data("timeout = 5\n".utf8).write(to: file)
            let fileSystem = SystemFileSystem()
            #expect(fileSystem.fileExists(at: file) == true)
            #expect(try fileSystem.readFile(at: file) == Data("timeout = 5\n".utf8))
        }
    }

    @Test func readingAMissingFileFails() throws {
        try Self.withDirectory { directory in
            let file = directory.appending(path: "missing.conf")
            #expect(SystemFileSystem().fileExists(at: file) == false)
            #expect(throws: FileSystemError.self) {
                try SystemFileSystem().readFile(at: file)
            }
        }
    }

    @Test func createsIntermediateDirectories() throws {
        try Self.withDirectory { directory in
            let nested = directory.appending(path: "a/b/c")
            try SystemFileSystem().createDirectory(at: nested)
            #expect(SystemFileSystem().fileExists(at: nested) == true)
        }
    }

    @Test func creatingUnderAnUnwritableParentFails() throws {
        try Self.withDirectory { directory in
            let parent = directory.appending(path: "locked")
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            try SystemFileSystem().setPermissions(0o500, at: parent)
            defer {
                try? SystemFileSystem().setPermissions(0o700, at: parent)
            }
            #expect(throws: FileSystemError.self) {
                try SystemFileSystem().createDirectory(at: parent.appending(path: "child"))
            }
        }
    }

    @Test func writesAFileAndItsParentDirectories() throws {
        try Self.withDirectory { directory in
            let file = directory.appending(path: "config/vault/vault.conf")
            try SystemFileSystem().writeFile(Data("timeout = 5\n".utf8), to: file)
            #expect(try SystemFileSystem().readFile(at: file) == Data("timeout = 5\n".utf8))
            try SystemFileSystem().writeFile(Data("timeout = 6\n".utf8), to: file)
            #expect(try SystemFileSystem().readFile(at: file) == Data("timeout = 6\n".utf8))
        }
    }

    @Test func writingUnderAnUnwritableParentFails() throws {
        try Self.withDirectory { directory in
            let parent = directory.appending(path: "locked")
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            try SystemFileSystem().setPermissions(0o500, at: parent)
            defer {
                try? SystemFileSystem().setPermissions(0o700, at: parent)
            }
            #expect(throws: FileSystemError.self) {
                try SystemFileSystem().writeFile(Data(), to: parent.appending(path: "vault.conf"))
            }
        }
    }

    @Test func setsPermissions() throws {
        try Self.withDirectory { directory in
            try SystemFileSystem().setPermissions(0o700, at: directory)
            let attributes = try FileManager.default.attributesOfItem(atPath: directory.path(percentEncoded: false))
            #expect((attributes[.posixPermissions] as? NSNumber)?.uint16Value == 0o700)
        }
    }

    @Test func settingPermissionsOnAMissingPathFails() throws {
        try Self.withDirectory { directory in
            #expect(throws: FileSystemError(message: "No such file or directory")) {
                try SystemFileSystem().setPermissions(0o700, at: directory.appending(path: "missing"))
            }
        }
    }

    @Test func resolvesSymlinks() throws {
        try Self.withDirectory { directory in
            let target = directory.appending(path: "target")
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            let link = directory.appending(path: "link")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
            let resolved = SystemFileSystem().resolvingSymlinks(link)
            #expect(resolved.path(percentEncoded: false) == target.resolvingSymlinksInPath().path(percentEncoded: false))
        }
    }
}
