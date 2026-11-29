import Foundation

/// The port for libproc: which processes hold files on a volume, and their names.
public protocol ProcessInspecting: Sendable {
    func pids(usingVolumeAt path: String) -> [Int32]

    func name(of pid: Int32) -> String?

    var currentPID: Int32 { get }
}
