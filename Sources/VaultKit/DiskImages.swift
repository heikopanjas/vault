import Foundation

/// Creating, attaching and listing disk images.
public protocol DiskImages: Sendable {
    func create(at image: URL, passphrase: borrowing Passphrase) async throws(VaultError) -> Void

    func attach(_ image: URL, mountPoint: URL?, passphrase: borrowing Passphrase) async throws(VaultError) -> AttachedImage

    func attached() async throws(VaultError) -> [AttachedImage]
}
