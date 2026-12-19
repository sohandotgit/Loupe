import DiffModel
import Foundation
import GitKit

/// A fixed repository for SwiftUI previews.
struct PreviewGitService: GitServicing {
    private static let repository = Repository(rootURL: URL(fileURLWithPath: "/tmp/orbit"))

    func openRepository(at _: URL) async throws(GitError) -> Repository { Self.repository }
    func currentBranch(in _: Repository) async throws(GitError) -> String? { "feature/orbit-sync" }
    func branches(in _: Repository) async throws(GitError) -> [String] { ["feature/orbit-sync", "main"] }

    func defaultBaseBranch(in _: Repository, for _: String?) async throws(GitError) -> String? {
        "main"
    }

    func snapshot(of source: DiffSource, in _: Repository) async throws(GitError) -> DiffSnapshot {
        let diff = """
            diff --git a/Sources/Sync/SyncClient.swift b/Sources/Sync/SyncClient.swift
            --- a/Sources/Sync/SyncClient.swift
            +++ b/Sources/Sync/SyncClient.swift
            @@ -38,6 +38,7 @@ func fetch(_ req: URLRequest) async throws -> Data {
               var attempt = 0
               while attempt < maxAttempts {
            -    let delay = 1.0
            +    let delay = pow(2, Double(attempt)) * base
            +    let jitter = Double.random(in: 0...0.3)
                 do {
                   return try await session.data(for: req).0
                 } catch {
            """
        return DiffSnapshot(source: source, files: UnifiedDiffParser().parse(diff), commitCount: 7)
    }
}
