import Darwin
import Foundation
import TestSupport
import Testing
import VaultAgentCore
import VaultKit

/// `AgentRequestHandler` over the real adapters and a throwaway image (spec 11.7 case 5).
@Suite(.serialized) struct AgentEndToEndTests {
    /// Starts a live runtime whose configuration points at `image`, and returns its handler.
    private static func handler(for image: ThrowawayImage, extraLines: String = "") async throws -> AgentRequestHandler {
        let configuration = image.directory.appending(path: "vault.conf")
        let text = "image = \(image.imageURL.path(percentEncoded: false))\nmount = \(image.mountPoint.path(percentEncoded: false))\n\(extraLines)"
        try Data(text.utf8).write(to: configuration)
        let runtime = AgentRuntime.live(
            environment: ["VAULT_CONFIG": configuration.path(percentEncoded: false)],
            allowTestKeys: true,
            stopSignal: SIGUSR1,
            screenLockName: "com.panjas.vault.test.screenIsLocked.\(UUID().uuidString)"
        )
        return await runtime.start { _ in }
    }

    private static func send(_ request: AgentRequest, to handler: AgentRequestHandler, secret: Data = Data()) async throws -> AgentReply {
        return try AgentWire().reply(from: await handler.handle(AgentWire().packet(for: request, secret: secret)))
    }

    private static let secret = Data(ThrowawayImage.passphraseText.utf8)

    @Test func openStatusExtendAndClose() async throws {
        try await ThrowawayImage.with { image in
            let handler = try await Self.handler(for: image)
            let opened = try await Self.send(.open(timeoutMinutes: nil), to: handler, secret: Self.secret)
            guard case .opened(let session) = opened else {
                Issue.record("open replied \(opened)")
                return
            }
            #expect(URL(filePath: session.mountPoint).resolvingSymlinksInPath() == image.mountPoint.resolvingSymlinksInPath())
            #expect(try await Self.send(.status, to: handler) == .status(.open(session)))
            guard case .opened = try await Self.send(.extend(timeoutMinutes: nil), to: handler) else {
                Issue.record("extend did not reply opened")
                return
            }
            #expect(try await Self.send(.close, to: handler) == .closed)
            #expect(try await image.currentlyAttached() == nil)
        }
    }

    @Test func busyCloseWithAHeldFile() async throws {
        try await ThrowawayImage.with { image in
            let handler = try await Self.handler(for: image)
            guard case .opened = try await Self.send(.open(timeoutMinutes: nil), to: handler, secret: Self.secret) else {
                Issue.record("open failed")
                return
            }
            let file = image.mountPoint.appending(path: "held.txt")
            try Data("x".utf8).write(to: file)
            let handle = try FileHandle(forReadingFrom: file)
            let busy = try await Self.send(.close, to: handler)
            try handle.close()
            guard case .failure(.busy) = busy else {
                Issue.record("close with a held file replied \(busy)")
                return
            }
            #expect(try await Self.send(.close, to: handler) == .closed)
        }
    }

    @Test func autoCloseAfterTheTestTimeout() async throws {
        try await ThrowawayImage.with { image in
            let handler = try await Self.handler(for: image, extraLines: "test_timeout_seconds = 1\n")
            guard case .opened = try await Self.send(.open(timeoutMinutes: nil), to: handler, secret: Self.secret) else {
                Issue.record("open failed")
                return
            }
            let deadline = ContinuousClock.now + .seconds(5)
            while try await image.currentlyAttached() != nil, ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(100))
            }
            #expect(try await image.currentlyAttached() == nil)
            #expect(try await Self.send(.status, to: handler) == .status(.closed))
        }
    }

    @Test func wrongPassphraseIsReported() async throws {
        try await ThrowawayImage.with { image in
            let handler = try await Self.handler(for: image)
            #expect(try await Self.send(.open(timeoutMinutes: nil), to: handler, secret: Data("wrong".utf8)) == .failure(.wrongPassphrase))
        }
    }
}
