import Foundation
import Testing
import VaultKit

@Suite struct StatusFormatterTests {
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    private static func session(secondsLeft: TimeInterval) -> VaultSession {
        return VaultSession(imagePath: "/Users/tester/Vault.sparsebundle", mountPoint: "/Volumes/Vault", deadline: Self.now.addingTimeInterval(secondsLeft))
    }

    @Test func closed() {
        #expect(StatusFormatter.line(for: .closed, now: Self.now) == "closed")
    }

    @Test(arguments: [(59.0, 1), (61.0, 2), (0.0, 1), (-30.0, 1), (900.0, 15)])
    func openRoundsMinutesUp(secondsLeft: TimeInterval, minutes: Int) {
        let line = StatusFormatter.line(for: .open(Self.session(secondsLeft: secondsLeft)), now: Self.now)
        #expect(line == "open at /Volumes/Vault — auto-close in \(minutes) min")
    }

    @Test func closingWithHolders() {
        let holders = [HoldingProcess(pid: 812, name: "Terminal"), HoldingProcess(pid: 901, name: "ssh")]
        let line = StatusFormatter.line(for: .closing(Self.session(secondsLeft: 0), holders: holders), now: Self.now)
        #expect(line == "open at /Volumes/Vault — closing, in use by Terminal (812), ssh (901)")
    }

    @Test func closingWithoutHolders() {
        let line = StatusFormatter.line(for: .closing(Self.session(secondsLeft: 0), holders: []), now: Self.now)
        #expect(line == "open at /Volumes/Vault — closing, retrying")
    }
}
