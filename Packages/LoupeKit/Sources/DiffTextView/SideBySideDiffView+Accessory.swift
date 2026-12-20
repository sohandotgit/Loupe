import AppKit
import DiffModel

/// Placing the feature's view next to the selection, and bringing selections into view.
extension SideBySideDiffView {
    /// Room between the selection and the accessory.
    private static let accessoryGap: CGFloat = 6

    func setAccessory(_ view: NSView?, placement: DiffAccessoryPlacement) {
        if accessory !== view {
            accessory?.removeFromSuperview()
            if let view { addSubview(view) }
            accessory = view
        }
        if accessoryPlacement != placement {
            accessoryPlacement = placement
            revealedAccessorySelection = nil
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        positionAccessory()
    }

    private func positionAccessory() {
        guard let accessory else { return }
        guard let selection, !isDragging, let frame = accessoryFrame(for: selection, size: accessory.fittingSize)
        else {
            accessory.isHidden = true
            return
        }
        accessory.isHidden = false
        if accessory.frame != frame { accessory.frame = frame }
        if revealedAccessorySelection != selection {
            revealedAccessorySelection = selection
            scrollToVisible(frame.insetBy(dx: 0, dy: -Self.accessoryGap * 2))
        }
    }

    private func accessoryFrame(for selection: DiffSelection, size: NSSize) -> NSRect? {
        guard let document, let diffLayout, size.width > 0, size.height > 0,
            document.rowOfLine.indices.contains(selection.end.line)
        else { return nil }
        let side = selection.side
        var origin: NSPoint
        switch accessoryPlacement {
        case .belowSelection:
            let row = document.rowOfLine[selection.end.line]
            origin = NSPoint(
                x: minX(of: side) + metrics.gutterWidth,
                y: CGFloat(diffLayout.top(ofRow: row) + diffLayout.height(ofRow: row)) + Self.accessoryGap)
        case .aboveSelection:
            let start = textPoint(for: selection.start)
            origin = NSPoint(x: start.x - 8, y: start.y - size.height - Self.accessoryGap)
            if origin.y < visibleRect.minY {
                // No room above on screen: sit under the selection's last visual line instead.
                let end = textPoint(for: selection.end)
                origin.y = end.y + metrics.lineHeight + Self.accessoryGap
            }
        }
        let maxX = minX(of: side) + width(of: side) - Self.accessoryGap
        // An accessory wider than its side, such as the line editor, shrinks to fit; SwiftUI lays it out anew.
        let fitted = NSSize(width: min(size.width, width(of: side) - Self.accessoryGap * 2), height: size.height)
        origin.x = max(minX(of: side) + Self.accessoryGap, min(origin.x, maxX - fitted.width))
        return NSRect(origin: origin, size: fitted).integral
    }

    /// The top-left of the character at `position`, in view coordinates.
    private func textPoint(for position: DiffTextPosition) -> NSPoint {
        guard let document, let diffLayout, let selection else { return .zero }
        let text = document.displayText[position.line]
        let row = document.rowOfLine[position.line]
        let span = LineWrapper.columnSpans(
            of: text, columns: diffLayout.columns, offsets: min(position.offset, max(text.count - 1, 0))..<text.count
        ).first
        return NSPoint(
            x: textMinX(of: selection.side) + CGFloat(span?.columns.lowerBound ?? 0) * metrics.characterWidth,
            y: CGFloat(diffLayout.top(ofRow: row)) + CGFloat(span?.visualLine ?? 0) * metrics.lineHeight)
    }

    /// Selects lines the reviewer didn't pick by hand, such as a thread's, and scrolls them into view.
    func reveal(_ selection: DiffSelection) {
        self.selection = selection
        guard let document, let diffLayout, document.rowOfLine.indices.contains(selection.end.line) else { return }
        let first = document.rowOfLine[selection.start.line]
        let last = document.rowOfLine[selection.end.line]
        let top = CGFloat(diffLayout.top(ofRow: first))
        let bottom = CGFloat(diffLayout.top(ofRow: last) + diffLayout.height(ofRow: last))
        let target = NSRect(x: 0, y: top, width: 1, height: bottom - top)
        guard !visibleRect.contains(target) else { return }
        // Leave a little of what comes before, so the lines don't sit flush against the top.
        scroll(NSPoint(x: 0, y: max(0, top - visibleRect.height / 4)))
    }
}
