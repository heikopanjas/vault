import Foundation
import VaultKit

/// A `ProcessInspecting` that answers from fixed tables.
public struct FakeProcessInspector: ProcessInspecting {
    public let currentPID: Int32
    private let pidsByPath: [String: [Int32]]
    private let namesByPID: [Int32: String]

    public init(currentPID: Int32 = 4242, pidsByPath: [String: [Int32]] = [:], namesByPID: [Int32: String] = [:]) {
        self.currentPID = currentPID
        self.pidsByPath = pidsByPath
        self.namesByPID = namesByPID
    }

    public func pids(usingVolumeAt path: String) -> [Int32] {
        return self.pidsByPath[path] ?? []
    }

    public func name(of pid: Int32) -> String? {
        return self.namesByPID[pid]
    }
}
