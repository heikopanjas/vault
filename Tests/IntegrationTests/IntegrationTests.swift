import Darwin
import Foundation
import Testing
import VaultKit

/// The built binaries under a throwaway launchd agent (spec 11.9). Needs a logged-in GUI session.
@Suite(.serialized) struct IntegrationTests {
    @Test func initCreatesTheImageOnce() async throws {
        try await Harness.with { harness in
            let first = try await harness.run(["init"], stdin: "test-passphrase\ntest-passphrase\n")
            #expect(first.status == 0)
            #expect(first.stdout == "created \(harness.imageURL.path(percentEncoded: false))\n")
            let modified = try FileManager.default.attributesOfItem(atPath: harness.imageURL.path(percentEncoded: false))[.modificationDate] as? Date
            let second = try await harness.run(["init"], stdin: "test-passphrase\ntest-passphrase\n")
            #expect(second.status == 1)
            let after = try FileManager.default.attributesOfItem(atPath: harness.imageURL.path(percentEncoded: false))[.modificationDate] as? Date
            #expect(after == modified)
        }
    }

    @Test func initWithDifferentPassphrasesCreatesNothing() async throws {
        try await Harness.with { harness in
            let output = try await harness.run(["init"], stdin: "one\ntwo\n")
            #expect(output.status == 1)
            #expect(FileManager.default.fileExists(atPath: harness.imageURL.path(percentEncoded: false)) == false)
        }
    }

    @Test func openPrintsOnlyTheMountPointWithMode700() async throws {
        try await Harness.with { harness in
            let printed = try await harness.initializeAndOpen()
            #expect(URL(filePath: String(printed.dropLast())).resolvingSymlinksInPath() == harness.mountPoint.resolvingSymlinksInPath())
            #expect(printed.hasSuffix("\n") == true)
            #expect(try await harness.run(["status"]).stdout.hasPrefix("open at ") == true)
            let attributes = try FileManager.default.attributesOfItem(atPath: harness.mountPoint.path(percentEncoded: false))
            #expect((attributes[.posixPermissions] as? NSNumber)?.uint16Value == 0o700)
            #expect((attributes[.ownerAccountID] as? NSNumber)?.uint32Value == getuid())
        }
    }

    @Test func closeDetachesAndCanBeRepeated() async throws {
        try await Harness.with { harness in
            _ = try await harness.initializeAndOpen()
            #expect(try await harness.run(["close"]).status == 0)
            #expect(try await harness.attachedImage() == nil)
            #expect(try await harness.run(["status"]).stdout == "closed\n")
            #expect(try await harness.run(["close"]).status == 0)
        }
    }

    @Test func closeWhileAFileIsHeldNamesThisProcess() async throws {
        try await Harness.with { harness in
            _ = try await harness.initializeAndOpen()
            let file = harness.mountPoint.appending(path: "held.txt")
            try Data("x".utf8).write(to: file)
            let handle = try FileHandle(forReadingFrom: file)
            let busy = try await harness.run(["close"])
            #expect(busy.status == 1)
            #expect(busy.stderr.contains("  \(getpid()) ") == true)
            #expect(try await harness.attachedImage()?.mountPoint != nil)
            try handle.close()
            #expect(try await harness.run(["close"]).status == 0)
        }
    }

    @Test func autoCloseAfterTheTestTimeout() async throws {
        try await Harness.with(configuration: "test_timeout_seconds = 2") { harness in
            _ = try await harness.initializeAndOpen()
            #expect(try await harness.waitUntil(timeout: .seconds(10)) { try await harness.attachedImage() == nil } == true)
        }
    }

    @Test func busyAutoCloseRetriesUntilTheFileIsReleased() async throws {
        try await Harness.with(configuration: "test_timeout_seconds = 2\ntest_retry_seconds = 3") { harness in
            _ = try await harness.initializeAndOpen()
            let file = harness.mountPoint.appending(path: "held.txt")
            try Data("x".utf8).write(to: file)
            let handle = try FileHandle(forReadingFrom: file)
            try await Task.sleep(for: .seconds(5))
            #expect(try await harness.attachedImage() != nil)
            #expect(try await harness.run(["status"]).stdout.contains("closing, in use by") == true)
            try handle.close()
            #expect(try await harness.waitUntil(timeout: .seconds(10)) { try await harness.attachedImage() == nil } == true)
        }
    }

