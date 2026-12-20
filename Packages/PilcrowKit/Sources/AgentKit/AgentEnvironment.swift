import Foundation

/// Finds an agent's executable and the environment to run it in.
///
/// Apps opened from the Finder get a minimal `PATH`, without the folders where agent CLIs and
/// the Node.js they may need are installed. The user's login shell knows the real one, so it is
/// asked once, and common install folders are searched after it.
enum AgentEnvironment {
    /// Folders agent CLIs install into, relative to the home folder or absolute.
    static let commonFolders = [
        "~/.local/bin", "~/.claude/local", "~/.npm-global/bin", "~/.bun/bin", "~/.volta/bin", "~/.opencode/bin",
        "/opt/homebrew/bin", "/usr/local/bin",
    ]

    /// The `PATH` to search and to hand to the agent: the shell's, the app's, then common folders.
    static func searchPath(shellPath: String?, environment: [String: String], home: String) -> [String] {
        let shellEntries: [String] = (shellPath ?? "").split(separator: ":").map(String.init)
        let appEntries: [String] = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let common: [String] = commonFolders.map { $0.hasPrefix("~/") ? home + $0.dropFirst() : $0 }
        let entries = shellEntries + appEntries + common
        var seen: Set<String> = []
        return entries.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// The first executable called `name` in `folders`.
    static func find(_ name: String, in folders: [String], fileManager: FileManager = .default) -> URL? {
        for folder in folders {
            let path = (folder as NSString).appendingPathComponent(name)
            if fileManager.isExecutableFile(atPath: path) { return URL(fileURLWithPath: path) }
        }
        return nil
    }

    /// Asks the user's login shell for its `PATH`; `nil` if it can't say within a few seconds.
    static func loginShellPath(environment: [String: String]) async -> String? {
        let shell = environment["SHELL"].flatMap { $0.isEmpty ? nil : $0 } ?? "/bin/zsh"
        let marker = "__PILCROW_PATH__"
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: shell)
                // A login, interactive shell reads the same files Terminal does. The marker separates
                // the answer from anything the user's startup files print.
                process.arguments = ["-l", "-i", "-c", "printf '\(marker)%s\(marker)' \"$PATH\""]
                let output = Pipe()
                process.standardOutput = output
                process.standardError = FileHandle.nullDevice
                process.standardInput = FileHandle.nullDevice
                guard (try? process.run()) != nil else { return continuation.resume(returning: nil) }
                let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: timeout)
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                timeout.cancel()
                let text = String(bytes: data, encoding: .utf8) ?? ""
                let parts = text.components(separatedBy: marker)
                continuation.resume(returning: parts.count >= 3 ? parts[1] : nil)
            }
        }
    }
}
