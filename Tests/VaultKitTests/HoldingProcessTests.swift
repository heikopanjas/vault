import Foundation
import Testing
import VaultKit

@Suite struct HoldingProcessTests {
    @Test func roundTripsThroughJSON() throws {
        let holder = HoldingProcess(pid: 812, name: "Terminal")
        let decoded = try JSONDecoder().decode(HoldingProcess.self, from: JSONEncoder().encode(holder))
        #expect(decoded == holder)
    }
}
