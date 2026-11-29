import Foundation

/// `DiskImages` over `/usr/bin/hdiutil`: builds its argument lists and maps its results (spec 5.2).
public struct HdiutilDiskImages: DiskImages {
    private static let timeout: Duration = .seconds(60)

    private let runner: any ProcessRunning
    private let hdiutil: URL

    public init(runner: any ProcessRunning, hdiutil: URL = URL(filePath: "/usr/bin/hdiutil")) {
        self.runner = runner
        self.hdiutil = hdiutil
    }

    public func create(at image: URL, volumeName: String, passphrase: borrowing Passphrase) async throws(VaultError) -> Void {
        let arguments = [
            "create", "-type", "SPARSEBUNDLE", "-fs", "APFS", "-encryption", "AES-256", "-size", "1g", "-volname", volumeName, "-stdinpass", "-quiet",
            image.path(percentEncoded: false)
        ]
        let result = try await self.run(arguments, passphrase: passphrase)
        if result.status != 0 {
            throw Self.failure(result)
        }
    }

    public func attach(_ image: URL, mountPoint: URL?, passphrase: borrowing Passphrase) async throws(VaultError) -> AttachedImage {
        var arguments = ["attach", "-plist", "-owners", "on", "-stdinpass"]
        if let mountPoint {
            arguments += ["-mountpoint", mountPoint.path(percentEncoded: false)]
        }
        arguments.append(image.path(percentEncoded: false))
        let result = try await self.run(arguments, passphrase: passphrase)
        if result.status == 0 {
            return try AttachedImage.decodeAttach(result.stdout, imagePath: image)
        }
        if String(decoding: result.stderr, as: UTF8.self).lowercased().contains("authentication error") == true {
            throw VaultError.wrongPassphrase
        }
        throw Self.failure(result)
    }

    public func attached() async throws(VaultError) -> [AttachedImage] {
        let result = try await self.run(["info", "-plist"])
        if result.status != 0 {
            throw Self.failure(result)
        }
        return try AttachedImage.decodeInfo(result.stdout)
    }

    private func run(_ arguments: [String], passphrase: borrowing Passphrase) async throws(VaultError) -> ProcessResult {
        do {
            return try await self.runner.run(self.hdiutil, arguments: arguments, passphrase: passphrase, timeout: Self.timeout)
        }
        catch {
            throw Self.vaultError(for: error)
        }
    }

    private func run(_ arguments: [String]) async throws(VaultError) -> ProcessResult {
        do {
            return try await self.runner.run(self.hdiutil, arguments: arguments, timeout: Self.timeout)
        }
        catch {
            throw Self.vaultError(for: error)
        }
    }

    private static func vaultError(for error: ProcessLaunchError) -> VaultError {
        switch error {
            case .launchFailed(let message):
                return .io(message)
            case .timedOut:
                return .timedOut
        }
    }

    /// `hdiutilFailed` with the first non-empty stderr line, or the exit status when stderr is empty.
    private static func failure(_ result: ProcessResult) -> VaultError {
        let lines = String(decoding: result.stderr, as: UTF8.self).split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        let message = lines.first { $0.isEmpty == false } ?? "exited with status \(result.status)"
        return .hdiutilFailed(status: result.status, message: message)
    }
}
