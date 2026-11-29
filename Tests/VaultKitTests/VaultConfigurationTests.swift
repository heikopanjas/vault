import Foundation
import TestSupport
import Testing
import VaultKit

@Suite struct VaultConfigurationTests {
    private static let home = URL(filePath: "/Users/tester")

    /// One invalid file and the error it must produce.
    struct InvalidCase: CustomTestStringConvertible, Sendable {
        let text: String
        let line: Int
        let message: String

        var testDescription: String {
            return self.message
        }
    }

    private static let invalidCases: [InvalidCase] = [
        InvalidCase(text: "timeout = 5\ncolor = blue", line: 2, message: "unknown key \"color\""),
        InvalidCase(text: "timeout = 5\n\ntimeout = 6", line: 3, message: "timeout is already set on line 1"),
        InvalidCase(text: "# comment\ntimeout 5", line: 2, message: "expected a line of the form key = value"),
        InvalidCase(text: "timeout =", line: 1, message: "timeout has no value"),
        InvalidCase(text: "image = Vault.sparsebundle", line: 1, message: "image must be an absolute path or start with ~/"),
        InvalidCase(text: "name = Work/Home", line: 1, message: "name must not contain / or :"),
        InvalidCase(text: "timeout = 5\nname = a:b", line: 2, message: "name must not contain / or :"),
        InvalidCase(text: "mount = ~", line: 1, message: "mount must be an absolute path or start with ~/"),
        InvalidCase(text: "image = /Users/tester/Vault.dmg", line: 1, message: "image must end in .sparsebundle"),
        InvalidCase(text: "timeout = 0", line: 1, message: "timeout must be an integer from 1 to 1440"),
        InvalidCase(text: "timeout = -5", line: 1, message: "timeout must be an integer from 1 to 1440"),
        InvalidCase(text: "timeout = abc", line: 1, message: "timeout must be an integer from 1 to 1440"),
        InvalidCase(text: "timeout = 1.5", line: 1, message: "timeout must be an integer from 1 to 1440"),
        InvalidCase(text: "timeout = 1441", line: 1, message: "timeout must be an integer from 1 to 1440"),
        InvalidCase(text: "test_timeout_seconds = 0", line: 1, message: "test_timeout_seconds must be an integer from 1 to 3600"),
        InvalidCase(text: "test_retry_seconds = 3601", line: 1, message: "test_retry_seconds must be an integer from 1 to 3600")
    ]

    // MARK: Defaults and location

    @Test func defaultsUseTheHomeDirectory() {
        let configuration = VaultConfiguration.defaults(home: Self.home)
        #expect(configuration.name == "Vault")
        #expect(configuration.imageURL == URL(filePath: "/Users/tester/Vault.sparsebundle"))
        #expect(configuration.mountPoint == nil)
        #expect(configuration.timeout == .seconds(15 * 60))
        #expect(configuration.busyRetryInterval == .seconds(60))
    }

    @Test func fileURLDefaultsToTheConfigDirectory() {
        let url = VaultConfiguration.fileURL(environment: [:], home: Self.home)
        #expect(url == URL(filePath: "/Users/tester/.config/vault/vault.conf"))
    }

    @Test func fileURLHonorsVaultConfig() {
        let url = VaultConfiguration.fileURL(environment: ["VAULT_CONFIG": "/tmp/test/vault.conf"], home: Self.home)
        #expect(url == URL(filePath: "/tmp/test/vault.conf"))
    }

    @Test func fileURLIgnoresAnEmptyVaultConfig() {
        let url = VaultConfiguration.fileURL(environment: ["VAULT_CONFIG": ""], home: Self.home)
        #expect(url == URL(filePath: "/Users/tester/.config/vault/vault.conf"))
    }

    // MARK: Loading

