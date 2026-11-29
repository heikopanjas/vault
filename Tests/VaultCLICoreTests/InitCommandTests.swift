import Foundation
import TestSupport
import Testing
import VaultKit

@Suite struct InitCommandTests {
    private static let mountPoint = "/Users/tester/mnt"
    private static let configuration = "/Users/tester/.config/vault/vault.conf"

    /// The plist `hdiutil attach` prints for the new image.
    private static func attachPlist(mounted: Bool = true) throws -> String {
        var volume: [String: String] = ["dev-entry": "/dev/disk9s1"]
        if mounted == true {
            volume["mount-point"] = Self.mountPoint
        }
        let data = try PropertyListSerialization.data(fromPropertyList: ["system-entities": [["dev-entry": "/dev/disk8"], volume]], format: .xml, options: 0)
        return String(decoding: data, as: UTF8.self)
    }

    /// A fixture whose fake `hdiutil create` makes the image file, so the attach that follows finds it.
    private static func fixture(interactive: Bool = false, passphrases: [String] = ["test-passphrase", "test-passphrase"]) throws -> CLIFixture {
        let fixture = CLIFixture(interactive: interactive, passphrases: passphrases)
        let fileSystem = fixture.fileSystem
        fixture.runner.onRun { call in
            if call.arguments.first == "create" {
                _ = call.arguments.last.map { fileSystem.addFile(at: URL(filePath: $0), text: "") }
            }
        }
        return fixture
    }

    /// Scripts create and attach to succeed, and `sudo mdutil` to exit with `spotlightStatus`.
    private static func scriptSuccess(_ fixture: CLIFixture, spotlightStatus: Int32 = 0, mounted: Bool = true) throws -> Void {
        fixture.runner.enqueue(status: 0)
        try fixture.runner.enqueue(status: 0, stdout: Self.attachPlist(mounted: mounted))
        fixture.runner.enqueue(status: spotlightStatus)
    }

    private static func run(_ fixture: CLIFixture, _ arguments: [String] = ["Vault", "--image", "~/Vault.sparsebundle"]) async -> Int32 {
        return await VaultCLICoreRunner.run(["init"] + arguments, fixture)
    }

    @Test func createsTheImageAndWritesTheConfiguration() async throws {
        let fixture = try Self.fixture()
        try Self.scriptSuccess(fixture)
        #expect(await Self.run(fixture) == 0)
        #expect(fixture.stdout == "created /Users/tester/Vault.sparsebundle\nwrote \(Self.configuration)\n")
        #expect(fixture.stderr.isEmpty == true)
        #expect(fixture.prompts == ["New passphrase: ", "Repeat passphrase: "])
        #expect(fixture.runner.calls.map(\.arguments.first) == ["create", "attach", "-n"])
        #expect(fixture.runner.calls.last?.arguments == ["-n", "/usr/bin/mdutil", "-i", "off", Self.mountPoint])
        #expect(fixture.fileSystem.permissions(at: URL(filePath: Self.mountPoint)) == 0o700)
        #expect(fixture.arbitrator.calls == [.unmount("disk9s1"), .eject("disk8")])
        #expect(fixture.umasks == [0o077])
        #expect(fixture.fileSystem.text(at: CLIFixture.configurationURL) == "name = Vault\nimage = /Users/tester/Vault.sparsebundle\n")
    }

    @Test func nameBecomesTheVolumeName() async throws {
        let fixture = try Self.fixture()
        try Self.scriptSuccess(fixture)
        #expect(await Self.run(fixture, ["Keys", "--image", "/Users/tester/Keys.sparsebundle"]) == 0)
        let arguments = try #require(fixture.runner.calls.first?.arguments)
        let index = try #require(arguments.firstIndex(of: "-volname"))
        #expect(arguments[index + 1] == "Keys")
    }

    @Test(arguments: [
        ("/Volumes/Data/Keys.sparsebundle", "/Volumes/Data/Keys.sparsebundle"),
        ("~/Keys.sparsebundle", "/Users/tester/Keys.sparsebundle"),
        ("keys.sparsebundle", "/Users/tester/work/keys.sparsebundle"),
        ("../other/keys.sparsebundle", "/Users/tester/other/keys.sparsebundle")
    ])
    func imagePathsAreMadeAbsolute(argument: String, path: String) async throws {
        let fixture = try Self.fixture()
        try Self.scriptSuccess(fixture)
        #expect(await Self.run(fixture, ["Keys", "--image", argument]) == 0)
        #expect(fixture.runner.calls.first?.arguments.last == path)
        #expect(fixture.fileSystem.text(at: CLIFixture.configurationURL) == "name = Keys\nimage = \(path)\n")
    }

