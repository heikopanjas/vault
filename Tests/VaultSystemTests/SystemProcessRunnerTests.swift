import Foundation
import Testing
import VaultKit
import VaultSystem

@Suite struct SystemProcessRunnerTests {
    private static func passphrase(_ text: String) -> Passphrase {
        var bytes = Array(text.utf8)
        return Passphrase(consumingZeroing: &bytes)
    }

    @Test func catEchoesThePassphraseAndOneNUL() async throws {
        let result = try await SystemProcessRunner().run(URL(filePath: "/bin/cat"), arguments: [], passphrase: Self.passphrase("test-passphrase"), timeout: .seconds(2))
        #expect(result.status == 0)
        #expect(result.stdout == Data("test-passphrase".utf8) + Data([0]))
    }

    @Test func falseReturnsStatusOne() async throws {
        let result = try await SystemProcessRunner().run(URL(filePath: "/usr/bin/false"), arguments: [], timeout: .seconds(2))
        #expect(result.status == 1)
    }

    @Test func outputAndArgumentsArePassedThrough() async throws {
        let result = try await SystemProcessRunner().run(URL(filePath: "/bin/sh"), arguments: ["-c", "echo out; echo \"$0\" >&2", "has \"quotes\""], timeout: .seconds(2))
        #expect(String(decoding: result.stdout, as: UTF8.self) == "out\n")
        #expect(String(decoding: result.stderr, as: UTF8.self) == "has \"quotes\"\n")
    }

    @Test func childThatIgnoresStdinDoesNotRaiseSIGPIPE() async throws {
        let result = try await SystemProcessRunner().run(URL(filePath: "/usr/bin/true"), arguments: [], passphrase: Self.passphrase("unread"), timeout: .seconds(2))
        #expect(result.status == 0)
    }

    @Test func missingExecutableFailsToLaunch() async {
        await #expect {
            try await SystemProcessRunner().run(URL(filePath: "/nonexistent/tool"), arguments: [], timeout: .seconds(2))
        } throws: { error in
            guard case .launchFailed = error as? ProcessLaunchError else {
                return false
            }
            return true
        }
    }

    @Test func timeoutTerminatesTheProcess() async throws {
        let marker = "5.\(Int.random(in: 100_000 ... 999_999))"
        let started = ContinuousClock.now
        await #expect(throws: ProcessLaunchError.timedOut) {
            try await SystemProcessRunner().run(URL(filePath: "/bin/sleep"), arguments: [marker], timeout: .milliseconds(100))
        }
        #expect(ContinuousClock.now - started < .seconds(2))
        let search = try await SystemProcessRunner().run(URL(filePath: "/usr/bin/pgrep"), arguments: ["-f", "sleep \(marker)"], timeout: .seconds(2))
        #expect(search.status == 1)
    }
}
