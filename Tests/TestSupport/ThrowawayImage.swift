import Foundation
import VaultKit
import VaultSystem

/// A small encrypted image made with real `hdiutil` in a fresh temp directory, mounted only inside that directory.
/// `ThrowawayImage.with` always detaches and deletes it, also when the body throws.
public final class ThrowawayImage: Sendable {
    public static let passphraseText = "test-passphrase"

    public let directory: URL
    public let imageURL: URL
    public let mountPoint: URL
    private let images = HdiutilDiskImages(runner: SystemProcessRunner())

    private init(directory: URL) {
        self.directory = directory
        self.imageURL = directory.appending(path: "test.sparsebundle")
        self.mountPoint = directory.appending(path: "mnt")
    }

    /// Creates an image, runs `body` with it, then detaches and deletes it whatever happens.
    public static func with<R: Sendable>(_ body: (ThrowawayImage) async throws -> R) async throws -> R {
        let directory = FileManager.default.temporaryDirectory.appending(path: "vault-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory.appending(path: "mnt"), withIntermediateDirectories: true)
        let image = ThrowawayImage(directory: directory)
        do {
            try await image.images.create(at: image.imageURL, volumeName: "Vault", passphrase: Self.passphrase())
            let result = try await body(image)
            await image.cleanUp()
            return result
        }
        catch {
            await image.cleanUp()
            throw error
        }
    }

    public static func passphrase() -> Passphrase {
        var bytes = Array(Self.passphraseText.utf8)
        return Passphrase(consumingZeroing: &bytes)
    }

    /// Attaches the image with its volume mounted at `mountPoint`, or attached without mounting.
    public func attach(mounted: Bool = true) async throws -> AttachedImage {
        if mounted == true {
            return try await self.images.attach(self.imageURL, mountPoint: self.mountPoint, passphrase: Self.passphrase())
        }
        let result = try await SystemProcessRunner().run(
            URL(filePath: "/usr/bin/hdiutil"),
            arguments: ["attach", "-plist", "-owners", "on", "-stdinpass", "-nomount", self.imageURL.path(percentEncoded: false)],
            passphrase: Self.passphrase(),
            timeout: .seconds(60)
        )
        return try AttachedImage.decodeAttach(result.stdout, imagePath: self.imageURL)
    }

    /// This image as `hdiutil info` currently reports it, or `nil` when it is not attached.
    public func currentlyAttached() async throws -> AttachedImage? {
        let resolved = self.imageURL.resolvingSymlinksInPath().path(percentEncoded: false)
        return try await self.images.attached().first { $0.imagePath.resolvingSymlinksInPath().path(percentEncoded: false) == resolved }
    }

    /// Detaches the image if it is attached: plain `hdiutil detach`, retried for 5 s because file watchers such as
    /// Spotlight or Hazel briefly hold new volumes, then `-force` as a last resort, so no test leaves an image behind.
    public func detachIfAttached() async -> Void {
        for attempt in 0 ..< 11 {
            guard let attached = try? await self.currentlyAttached() else {
                return
            }
            var arguments = ["detach", attached.wholeDisk]
            if attempt == 10 {
                arguments.append("-force")
            }
            _ = try? await SystemProcessRunner().run(URL(filePath: "/usr/bin/hdiutil"), arguments: arguments, timeout: .seconds(30))
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    private func cleanUp() async -> Void {
        await self.detachIfAttached()
        try? FileManager.default.removeItem(at: self.directory)
    }
}
