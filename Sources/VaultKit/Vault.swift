import Foundation

/// The vault operations on the configured image, over the disk image, detach and file system ports (spec 5.2).
public struct Vault: Sendable {
    /// The volume name `init` uses without `--name`.
    public static let defaultVolumeName = "Vault"

    private let configuration: VaultConfiguration
    private let images: any DiskImages
    private let detacher: Detacher
    private let fileSystem: any FileSystem

    public init(configuration: VaultConfiguration, images: any DiskImages, detacher: Detacher, fileSystem: any FileSystem) {
        self.configuration = configuration
        self.images = images
        self.detacher = detacher
        self.fileSystem = fileSystem
    }

    public func imageExists() -> Bool {
        return self.fileSystem.fileExists(at: self.configuration.imageURL)
    }

    /// The attached image whose resolved path equals the configured image's resolved path, if any.
    public func attachedImage() async throws(VaultError) -> AttachedImage? {
        let target = self.resolvedPath(of: self.configuration.imageURL)
        return try await self.images.attached().first { self.resolvedPath(of: $0.imagePath) == target }
    }

    /// Creates the configured image with a volume of the given name. Throws `imageExists` when it is already there.
    public func create(volumeName: String, passphrase: borrowing Passphrase) async throws(VaultError) -> Void {
        if self.imageExists() == true {
            throw VaultError.imageExists(path: self.imagePath)
        }
        try await self.images.create(at: self.configuration.imageURL, volumeName: volumeName, passphrase: passphrase)
    }

    /// Attaches the configured image, creating the configured mount point first. Throws `notFound` without an image.
    public func attach(passphrase: borrowing Passphrase) async throws(VaultError) -> AttachedImage {
        if self.imageExists() == false {
            throw VaultError.notFound(path: self.imagePath)
        }
        if let mountPoint = self.configuration.mountPoint {
            do {
                try self.fileSystem.createDirectory(at: mountPoint)
            }
            catch {
                throw VaultError.io(error.message)
            }
        }
        return try await self.images.attach(self.configuration.imageURL, mountPoint: self.configuration.mountPoint, passphrase: passphrase)
    }

    /// Sets the mounted volume's root to mode 700. Does nothing when the image is not mounted.
    public func restrictMountPoint(_ image: AttachedImage) throws(VaultError) -> Void {
        guard let mountPoint = image.mountPoint else {
            return
        }
        do {
            try self.fileSystem.setPermissions(0o700, at: mountPoint)
        }
        catch {
            throw VaultError.io(error.message)
        }
    }

    public func detach(_ image: AttachedImage, timeout: Duration) async throws(VaultError) -> Void {
        try await self.detacher.detach(image, timeout: timeout)
    }

    private var imagePath: String {
        return self.configuration.imageURL.path(percentEncoded: false)
    }

    private func resolvedPath(of url: URL) -> String {
        return self.fileSystem.resolvingSymlinks(url).standardizedFileURL.path(percentEncoded: false)
    }
}
