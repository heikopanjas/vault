import Darwin
import Foundation

/// Facts about the process's terminal.
public enum Terminal {
    /// Whether the file descriptor is a terminal, which decides between the terminal and the stream reader.
    public static func isInteractive(fileDescriptor: Int32 = STDIN_FILENO) -> Bool {
        return isatty(fileDescriptor) == 1
    }
}
