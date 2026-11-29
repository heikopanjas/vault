import Foundation
import TestSupport
import Testing
import VaultKit

@Suite struct HdiutilDiskImagesTests {
    private static let hdiutil = URL(filePath: "/usr/bin/hdiutil")
    private static let image = URL(filePath: "/Users/tester/Vault.sparsebundle")

    private static func passphrase() -> Passphrase {
        var bytes = Array("test-passphrase".utf8)
        return Passphrase(consumingZeroing: &bytes)
    }

    // MARK: create

    @Test func createRunsHdiutilWithTheExactArguments() async throws {
        let runner = FakeProcessRunner()
        runner.enqueue(status: 0)
        try await HdiutilDiskImages(runner: runner).create(at: Self.image, volumeName: "Vault", passphrase: Self.passphrase())
        let expected = FakeProcessRunner.Call(
            executable: Self.hdiutil,
            arguments: [
                "create", "-type", "SPARSEBUNDLE", "-fs", "APFS", "-encryption", "AES-256", "-size", "1g", "-volname", "Vault", "-stdinpass", "-quiet",
                "/Users/tester/Vault.sparsebundle"
            ],
            passphrase: Array("test-passphrase".utf8),
            timeout: .seconds(60)
        )
        #expect(runner.calls == [expected])
    }

    @Test func createUsesTheVolumeName() async throws {
        let runner = FakeProcessRunner()
        runner.enqueue(status: 0)
        try await HdiutilDiskImages(runner: runner).create(at: Self.image, volumeName: "Keys", passphrase: Self.passphrase())
        let arguments = try #require(runner.calls.first?.arguments)
        let index = try #require(arguments.firstIndex(of: "-volname"))
        #expect(arguments[index + 1] == "Keys")
    }

    @Test func createFailureCarriesTheFirstNonEmptyStderrLine() async {
        let runner = FakeProcessRunner()
        runner.enqueue(status: 1, stderr: "\n  \nhdiutil: create failed - File exists\nmore\n")
        await #expect(throws: VaultError.hdiutilFailed(status: 1, message: "hdiutil: create failed - File exists")) {
            try await HdiutilDiskImages(runner: runner).create(at: Self.image, volumeName: "Vault", passphrase: Self.passphrase())
        }
    }

    @Test func failureWithoutStderrNamesTheExitStatus() async {
        let runner = FakeProcessRunner()
        runner.enqueue(status: 2)
        await #expect(throws: VaultError.hdiutilFailed(status: 2, message: "exited with status 2")) {
            try await HdiutilDiskImages(runner: runner).create(at: Self.image, volumeName: "Vault", passphrase: Self.passphrase())
        }
    }

    // MARK: attach

    @Test func attachWithoutAMountPoint() async throws {
        let runner = FakeProcessRunner()
        try runner.enqueue(.success(ProcessResult(status: 0, stdout: Fixture.data("attach"), stderr: Data())))
        let attached = try await HdiutilDiskImages(runner: runner, hdiutil: Self.hdiutil).attach(Self.image, mountPoint: nil, passphrase: Self.passphrase())
        #expect(runner.calls.map(\.arguments) == [["attach", "-plist", "-owners", "on", "-stdinpass", "/Users/tester/Vault.sparsebundle"]])
        #expect(runner.calls.map(\.passphrase) == [Array("test-passphrase".utf8)])
        #expect(attached == AttachedImage(imagePath: Self.image, wholeDisk: "disk8", volumeDisk: "disk9s1", mountPoint: Fixture.mountPoint))
    }

    @Test func attachWithAMountPoint() async throws {
        let runner = FakeProcessRunner()
        try runner.enqueue(.success(ProcessResult(status: 0, stdout: Fixture.data("attach"), stderr: Data())))
        let mountPoint = URL(filePath: "/Users/tester/mnt/vault")
        _ = try await HdiutilDiskImages(runner: runner).attach(Self.image, mountPoint: mountPoint, passphrase: Self.passphrase())
        let expected = ["attach", "-plist", "-owners", "on", "-stdinpass", "-mountpoint", "/Users/tester/mnt/vault", "/Users/tester/Vault.sparsebundle"]
        #expect(runner.calls.map(\.arguments) == [expected])
    }

    @Test(arguments: ["hdiutil: attach failed - Authentication error", "hdiutil: attach failed - AUTHENTICATION ERROR"])
    func authenticationErrorIsAWrongPassphrase(stderr: String) async {
        let runner = FakeProcessRunner()
        runner.enqueue(status: 1, stderr: stderr)
        await #expect(throws: VaultError.wrongPassphrase) {
            try await HdiutilDiskImages(runner: runner).attach(Self.image, mountPoint: nil, passphrase: Self.passphrase())
        }
    }

    @Test func otherAttachFailuresAreHdiutilFailures() async {
        let runner = FakeProcessRunner()
        runner.enqueue(status: 1, stderr: "hdiutil: attach failed - No such file or directory\n")
        await #expect(throws: VaultError.hdiutilFailed(status: 1, message: "hdiutil: attach failed - No such file or directory")) {
            try await HdiutilDiskImages(runner: runner).attach(Self.image, mountPoint: nil, passphrase: Self.passphrase())
        }
    }

    @Test func unreadableAttachOutputIsAnHdiutilFailure() async {
        let runner = FakeProcessRunner()
        runner.enqueue(status: 0, stdout: "garbage")
        await #expect(throws: VaultError.hdiutilFailed(status: 0, message: "unreadable plist")) {
            try await HdiutilDiskImages(runner: runner).attach(Self.image, mountPoint: nil, passphrase: Self.passphrase())
        }
    }

    // MARK: info

    @Test func attachedRunsInfoWithoutAPassphrase() async throws {
        let runner = FakeProcessRunner()
        try runner.enqueue(.success(ProcessResult(status: 0, stdout: Fixture.data("info-mounted"), stderr: Data())))
        let images = try await HdiutilDiskImages(runner: runner).attached()
        #expect(runner.calls == [FakeProcessRunner.Call(executable: Self.hdiutil, arguments: ["info", "-plist"], passphrase: nil, timeout: .seconds(60))])
        #expect(images.count == 3)
    }

    @Test func infoFailureIsAnHdiutilFailure() async {
        let runner = FakeProcessRunner()
        runner.enqueue(status: 1, stderr: "hdiutil: info failed\n")
        await #expect(throws: VaultError.hdiutilFailed(status: 1, message: "hdiutil: info failed")) {
            try await HdiutilDiskImages(runner: runner).attached()
        }
    }

    // MARK: Launch errors

    @Test func launchFailureIsAnIOError() async {
        let runner = FakeProcessRunner()
        runner.enqueue(.failure(.launchFailed("no such executable")))
        runner.enqueue(.failure(.launchFailed("no such executable")))
        let images = HdiutilDiskImages(runner: runner)
        await #expect(throws: VaultError.io("no such executable")) {
            try await images.create(at: Self.image, volumeName: "Vault", passphrase: Self.passphrase())
        }
        await #expect(throws: VaultError.io("no such executable")) {
            try await images.attached()
        }
    }

    @Test func timeoutIsTimedOut() async {
        let runner = FakeProcessRunner()
        runner.enqueue(.failure(.timedOut))
        runner.enqueue(.failure(.timedOut))
        let images = HdiutilDiskImages(runner: runner)
        await #expect(throws: VaultError.timedOut) {
            try await images.attach(Self.image, mountPoint: nil, passphrase: Self.passphrase())
        }
        await #expect(throws: VaultError.timedOut) {
            try await images.attached()
        }
    }
}
