import Foundation

/// A process that could not be started or did not finish in time.
public enum ProcessLaunchError: Error, Sendable, Equatable {
    case launchFailed(String)
    case timedOut
}
