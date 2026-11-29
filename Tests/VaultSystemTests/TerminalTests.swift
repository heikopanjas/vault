import Darwin
import Testing
import VaultSystem

@Suite struct TerminalTests {
    @Test func pseudoTerminalIsInteractive() throws {
        var primary: Int32 = 0
        var secondary: Int32 = 0
        try #require(openpty(&primary, &secondary, nil, nil, nil) == 0)
        defer {
            close(primary)
            close(secondary)
        }
        #expect(Terminal.isInteractive(fileDescriptor: secondary) == true)
    }

    @Test func pipeIsNotInteractive() {
        var descriptors: [Int32] = [0, 0]
        pipe(&descriptors)
        defer {
            close(descriptors[0])
            close(descriptors[1])
        }
        #expect(Terminal.isInteractive(fileDescriptor: descriptors[0]) == false)
        _ = Terminal.isInteractive()
    }
}
