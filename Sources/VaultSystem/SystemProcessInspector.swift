import Darwin
import Foundation
import VaultKit

/// `ProcessInspecting` over libproc.
public struct SystemProcessInspector: ProcessInspecting {
    public init() {}

    public var currentPID: Int32 {
        return getpid()
    }

    public func pids(usingVolumeAt path: String) -> [Int32] {
        // Every process on the system is an upper bound for those using the volume.
        var pids = [Int32](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let bytes = pids.withUnsafeMutableBytes { buffer in
            return proc_listpidspath(UInt32(PROC_ALL_PIDS), 0, path, UInt32(PROC_LISTPIDSPATH_PATH_IS_VOLUME), buffer.baseAddress, Int32(buffer.count))
        }
        return pids.prefix(Int(max(bytes, 0)) / MemoryLayout<Int32>.stride).filter { $0 > 0 }
    }

    public func name(of pid: Int32) -> String? {
        var buffer = [UInt8](repeating: 0, count: 2 * Int(MAXCOMLEN) + 1)
        let length = proc_name(pid, &buffer, UInt32(buffer.count))
        if length <= 0 {
            return nil
        }
        return String(decoding: buffer.prefix(Int(length)), as: UTF8.self)
    }
}
