/// Fuzzy matching for the sidebar's file filter.
public enum PathFilter {
    /// Whether every character of `query` appears in `path` in order, ignoring case and spaces.
    ///
    /// `sscl` matches `Sources/Sync/SyncClient.swift`. An empty query matches everything.
    public static func matches(_ path: String, query: String) -> Bool {
        var remaining = query.lowercased().filter { !$0.isWhitespace }[...]
        guard !remaining.isEmpty else { return true }
        for character in path.lowercased() where character == remaining.first {
            remaining = remaining.dropFirst()
            if remaining.isEmpty { return true }
        }
        return false
    }
}
