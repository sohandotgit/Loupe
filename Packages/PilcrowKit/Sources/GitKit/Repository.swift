import Foundation

/// A git working tree the user opened.
public struct Repository: Hashable, Sendable {
    /// The top-level folder of the working tree.
    public let rootURL: URL

    public init(rootURL: URL) {
        self.rootURL = rootURL
    }

    /// The folder's name, shown as the window title.
    public var name: String { rootURL.lastPathComponent }
}