    @Test(arguments: [
        ("~/mnt/keys", "/Users/tester/mnt/keys"),
        ("/Users/tester/vault", "/Users/tester/vault"),
        ("mnt", "/Users/tester/work/mnt")
    ])
    func mountIsUsedAndWrittenToTheConfiguration(argument: String, path: String) async throws {
        let fixture = try Self.fixture()
        try Self.scriptSuccess(fixture)
        #expect(await Self.run(fixture, ["Vault", "--image", "~/Vault.sparsebundle", "--mount", argument]) == 0)
        let attach = try #require(fixture.runner.calls.dropFirst().first?.arguments)
        let index = try #require(attach.firstIndex(of: "-mountpoint"))
        #expect(attach[index + 1] == path)
        #expect(fixture.fileSystem.directoryExists(at: URL(filePath: path)) == true)
        #expect(fixture.fileSystem.text(at: CLIFixture.configurationURL) == "name = Vault\nimage = /Users/tester/Vault.sparsebundle\nmount = \(path)\n")
    }

    @Test func everySettingIsWrittenIntoTheExistingConfiguration() async throws {
        let fixture = try Self.fixture()
        fixture.fileSystem.addFile(at: CLIFixture.configurationURL, text: "# my vault\nname = Old\ntimeout = 5\n")
        try Self.scriptSuccess(fixture)
        #expect(await Self.run(fixture, ["Keys", "--image", "~/Keys.sparsebundle", "--mount", "~/Keys", "--timeout", "30"]) == 0)
        let expected = "# my vault\nname = Keys\ntimeout = 30\nimage = /Users/tester/Keys.sparsebundle\nmount = /Users/tester/Keys\n"
        #expect(fixture.fileSystem.text(at: CLIFixture.configurationURL) == expected)
    }

    @Test func interactiveSudoMayPrompt() async throws {
        let fixture = try Self.fixture(interactive: true)
        try Self.scriptSuccess(fixture)
        #expect(await Self.run(fixture) == 0)
        #expect(fixture.runner.calls.last?.arguments == ["/usr/bin/mdutil", "-i", "off", Self.mountPoint])
    }

    @Test func failedSpotlightCommandOnlyWarns() async throws {
        let fixture = try Self.fixture()
        try Self.scriptSuccess(fixture, spotlightStatus: 1)
        #expect(await Self.run(fixture) == 0)
        #expect(fixture.stderr == "vault: could not turn off Spotlight indexing; run: sudo mdutil -i off \"/Users/tester/mnt\"\n")
    }

    @Test func unmountedImageSkipsSpotlight() async throws {
        let fixture = try Self.fixture()
        try Self.scriptSuccess(fixture, mounted: false)
        #expect(await Self.run(fixture) == 0)
        #expect(fixture.runner.calls.count == 2)
    }

    @Test func invalidConfigurationExitsWith78BeforeAnythingElse() async throws {
        let fixture = try Self.fixture()
        fixture.fileSystem.addFile(at: CLIFixture.configurationURL, text: "timeout = 0")
        #expect(await Self.run(fixture) == 78)
        #expect(fixture.stderr == "vault: vault.conf line 1: timeout must be an integer from 1 to 1440\n")
        #expect(fixture.umasks == [0o077])
        #expect(fixture.prompts.isEmpty == true)
    }

    @Test func existingImageIsKept() async throws {
        let fixture = try Self.fixture()
        fixture.fileSystem.addFile(at: CLIFixture.imageURL, text: "")
        #expect(await Self.run(fixture) == 1)
        #expect(fixture.stderr == "vault: /Users/tester/Vault.sparsebundle already exists\n")
        #expect(fixture.runner.calls.isEmpty == true)
        #expect(fixture.fileSystem.text(at: CLIFixture.configurationURL) == nil)
    }

