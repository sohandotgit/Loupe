import AppKit
import DiffModel

/// Choosing lines and text with the mouse, and copying them.
///
/// A drag that starts in the gutter selects whole lines; one that starts over text selects
/// characters, by word after a double click and by line after a triple click. Either way the
/// selection stays on the side it started on, like a column of a table.
extension SideBySideDiffView {
    /// What lies under a point.
    struct Hit {
        let row: Int
        let side: DiffSide
        let isInGutter: Bool
        /// The text position under the point, or `nil` on a hunk header or a blank side.
        let position: DiffTextPosition?
    }

    func hit(at point: NSPoint, lockedTo lockedSide: DiffSide? = nil) -> Hit? {
        guard let document, let diffLayout, let row = diffLayout.row(at: Double(point.y)) else { return nil }
        let side = lockedSide ?? (point.x < split ? .old : .new)
        let isInGutter = point.x - minX(of: side) < metrics.gutterWidth
        let position = document.line(inRow: row, side: side).map { line in
            let visualLine = Int(((point.y - CGFloat(diffLayout.top(ofRow: row))) / metrics.lineHeight).rounded(.down))
            let column = Int(((point.x - textMinX(of: side)) / metrics.characterWidth).rounded())
            let offset = LineWrapper.offset(
                in: document.displayText[line], columns: diffLayout.columns, visualLine: visualLine, column: column)
            return DiffTextPosition(line: line, offset: offset)
        }
        return Hit(row: row, side: side, isInGutter: isInGutter, position: position)
    }

    /// The position for a drag that reached `hit`; where its side has no line, the nearest line
    /// toward the anchor, so dragging over a blank stretch or a hunk header still extends.
    private func dragPosition(_ hit: Hit, anchor: DiffTextPosition) -> DiffTextPosition {
        if let position = hit.position { return position }
        guard let document, document.rowOfLine.indices.contains(anchor.line) else { return anchor }
        let anchorRow = document.rowOfLine[anchor.line]
        let step = hit.row > anchorRow ? -1 : 1
        var row = hit.row
        while row != anchorRow, document.line(inRow: row, side: hit.side) == nil { row += step }
        guard let line = document.line(inRow: row, side: hit.side) else { return anchor }
        return DiffTextPosition(line: line, offset: step < 0 ? document.displayText[line].count : 0)
    }

    private func changeSelection(to selection: DiffSelection?, isDragging: Bool) {
        self.selection = selection
        self.isDragging = isDragging
        onSelectionChange?(selection, isDragging)
    }

    // MARK: Mouse

    override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        guard let hit = hit(at: point), let position = hit.position, let document else {
            changeSelection(to: nil, isDragging: false)
            return
        }
        let extends = event.modifierFlags.contains(.shift) && selection?.side == hit.side
        if hit.isInGutter {
            if extends, let selection, selection.granularity == .lines {
                changeSelection(to: selection.extending(to: position), isDragging: true)
            } else {
                changeSelection(to: .lines(position.line, position.line, side: hit.side), isDragging: true)
            }
            return
        }
        let text = document.displayText[position.line]
        var anchor = position
        var head = position
        switch event.clickCount {
        case 2:
            let word = LineWrapper.wordRange(in: text, around: position.offset)
            anchor.offset = word.lowerBound
            head.offset = word.upperBound
        case 3...:
            anchor.offset = 0
            head.offset = text.count
        default:
            if extends, let selection, selection.granularity == .text {
                changeSelection(to: selection.extending(to: position), isDragging: true)
                return
            }
        }
        changeSelection(
            to: DiffSelection(side: hit.side, granularity: .text, anchor: anchor, head: head), isDragging: true)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging, let selection else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard let hit = hit(at: point, lockedTo: selection.side) else { return }
        var head = dragPosition(hit, anchor: selection.anchor)
        if selection.granularity == .lines { head.offset = 0 }
        if head != selection.head { changeSelection(to: selection.extending(to: head), isDragging: true) }
        autoscroll(with: event)
    }

    override func mouseUp(with _: NSEvent) {
        guard isDragging else { return }
        let finished = selection?.isEmpty == true ? nil : selection
        changeSelection(to: finished, isDragging: false)
    }

    // MARK: Hover

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard trackingArea == nil else { return }
        let area = NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        let hit = hit(at: convert(event.locationInWindow, from: nil))
        let hovered = hit.flatMap { $0.position == nil ? nil : (row: $0.row, side: $0.side) }
        if hit?.position != nil, hit?.isInGutter == false { NSCursor.iBeam.set() } else { NSCursor.arrow.set() }
        guard hovered?.row != hoveredLine?.row || hovered?.side != hoveredLine?.side else { return }
        if let hoveredLine { setNeedsDisplay(rowRect(hoveredLine.row, side: hoveredLine.side)) }
        hoveredLine = hovered
        if let hovered { setNeedsDisplay(rowRect(hovered.row, side: hovered.side)) }
    }

    override func mouseExited(with _: NSEvent) {
        NSCursor.arrow.set()
        guard let hoveredLine else { return }
        self.hoveredLine = nil
        setNeedsDisplay(rowRect(hoveredLine.row, side: hoveredLine.side))
    }

    // MARK: Keyboard and menus

    override func cancelOperation(_: Any?) {
        guard selection != nil else { return }
        changeSelection(to: nil, isDragging: false)
    }

    @objc func copy(_: Any?) {
        guard let selection, let excerpt = document?.anchor(for: selection)?.excerpt else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(excerpt, forType: .string)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        keyWindowObservers.forEach(NotificationCenter.default.removeObserver)
        keyWindowObservers = []
        guard let window else { return }
        // The selection dims while the window is in the background, like text elsewhere in macOS.
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            keyWindowObservers.append(
                NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.needsDisplay = true }
                })
        }
    }
}

extension SideBySideDiffView: NSMenuItemValidation {
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(copy(_:)) { return selection.map { $0.isEmpty == false } ?? false }
        return true
    }
}
