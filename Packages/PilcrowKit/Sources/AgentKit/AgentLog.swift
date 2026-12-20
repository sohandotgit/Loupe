#if canImport(os)
import os
#endif

/// Logs agent failures to the unified log on Apple platforms; the core tests also run on Linux.
enum AgentLog {
    #if canImport(os)
    private static let logger = Logger(subsystem: "com.sohanprakash.Pilcrow", category: "Agent")
    #endif

    static func error(_ message: String) {
        #if canImport(os)
        logger.error("\(message, privacy: .public)")
        #endif
    }
}