    @Test func differentPassphrasesCreateNothing() async throws {
        let fixture = try Self.fixture(passphrases: ["one", "two"])
        #expect(await Self.run(fixture) == 1)
        #expect(fixture.stderr == "vault: passphrases do not match\n")
        #expect(fixture.runner.calls.isEmpty == true)
    }

    @Test(arguments: [0, 1])
    func unreadablePassphraseCreatesNothing(failingRead: Int) async throws {
        var inputs: [Result<[UInt8], PassphraseInputError>] = [.success(Array("test-passphrase".utf8)), .success(Array("test-passphrase".utf8))]
        inputs[failingRead] = .failure(.empty)
        let fixture = CLIFixture(inputs: inputs)
        #expect(await Self.run(fixture) == 1)
        #expect(fixture.stderr == "vault: empty passphrase\n")
        #expect(fixture.runner.calls.isEmpty == true)
    }

    @Test func createFailureIsReported() async throws {
        let fixture = try Self.fixture()
        fixture.runner.enqueue(status: 1, stderr: "hdiutil: create failed - Permission denied\n")
        #expect(await Self.run(fixture) == 1)
        #expect(fixture.stderr == "vault: hdiutil: hdiutil: create failed - Permission denied\n")
    }

    @Test func restrictFailureDetachesAgain() async throws {
        let fixture = try Self.fixture()
        try Self.scriptSuccess(fixture)
        fixture.fileSystem.failSettingPermissions(at: URL(filePath: Self.mountPoint), message: "Operation not permitted")
        #expect(await Self.run(fixture) == 1)
        #expect(fixture.stderr == "vault: internal error: Operation not permitted\n")
        #expect(fixture.arbitrator.calls == [.unmount("disk9s1"), .eject("disk8")])
    }

    @Test func detachFailureIsReported() async throws {
        let fixture = try Self.fixture()
        try Self.scriptSuccess(fixture)
        fixture.arbitrator.setEject(.result(.dissented(status: 42)), for: "disk8")
        #expect(await Self.run(fixture) == 1)
        #expect(fixture.stderr == "vault: disk arbitration error 0x0000002a\n")
        #expect(fixture.stdout.isEmpty == true)
    }

    @Test func unwritableConfigurationIsReported() async throws {
        let fixture = try Self.fixture()
        fixture.fileSystem.failWriting(at: CLIFixture.configurationURL, message: "Permission denied")
        try Self.scriptSuccess(fixture)
        #expect(await Self.run(fixture) == 1)
        #expect(fixture.stdout == "created /Users/tester/Vault.sparsebundle\n")
        #expect(fixture.stderr == "vault: the image was created, but \(Self.configuration) could not be written: Permission denied\n")
    }

    @Test(arguments: [
        ([String](), "Missing expected argument '<name>'"),
        (["Vault"], "Missing expected argument '--image <image>'"),
        (["", "--image", "~/V.sparsebundle"], "NAME must not be empty"),
        (["a/b", "--image", "~/V.sparsebundle"], "NAME must not contain / or :"),
        (["a:b", "--image", "~/V.sparsebundle"], "NAME must not contain / or :"),
        (["a\nb", "--image", "~/V.sparsebundle"], "NAME must not contain a line break"),
        (["Vault", "--image", "/Users/tester/Keys.dmg"], "--image must end in .sparsebundle"),
        (["Vault", "--image", "/Users/tester/a\nb.sparsebundle"], "--image must not contain a line break"),
        (["Vault", "--image", "~/V.sparsebundle", "--mount", ""], "--mount must not be empty"),
        (["Vault", "--image", "~/V.sparsebundle", "--mount", "/Users/tester/a\nb"], "--mount must not contain a line break"),
        (["Vault", "--image", "~/V.sparsebundle", "--timeout", "0"], "--timeout must be an integer from 1 to 1440"),
        (["Vault", "--image", "~/V.sparsebundle", "--timeout", "1441"], "--timeout must be an integer from 1 to 1440")
    ])
    func invalidArgumentsAreUsageErrors(arguments: [String], message: String) async throws {
        let fixture = try Self.fixture()
        #expect(await Self.run(fixture, arguments) == 64)
        #expect(fixture.stderr.contains(message) == true)
        #expect(fixture.runner.calls.isEmpty == true)
    }
}