    @Test func missingFileGivesDefaults() throws {
        let fileSystem = InMemoryFileSystem(homeDirectory: Self.home)
        let configuration = try VaultConfiguration.load(environment: [:], fileSystem: fileSystem, allowTestKeys: false)
        #expect(configuration == VaultConfiguration.defaults(home: Self.home))
    }

    @Test func loadReadsTheFileNamedByVaultConfig() throws {
        let fileSystem = InMemoryFileSystem(homeDirectory: Self.home)
        fileSystem.addFile(at: URL(filePath: "/tmp/test/vault.conf"), text: "timeout = 20\n")
        let configuration = try VaultConfiguration.load(environment: ["VAULT_CONFIG": "/tmp/test/vault.conf"], fileSystem: fileSystem, allowTestKeys: false)
        #expect(configuration.timeout == .seconds(20 * 60))
    }

    @Test func unreadableFileGivesAFileLevelError() {
        let fileSystem = InMemoryFileSystem(homeDirectory: Self.home)
        fileSystem.failReading(at: URL(filePath: "/Users/tester/.config/vault/vault.conf"), message: "Permission denied")
        let expected = ConfigurationError(line: nil, message: "cannot read /Users/tester/.config/vault/vault.conf: Permission denied")
        #expect(throws: expected) {
            try VaultConfiguration.load(environment: [:], fileSystem: fileSystem, allowTestKeys: false)
        }
    }

    @Test func nonUTF8FileGivesAFileLevelError() {
        let fileSystem = InMemoryFileSystem(homeDirectory: Self.home)
        fileSystem.addFile(at: URL(filePath: "/Users/tester/.config/vault/vault.conf"), contents: Data([0x74, 0xC3, 0x28]))
        let expected = ConfigurationError(line: nil, message: "/Users/tester/.config/vault/vault.conf is not valid UTF-8")
        #expect(throws: expected) {
            try VaultConfiguration.load(environment: [:], fileSystem: fileSystem, allowTestKeys: false)
        }
    }

    @Test func loadTextIsEmptyWithoutAFile() throws {
        let fileSystem = InMemoryFileSystem(homeDirectory: Self.home)
        #expect(try VaultConfiguration.loadText(environment: [:], fileSystem: fileSystem) == "")
    }

    @Test func loadTextReturnsTheFile() throws {
        let fileSystem = InMemoryFileSystem(homeDirectory: Self.home)
        fileSystem.addFile(at: URL(filePath: "/Users/tester/.config/vault/vault.conf"), text: "# mine\ntimeout = 5\n")
        #expect(try VaultConfiguration.loadText(environment: [:], fileSystem: fileSystem) == "# mine\ntimeout = 5\n")
    }

    @Test(arguments: [("Work", String?.none), ("", "must not be empty"), ("a/b", "must not contain / or :"), ("a:b", "must not contain / or :"), ("a\nb", "must not contain a line break")]
    )
    func namesAreChecked(name: String, problem: String?) {
        #expect(VaultConfiguration.nameProblem(name) == problem)
    }

    // MARK: Updating

    @Test func updatingAnEmptyTextAddsTheSettings() {
        let text = VaultConfiguration.updatedText("", setting: [(key: "image", value: "/Users/tester/Keys.sparsebundle"), (key: "timeout", value: "20")])
        #expect(text == "image = /Users/tester/Keys.sparsebundle\ntimeout = 20\n")
    }

    @Test func updatingReplacesSetKeysAndKeepsEverythingElse() {
        let original = "# my vault\n\n  image =  ~/Old.sparsebundle\nmount = ~/mnt\n# timeout = 3\ntimeout = 5\n"
        let text = VaultConfiguration.updatedText(original, setting: [(key: "timeout", value: "20"), (key: "image", value: "/Users/tester/New.sparsebundle")])
        #expect(text == "# my vault\n\nimage = /Users/tester/New.sparsebundle\nmount = ~/mnt\n# timeout = 3\ntimeout = 20\n")
    }

    @Test func updatingAppendsMissingKeysToATextWithoutAFinalNewline() throws {
        let text = VaultConfiguration.updatedText("mount = ~/mnt", setting: [(key: "timeout", value: "7")])
        #expect(text == "mount = ~/mnt\ntimeout = 7\n")
        #expect(try VaultConfiguration.parse(text, home: Self.home, allowTestKeys: false).timeout == .seconds(7 * 60))
    }

    // MARK: Parsing

    @Test func emptyTextGivesDefaults() throws {
        let configuration = try VaultConfiguration.parse("", home: Self.home, allowTestKeys: false)
        #expect(configuration == VaultConfiguration.defaults(home: Self.home))
    }

    @Test func everyKeyParses() throws {
        let text = """
            name = Work Keys
            image = /Volumes/Data/Keys.sparsebundle
            mount = /Users/tester/mnt/vault
            timeout = 20
            test_timeout_seconds = 2
            test_retry_seconds = 3
            """
        let configuration = try VaultConfiguration.parse(text, home: Self.home, allowTestKeys: true)
        let expected = VaultConfiguration(
            name: "Work Keys",
            imageURL: URL(filePath: "/Volumes/Data/Keys.sparsebundle"),
            mountPoint: URL(filePath: "/Users/tester/mnt/vault"),
            timeout: .seconds(2),
            busyRetryInterval: .seconds(3)
        )
        #expect(configuration == expected)
    }

    @Test func timeoutIsInMinutes() throws {
        let configuration = try VaultConfiguration.parse("timeout = 1440", home: Self.home, allowTestKeys: false)
        #expect(configuration.timeout == .seconds(1440 * 60))
    }

    @Test func testTimeoutReplacesTimeoutInEitherOrder() throws {
        let configuration = try VaultConfiguration.parse("test_timeout_seconds = 2\ntimeout = 20", home: Self.home, allowTestKeys: true)
        #expect(configuration.timeout == .seconds(2))
    }

    @Test func commentsBlankLinesAndWhitespaceAreIgnored() throws {
        let text = "# vault settings\n\n   # indented comment\n\t timeout\t=\t 30  \r\n   \nimage=~/Keys/Vault.sparsebundle\n"
        let configuration = try VaultConfiguration.parse(text, home: Self.home, allowTestKeys: false)
        #expect(configuration.timeout == .seconds(30 * 60))
        #expect(configuration.imageURL == URL(filePath: "/Users/tester/Keys/Vault.sparsebundle"))
    }

    @Test func tildeExpandsForImageAndMount() throws {
        let configuration = try VaultConfiguration.parse("image = ~/Keys/Vault.sparsebundle\nmount = ~/mnt", home: Self.home, allowTestKeys: false)
        #expect(configuration.imageURL == URL(filePath: "/Users/tester/Keys/Vault.sparsebundle"))
        #expect(configuration.mountPoint == URL(filePath: "/Users/tester/mnt"))
    }

    @Test func valuesAreTakenLiterally() throws {
        let configuration = try VaultConfiguration.parse("mount = /Users/tester/my \"vault\" = keys", home: Self.home, allowTestKeys: false)
        #expect(configuration.mountPoint == URL(filePath: "/Users/tester/my \"vault\" = keys"))
    }

    @Test(arguments: ["test_timeout_seconds = 2", "test_retry_seconds = 3"])
    func testKeysAreUnknownWhenNotAllowed(text: String) {
        let name = String(text.prefix { $0 != " " })
        #expect(throws: ConfigurationError(line: 1, message: "unknown key \"\(name)\"")) {
            try VaultConfiguration.parse(text, home: Self.home, allowTestKeys: false)
        }
    }

    @Test(arguments: Self.invalidCases)
    func invalidLinesGiveLineErrors(invalid: InvalidCase) {
        #expect(throws: ConfigurationError(line: invalid.line, message: invalid.message)) {
            try VaultConfiguration.parse(invalid.text, home: Self.home, allowTestKeys: true)
        }
    }
}
