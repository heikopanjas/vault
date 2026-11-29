import Foundation
import VaultKit
import os

/// A `DiskImages` with scripted results that records every call and the passphrase bytes it receives.
public final class FakeDiskImages: DiskImages {
    /// One recorded call.
    public enum Call: Sendable, Equatable {
        case create(image: URL, volumeName: String, passphrase: [UInt8])
        case attach(image: URL, mountPoint: URL?, passphrase: [UInt8])
        case attached
    }

    private struct State: Sendable {
        var createResults: [Result<Void, VaultError>] = []
        var attachResults: [Result<AttachedImage, VaultError>] = []
        var attachedResults: [Result<[AttachedImage], VaultError>] = []
        /// Answers `attached()` once the scripted results are used up.
        var currentlyAttached: [AttachedImage] = []
        var calls: [Call] = []
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    public init() {}

    public var calls: [Call] {
        return self.state.withLock { $0.calls }
    }

    public func enqueueCreate(_ result: Result<Void, VaultError>) -> Void {
        self.state.withLock { $0.createResults.append(result) }
    }

    public func enqueueAttach(_ result: Result<AttachedImage, VaultError>) -> Void {
        self.state.withLock { $0.attachResults.append(result) }
    }

    public func enqueueAttached(_ result: Result<[AttachedImage], VaultError>) -> Void {
        self.state.withLock { $0.attachedResults.append(result) }
    }

    /// Sets what `attached()` reports when no scripted result is queued.
    public func setCurrentlyAttached(_ images: [AttachedImage]) -> Void {
        self.state.withLock { $0.currentlyAttached = images }
    }

    public func create(at image: URL, volumeName: String, passphrase: borrowing Passphrase) async throws(VaultError) -> Void {
        let bytes = passphrase.withBytes { Array($0) }
        let result: Result<Void, VaultError> = self.state.withLock { state in
            state.calls.append(.create(image: image, volumeName: volumeName, passphrase: bytes))
            if state.createResults.isEmpty == true {
                return .success(())
            }
            return state.createResults.removeFirst()
        }
        try result.get()
    }

    public func attach(_ image: URL, mountPoint: URL?, passphrase: borrowing Passphrase) async throws(VaultError) -> AttachedImage {
        let bytes = passphrase.withBytes { Array($0) }
        let result: Result<AttachedImage, VaultError> = self.state.withLock { state in
            state.calls.append(.attach(image: image, mountPoint: mountPoint, passphrase: bytes))
            if state.attachResults.isEmpty == true {
                return .failure(.io("unscripted attach"))
            }
            return state.attachResults.removeFirst()
        }
        return try result.get()
    }

    public func attached() async throws(VaultError) -> [AttachedImage] {
        let result: Result<[AttachedImage], VaultError> = self.state.withLock { state in
            state.calls.append(.attached)
            if state.attachedResults.isEmpty == true {
                return .success(state.currentlyAttached)
            }
            return state.attachedResults.removeFirst()
        }
        return try result.get()
    }
}
