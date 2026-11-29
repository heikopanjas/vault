import Foundation
import IOKit.pwr_mgt
import VaultKit
import os

/// Lets one system sleep proceed. Only the first `allow()` reaches IOKit.
final class PowerChangeAcknowledgement: PowerAcknowledging {
    private let rootPort: io_connect_t
    private let notificationID: Int
    private let allowed = OSAllocatedUnfairLock(initialState: false)

    init(rootPort: io_connect_t, notificationID: Int) {
        self.rootPort = rootPort
        self.notificationID = notificationID
    }

    var isAllowed: Bool {
        return self.allowed.withLock { $0 }
    }

    func allow() -> Void {
        let isFirst = self.allowed.withLock { allowed in
            let isFirst = allowed == false
            allowed = true
            return isFirst
        }
        if isFirst == true {
            _ = IOAllowPowerChange(self.rootPort, self.notificationID)
        }
    }
}
