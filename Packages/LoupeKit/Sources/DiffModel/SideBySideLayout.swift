/// Row heights and positions for a ``SideBySideDocument`` at a given column width.
///
/// Rows are laid out top to bottom with no gaps. Building it is arithmetic over the rows, and
/// finding the rows in a rectangle is a binary search, so only visible rows are ever drawn.
public struct SideBySideLayout: Sendable {
    public struct Metrics: Hashable, Sendable {
        public var lineHeight: Double
        public var hunkHeaderHeight: Double

        public init(lineHeight: Double, hunkHeaderHeight: Double) {
            self.lineHeight = lineHeight
            self.hunkHeaderHeight = hunkHeaderHeight
        }
    }

    /// Characters that fit on one visual line of each side.
    public let columns: Int
    public let metrics: Metrics
    /// The top of each row, plus the bottom of the last one, so `offsets.count == rows + 1`.
    public let offsets: [Double]

    public init(document: SideBySideDocument, columns: Int, metrics: Metrics) {
        self.columns = columns
        self.metrics = metrics
        var offsets: [Double] = []
        offsets.reserveCapacity(document.rows.count + 1)
        var top = 0.0
        for row in document.rows {
            offsets.append(top)
            switch row {
            case .hunkHeader:
                top += metrics.hunkHeaderHeight
            case .lines(let left, let right):
                let leftLines = left.map { LineWrapper.lineCount(of: document.displayText[$0], columns: columns) } ?? 1
                let rightLines =
                    right.map { LineWrapper.lineCount(of: document.displayText[$0], columns: columns) } ?? 1
                top += Double(max(leftLines, rightLines)) * metrics.lineHeight
            }
        }
        offsets.append(top)
        self.offsets = offsets
    }

    public var rowCount: Int { offsets.count - 1 }
    public var totalHeight: Double { offsets.last ?? 0 }

    public func top(ofRow row: Int) -> Double { offsets[row] }
    public func height(ofRow row: Int) -> Double { offsets[row + 1] - offsets[row] }

    /// The row containing `y`, clamped to the first and last rows; `nil` when there are no rows.
    public func row(at y: Double) -> Int? {
        guard rowCount > 0 else { return nil }
        // Last offset whose value is <= y.
        var low = 0
        var high = rowCount - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if offsets[mid] <= y { low = mid } else { high = mid - 1 }
        }
        return low
    }

    /// The rows that overlap the vertical span `minY..<maxY`.
    public func rows(overlapping minY: Double, _ maxY: Double) -> Range<Int> {
        guard let first = row(at: minY), maxY > minY, minY < totalHeight else { return 0..<0 }
        var end = first
        while end < rowCount, offsets[end] < maxY { end += 1 }
        return first..<max(end, first + 1)
    }
}