    @Test func externalDetachIsNoticed() async throws {
        try await Harness.with { harness in
            _ = try await harness.initializeAndOpen()
            let attached = try #require(try await harness.attachedImage())
            #expect(try await harness.hdiutil(["detach", attached.wholeDisk]).status == 0)
            #expect(try await harness.waitUntil(timeout: .seconds(5)) { try await harness.run(["status"]).stdout == "closed\n" } == true)
        }
    }

    @Test func externalAttachIsAdopted() async throws {
        try await Harness.with { harness in
            try await harness.initialize()
            let attach = try await harness.hdiutil(
                ["attach", "-stdinpass", "-mountpoint", harness.mountPoint.path(percentEncoded: false), harness.imageURL.path(percentEncoded: false)],
                stdin: "test-passphrase\0"
            )
            #expect(attach.status == 0)
            #expect(try await harness.waitUntil(timeout: .seconds(5)) { try await harness.run(["status"]).stdout.hasPrefix("open at ") } == true)
        }
    }

    @Test func restartedAgentClosesTheVaultFirst() async throws {
        try await Harness.with { harness in
            _ = try await harness.initializeAndOpen()
            #expect(try await harness.launchctl("kickstart", "-k", harness.agentTarget).status == 0)
            #expect(try await harness.waitUntil(timeout: .seconds(35)) { try await harness.attachedImage() == nil } == true)
            #expect(try await harness.waitUntil(timeout: .seconds(15)) { try await harness.run(["status"]).stdout == "closed\n" } == true)
        }
    }

    @Test func killedAgentAdoptsTheVaultAfterRestart() async throws {
        try await Harness.with { harness in
            _ = try await harness.initializeAndOpen()
            #expect(try await harness.launchctl("kill", "SIGKILL", harness.agentTarget).status == 0)
            #expect(try await harness.waitUntil(timeout: .seconds(15)) { try await harness.run(["status"]).stdout.hasPrefix("open at ") } == true)
        }
    }

    @Test func secondOpenExtendsWithoutAPassphrase() async throws {
        try await Harness.with { harness in
            _ = try await harness.initializeAndOpen()
            // The logged deadlines have second precision.
            try await Task.sleep(for: .milliseconds(1100))
            let reopened = try await harness.run(["open"], stdin: "")
            #expect(reopened.status == 0)
            #expect(URL(filePath: String(reopened.stdout.dropLast())).resolvingSymlinksInPath() == harness.mountPoint.resolvingSymlinksInPath())
            // The agent may also have adopted init's brief mount, so only the last open and extend count.
            var opened: String?
            var extended: String?
            _ = try await harness.waitUntil(timeout: .seconds(10)) {
                let deadlines = try await harness.loggedDeadlines()
                opened = deadlines.last { $0.kind == "opened" }?.timestamp
                extended = deadlines.last { $0.kind == "extended" }?.timestamp
                return opened != nil && extended != nil
            }
            let openDeadline = try #require(opened)
            let extendDeadline = try #require(extended)
            #expect(extendDeadline > openDeadline)
        }
    }

    @Test func wrongPassphraseAttachesNothing() async throws {
        try await Harness.with { harness in
            try await harness.initialize()
            let output = try await harness.run(["open"], stdin: "wrong-passphrase\n")
            #expect(output.status == 1)
            #expect(output.stderr == "vault: wrong passphrase\n")
            #expect(try await harness.attachedImage() == nil)
        }
    }

    @Test func invalidConfigurationExitsWith78() async throws {
        try await Harness.with(configuration: "timeout = abc") { harness in
            let output = try await harness.run(["status"])
            #expect(output.status == 78)
            #expect(output.stderr.contains("timeout") == true)
        }
    }

    @Test func unregisteredServiceAndUsage() async throws {
        try await Harness.with { harness throws in
            #expect(try await harness.run(["status"], service: "com.panjas.vault-agent.unregistered.\(UUID().uuidString)").status == 69)
            #expect(try await harness.run(["frobnicate"]).status == 64)
            #expect(try await harness.run([]).status == 0)
        }
    }
}
