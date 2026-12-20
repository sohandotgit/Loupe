import Foundation

/// Finds the `git` binary.
enum GitExecutable {
    /// Apps launched from the Finder get a minimal `PATH`, so common install locations are checked after it.
    ///
    /// `/usr/bin/git` comes last because it is a shim that needs the
    /// Command Line Tools.
    static func find(environment: [String: String], fileManager: FileManager = .default) -> URL? {
        let pathEntries = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let candidates = pathEntries + ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin"]
        for directory in candidates where !directory.isEmpty {
            let path = (directory as NSString).appendingPathComponent("git")
            if fileManager.isExecutableFile(atPath: path) {
                return URL(fileURLWithPath: path)
            }
        }
        return nil
    }
}
