/// One column of the side-by-side view.
public enum DiffSide: Hashable, Sendable {
    /// The left column: the file before the change.
    case old
    /// The right column: the file after the change.
    case new
}

/// A place in a line's text as drawn, between two characters.
public struct DiffTextPosition: Hashable, Comparable, Sendable {
    /// The line, as an index into ``FileDiff/lines``.
    public var line: Int
    /// Characters into the line's ``SideBySideDocument/displayText``, from 0 to its length.
    public var offset: Int

    public init(line: Int, offset: Int) {
        self.line = line
        self.offset = offset
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.line, lhs.offset) < (rhs.line, rhs.offset)
    }
}

/// What the reviewer selected on one side of a file's diff: whole lines from the gutter, or text.
///
/// Lines on one side appear in the order of their indices into ``FileDiff/lines``, so a selection
/// is the span between two positions. Lines that belong only to the other side fall inside the
/// span but aren't part of the selection.
public struct DiffSelection: Hashable, Sendable {
    public enum Granularity: Hashable, Sendable {
        /// Whole lines, chosen in the gutter.
        case lines
        /// Characters, chosen by dragging over the text.
        case text
    }

    public let side: DiffSide
    public let granularity: Granularity
    /// Where the selection started; it stays put while ``head`` follows the pointer.
    public let anchor: DiffTextPosition
    public let head: DiffTextPosition

    public init(side: DiffSide, granularity: Granularity, anchor: DiffTextPosition, head: DiffTextPosition) {
        self.side = side
        self.granularity = granularity
        self.anchor = anchor
        self.head = head
    }

    /// Whole lines from `anchor` to `head`, which may be in either order.
    public static func lines(_ anchor: Int, _ head: Int, side: DiffSide) -> Self {
        Self(
            side: side, granularity: .lines,
            anchor: DiffTextPosition(line: anchor, offset: 0), head: DiffTextPosition(line: head, offset: 0))
    }

    public var start: DiffTextPosition { min(anchor, head) }
    public var end: DiffTextPosition { max(anchor, head) }

    /// The span of line indices the selection covers, including lines of the other side in between.
    public var lineSpan: ClosedRange<Int> { start.line...end.line }

    /// A text selection with no characters in it, as left by a plain click.
    public var isEmpty: Bool { granularity == .text && anchor == head }

    /// The same selection with `head` moved.
    public func extending(to head: DiffTextPosition) -> Self {
        Self(side: side, granularity: granularity, anchor: anchor, head: head)
    }

    /// The characters selected in line `index`, whose text is `length` characters long.
    ///
    /// Whole-line selections take every character.
    public func offsets(inLine index: Int, length: Int) -> Range<Int>? {
        guard lineSpan.contains(index) else { return nil }
        if granularity == .lines { return 0..<length }
        let lower = index == start.line ? min(start.offset, length) : 0
        let upper = index == end.line ? min(end.offset, length) : length
        return lower..<max(lower, upper)
    }
}

extension DiffLine {
    /// The line's number on `side`, or `nil` when it isn't on that side.
    public func number(on side: DiffSide) -> Int? {
        side == .old ? oldNumber : newNumber
    }
}
