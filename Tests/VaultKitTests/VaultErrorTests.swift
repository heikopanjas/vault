import Testing
import VaultKit

@Suite struct VaultErrorTests {
    @Test func busyErrorsCompareTheirHolders() {
        let first = VaultError.busy([HoldingProcess(pid: 812, name: "Terminal")])
        let second = VaultError.busy([HoldingProcess(pid: 901, name: "ssh")])
        #expect(first != second)
    }
}
