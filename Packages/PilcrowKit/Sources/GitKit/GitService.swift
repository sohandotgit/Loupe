import DiffModel
import Foundation

/// Reads repositories by running the `git` executable.
public actor GitService: GitServicing {
    private let environment: [String: String]
    private var runner: GitRunner?
    let parser = UnifiedDiffParser()

    public init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.environment = environment
    }

    public func openRepository(at url: URL) async throws(GitError) -> Repository {
        let output: GitRunner.Output
        do {
            output = try await git(["rev-parse", "--show-toplevel"], in: url)
        } catch .commandFailed(_, 128, _) {
            throw .notARepository(path: url.path)
        }
        let path = output.text.trimmingCharacters(in: .newlines)
        return Repository(rootURL: URL(fileURLWithPath: path, isDirectory: true))
    }

    public func currentBranch(in repository: Repository) async throws(GitError) -> String? {
        let output = try await git(["symbolic-ref", "--short", "-q", "HEAD"], in: repository, successCodes: [0, 1])
        let name = output.text.trimmingCharacters(in: .newlines)
        return output.status == 0 && !name.isEmpty ? name : nil
    }

    public func branches(in repository: Repository) async throws(GitError) -> [String] {
        let output = try await git(
            ["for-each-ref", "--format=%(refname)", "--sort=refname", "refs/heads", "refs/remotes"], in: repository)
        var local: [String] = []
        var remote: [String] = []
        for line in output.text.split(separator: "\n") {
            if let name = line.dropping(prefix: "refs/heads/") {
                local.append(name)
            } else if let name = line.dropping(prefix: "refs/remotes/"), !name.hasSuffix("/HEAD") {
                remote.append(name)
            }
        }
        return local + remote
    }

    public func defaultBaseBranch(in repository: Repository, for branch: String?) async throws(GitError) -> String? {
        let all = try await branches(in: repository)
        let remoteHead = try await git(
            ["symbolic-ref", "--short", "-q", "refs/remotes/origin/HEAD"], in: repository, successCodes: [0, 1])
        let remoteDefault = remoteHead.text.trimmingCharacters(in: .newlines)
        var preferred: [String] = []
        if !remoteDefault.isEmpty {
            // Prefer the local copy of origin's default branch, then the remote one.
            preferred += [String(remoteDefault.drop { $0 != "/" }.dropFirst()), remoteDefault]
        }
        preferred += ["main", "master", "develop", "origin/main", "origin/master"]
        return preferred.first { $0 != branch && all.contains($0) }
            ?? all.first { $0 != branch }
    }

    public func snapshot(of source: DiffSource, in repository: Repository) async throws(GitError) -> DiffSnapshot {
        switch source {
        case .workingTree:
            let base = try await workingTreeBase(in: repository)
            let diff = try await git(DiffCommand(source: source, workingTreeBase: base).arguments, in: repository)
            var files = parser.parse(diff.stdout)
            files += try await untrackedFiles(in: repository)
            return DiffSnapshot(source: source, files: files.sorted { $0.path < $1.path })
        case .branch(let head, let base):
            let diff = try await git(DiffCommand(source: source).arguments, in: repository)
            let count = try await git(["rev-list", "--count", "\(base)..\(head)", "--"], in: repository)
            let log = try await git(
                [
                    "log", "--no-color", "--format=%H%x00%s", "--max-count=\(DiffSnapshot.maximumListedCommits)",
                    "--end-of-options", "\(base)..\(head)", "--",
                ], in: repository)
            return DiffSnapshot(
                source: source,
                files: parser.parse(diff.stdout).sorted { $0.path < $1.path },
                commitCount: Int(count.text.trimmingCharacters(in: .whitespacesAndNewlines)),
                commits: CommitSummary.parse(log: log.text))
        }
    }

    // MARK: Helpers

    /// `HEAD`, or the empty tree when the repository has no commits yet.
    private func workingTreeBase(in repository: Repository) async throws(GitError) -> String {
        let head = try await git(
            ["rev-parse", "--verify", "-q", "HEAD^{commit}"], in: repository, successCodes: [0, 1])
        if head.status == 0 { return "HEAD" }
        let emptyTree = try await git(["hash-object", "-t", "tree", "--stdin"], in: repository)
        return emptyTree.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func untrackedFiles(in repository: Repository) async throws(GitError) -> [FileDiff] {
        let output = try await git(["ls-files", "--others", "--exclude-standard", "-z"], in: repository)
        var files: [FileDiff] = []
        for entry in output.stdout.split(separator: 0) {
            let path = String(lossyUTF8: entry)
            // A nested repository is listed as a folder; there's no file to show.
            guard !path.hasSuffix("/") else { continue }
            let url = repository.rootURL.appending(path: path, directoryHint: .notDirectory)
            files.append(Self.readUntrackedFile(at: url, path: path))
        }
        return files
    }

    /// Reads a new file the way git would show it: a symbolic link's content is its target.
    private static func readUntrackedFile(at url: URL, path: String) -> FileDiff {
        do {
            if try url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true {
                let target = try FileManager.default.destinationOfSymbolicLink(atPath: url.path)
                return .untracked(path: path, data: Data(target.utf8))
            }
            guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                return FileDiff(
                    oldPath: nil, newPath: path, change: .untracked,
                    content: .unreadable(reason: "It isn’t a regular file."))
            }
            return .untracked(path: path, data: try Data(contentsOf: url, options: .mappedIfSafe))
        } catch {
            // One unreadable file shouldn't hide the rest of the diff; the file shows why instead.
            return FileDiff(
                oldPath: nil, newPath: path, change: .untracked,
                content: .unreadable(reason: error.localizedDescription))
        }
    }

    func git(
        _ arguments: [String], in repository: Repository, successCodes: Set<Int32> = [0], input: Data? = nil,
        environment: [String: String] = [:]
    ) async throws(GitError) -> GitRunner.Output {
        try await git(
            arguments, in: repository.rootURL, successCodes: successCodes, input: input, environment: environment)
    }

    private func git(
        _ arguments: [String], in directory: URL, successCodes: Set<Int32> = [0], input: Data? = nil,
        environment: [String: String] = [:]
    ) async throws(GitError) -> GitRunner.Output {
        try await resolvedRunner().run(
            arguments, in: directory, successCodes: successCodes, input: input, environment: environment)
    }

    private func resolvedRunner() throws(GitError) -> GitRunner {
        if let runner { return runner }
        guard let executable = GitExecutable.find(environment: environment) else { throw .gitNotFound }
        let runner = GitRunner(executableURL: executable, inheriting: environment)
        self.runner = runner
        return runner
    }
}

extension GitRunner.Output {
    var text: String { String(lossyUTF8: stdout) }
}

extension Substring {
    fileprivate func dropping(prefix: String) -> String? {
        hasPrefix(prefix) ? String(dropFirst(prefix.count)) : nil
    }
}
