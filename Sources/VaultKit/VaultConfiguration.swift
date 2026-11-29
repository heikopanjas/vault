import Foundation

/// The settings shared by `vault-agent` and the `vault` CLI, read from `vault.conf` (spec section 4).
public struct VaultConfiguration: Sendable, Equatable {
    /// A setting in `vault.conf`. Keys starting with `test_` exist only when test keys are allowed.
    private enum Key: String {
        case name
        case image
        case mount
        case timeout
        case testTimeoutSeconds = "test_timeout_seconds"
        case testRetrySeconds = "test_retry_seconds"
    }

    /// The name of a vault whose configuration sets none; also the default volume name.
    public static let defaultName = "Vault"
    private static let defaultTimeoutMinutes = 15
    private static let defaultBusyRetrySeconds = 60
    /// The valid values of `timeout`, and of the `--timeout` options, in minutes.
    public static let timeoutMinutesRange = 1 ... 1440
    private static let testSecondsRange = 1 ... 3600

    /// The vault's name, which `open`, `close` and `status` accept as an argument; also the volume name.
    public var name: String
    /// The sparse bundle, absolute and with `~` expanded.
    public var imageURL: URL
    /// The mount point, or `nil` to let macOS choose one.
    public var mountPoint: URL?
    /// The session length: `timeout`, or `test_timeout_seconds` when test keys are allowed.
    public var timeout: Duration
    /// The wait before a busy close is retried: 60 s, or `test_retry_seconds` when test keys are allowed.
    public var busyRetryInterval: Duration

    public init(name: String, imageURL: URL, mountPoint: URL?, timeout: Duration, busyRetryInterval: Duration) {
        self.name = name
        self.imageURL = imageURL
        self.mountPoint = mountPoint
        self.timeout = timeout
        self.busyRetryInterval = busyRetryInterval
    }

    /// The configuration used when `vault.conf` does not exist.
    public static func defaults(home: URL) -> VaultConfiguration {
        return VaultConfiguration(
            name: Self.defaultName,
            imageURL: home.appending(path: "Vault.sparsebundle"),
            mountPoint: nil,
            timeout: .seconds(Self.defaultTimeoutMinutes * 60),
            busyRetryInterval: .seconds(Self.defaultBusyRetrySeconds)
        )
    }

    /// The location of `vault.conf`: `VAULT_CONFIG` when set and non-empty, else `~/.config/vault/vault.conf`.
    public static func fileURL(environment: [String: String], home: URL) -> URL {
        if let override = environment["VAULT_CONFIG"] {
            if override.isEmpty == false {
                return URL(filePath: override)
            }
        }
        return home.appending(path: ".config/vault/vault.conf")
    }

    /// Reads and parses `vault.conf`; a missing file gives the defaults.
    public static func load(environment: [String: String], fileSystem: any FileSystem, allowTestKeys: Bool) throws(ConfigurationError) -> VaultConfiguration {
        let text = try Self.loadText(environment: environment, fileSystem: fileSystem)
        return try Self.parse(text, home: fileSystem.homeDirectory, allowTestKeys: allowTestKeys)
    }

    /// The text of `vault.conf`, or an empty text when the file does not exist.
    public static func loadText(environment: [String: String], fileSystem: any FileSystem) throws(ConfigurationError) -> String {
        let url = Self.fileURL(environment: environment, home: fileSystem.homeDirectory)
        if fileSystem.fileExists(at: url) == false {
            return ""
        }
        let data: Data
        do {
            data = try fileSystem.readFile(at: url)
        }
        catch {
            throw ConfigurationError(line: nil, message: "cannot read \(url.path(percentEncoded: false)): \(error.message)")
        }
        if let text = String(data: data, encoding: .utf8) {
            return text
        }
        throw ConfigurationError(line: nil, message: "\(url.path(percentEncoded: false)) is not valid UTF-8")
    }

    /// The text with each setting applied: a line that sets the key is replaced, a key not yet set is appended.
    /// Comments and all other lines stay as they are. `init` writes the result back to `vault.conf`.
    public static func updatedText(_ text: String, setting settings: [(key: String, value: String)]) -> String {
        var pending = settings
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        if lines.last == "" {
            lines.removeLast()
        }
        for index in lines.indices {
            let key = Self.settingKey(in: lines[index])
            if let position = pending.firstIndex(where: { $0.key == key }) {
                let setting = pending.remove(at: position)
                lines[index] = "\(setting.key) = \(setting.value)"
            }
        }
        lines += pending.map { "\($0.key) = \($0.value)" }
        return lines.joined(separator: "\n") + "\n"
    }

