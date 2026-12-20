/// What the user is reviewing.
public enum DiffSource: Hashable, Sendable {
    /// Uncommitted changes in the working tree, staged and unstaged, compared with `HEAD`.
    case workingTree

    /// The changes on `head` since it forked from `base`, like a pull request shows them.
    case branch(head: String, base: String)
}