    /// The key a line sets, or `nil` for a comment or a line without `=`.
    private static func settingKey(in line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("#") == true {
            return nil
        }
        if let separator = trimmed.firstIndex(of: "=") {
            return trimmed[..<separator].trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    /// Parses the text of `vault.conf`. Fails on the first invalid line.
    public static func parse(_ text: String, home: URL, allowTestKeys: Bool) throws(ConfigurationError) -> VaultConfiguration {
        var configuration = Self.defaults(home: home)
        var testTimeout: Duration?
        var firstLines: [Key: Int] = [:]
        for (index, rawLine) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let lineNumber = index + 1
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty == true {
                continue
            }
            if line.hasPrefix("#") == true {
                continue
            }
            let (key, value) = try Self.setting(in: line, lineNumber: lineNumber, allowTestKeys: allowTestKeys)
            if let firstLine = firstLines[key] {
                throw ConfigurationError(line: lineNumber, message: "\(key.rawValue) is already set on line \(firstLine)")
            }
            firstLines[key] = lineNumber
            switch key {
                case .name:
                    if let problem = Self.nameProblem(value) {
                        throw ConfigurationError(line: lineNumber, message: "name \(problem)")
                    }
                    configuration.name = value
                case .image:
                    configuration.imageURL = try Self.imageURL(from: value, lineNumber: lineNumber, home: home)
                case .mount:
                    configuration.mountPoint = try Self.absoluteURL(from: value, key: key, lineNumber: lineNumber, home: home)
                case .timeout:
                    let minutes = try Self.integer(from: value, key: key, lineNumber: lineNumber, range: Self.timeoutMinutesRange)
                    configuration.timeout = .seconds(minutes * 60)
                case .testTimeoutSeconds:
                    let seconds = try Self.integer(from: value, key: key, lineNumber: lineNumber, range: Self.testSecondsRange)
                    testTimeout = .seconds(seconds)
                case .testRetrySeconds:
                    let seconds = try Self.integer(from: value, key: key, lineNumber: lineNumber, range: Self.testSecondsRange)
                    configuration.busyRetryInterval = .seconds(seconds)
            }
        }
        // test_timeout_seconds replaces timeout wherever either appears in the file.
        if let testTimeout {
            configuration.timeout = testTimeout
        }
        return configuration
    }

    /// Why a vault name is not usable, or `nil` when it is. A name becomes the volume name and, without a mount
    /// point, the last part of `/Volumes/<name>`, so it may not be empty or contain `/`, `:` or a line break.
    public static func nameProblem(_ name: String) -> String? {
        if name.isEmpty == true {
            return "must not be empty"
        }
        if name.contains("/") == true || name.contains(":") == true {
            return "must not contain / or :"
        }
        if name.contains("\n") == true {
            return "must not contain a line break"
        }
        return nil
    }

    /// Splits a non-blank, non-comment line into a known key and its non-empty value.
    private static func setting(in line: String, lineNumber: Int, allowTestKeys: Bool) throws(ConfigurationError) -> (Key, String) {
        guard let separator = line.firstIndex(of: "=") else {
            throw ConfigurationError(line: lineNumber, message: "expected a line of the form key = value")
        }
        let name = line[..<separator].trimmingCharacters(in: .whitespaces)
        let value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces)
        let key = try Self.key(named: name, lineNumber: lineNumber, allowTestKeys: allowTestKeys)
        if value.isEmpty == true {
            throw ConfigurationError(line: lineNumber, message: "\(name) has no value")
        }
        return (key, value)
    }

    /// The key with this name. `test_` keys are unknown unless test keys are allowed.
    private static func key(named name: String, lineNumber: Int, allowTestKeys: Bool) throws(ConfigurationError) -> Key {
        let unknown = ConfigurationError(line: lineNumber, message: "unknown key \"\(name)\"")
        if let key = Key(rawValue: name) {
            if key.rawValue.hasPrefix("test_") == false {
                return key
            }
            if allowTestKeys == true {
                return key
            }
        }
        throw unknown
    }

    private static func imageURL(from value: String, lineNumber: Int, home: URL) throws(ConfigurationError) -> URL {
        let url = try Self.absoluteURL(from: value, key: .image, lineNumber: lineNumber, home: home)
        if value.hasSuffix(".sparsebundle") == false {
            throw ConfigurationError(line: lineNumber, message: "image must end in .sparsebundle")
        }
        return url
    }

    /// Expands a leading `~/` to the home directory and requires an absolute path.
    private static func absoluteURL(from value: String, key: Key, lineNumber: Int, home: URL) throws(ConfigurationError) -> URL {
        if value.hasPrefix("~/") == true {
            return home.appending(path: String(value.dropFirst(2)))
        }
        if value.hasPrefix("/") == false {
            throw ConfigurationError(line: lineNumber, message: "\(key.rawValue) must be an absolute path or start with ~/")
        }
        return URL(filePath: value)
    }

    private static func integer(from value: String, key: Key, lineNumber: Int, range: ClosedRange<Int>) throws(ConfigurationError) -> Int {
        if let number = Int(value) {
            if range.contains(number) == true {
                return number
            }
        }
        throw ConfigurationError(line: lineNumber, message: "\(key.rawValue) must be an integer from \(range.lowerBound) to \(range.upperBound)")
    }
}
