import AppKit
import DiffModel

/// Drawing the selection: the system's text-selection colour, and a soft outline around chosen lines.
extension SideBySideDiffView {
    /// The colour macOS uses for selected text, dimmed while the window is in the background.
    var selectionColor: NSColor {
        window?.isKeyWindow == false ? .unemphasizedSelectedTextBackgroundColor : .selectedTextBackgroundColor
    }

    /// The rows a whole-line selection covers, from its first line's row to its last's.
    func selectedRowRange() -> ClosedRange<Int>? {
        guard let selection, selection.granularity == .lines, let document else { return nil }
        let lines = document.rowOfLine
        guard lines.indices.contains(selection.start.line), lines.indices.contains(selection.end.line) else {
            return nil
        }
        return lines[selection.start.line]...lines[selection.end.line]
    }

    func fillLineSelection(_ rect: NSRect) {
        selectionColor.withAlphaComponent(0.6).setFill()
        rect.fill(using: .sourceOver)
    }

    /// Once the drag ends, a thin outline settles around the chosen lines.
    func drawSelectionOutline(rows: ClosedRange<Int>?) {
        guard !isDragging, let rows, let selection else { return }
        let top = rowRect(rows.lowerBound, side: selection.side)
        let bottom = rowRect(rows.upperBound, side: selection.side)
        let outline = NSRect(x: top.minX, y: top.minY, width: top.width, height: bottom.maxY - top.minY)
            .insetBy(dx: 1.5, dy: 0.5)
        NSColor.controlAccentColor.withAlphaComponent(0.55).setStroke()
        let path = NSBezierPath(roundedRect: outline, xRadius: 6, yRadius: 6)
        path.lineWidth = 1
        path.stroke()
    }

    /// Fills behind the selected characters of `line`, one rectangle per visual line they touch.
    func drawTextSelection(line: Int, text: String, textX: CGFloat, top: CGFloat) {
        guard let selection, let diffLayout else { return }
        let length = text.count
        guard let offsets = selection.offsets(inLine: line, length: length) else { return }
        let width = metrics.characterWidth
        // A line selected through its end, with more selected below, shows its line break too.
        let showsBreak = offsets.upperBound == length && line < selection.end.line
        selectionColor.setFill()
        guard !offsets.isEmpty else {
            if showsBreak {
                // The break sits just after the line's last character.
                let last = LineWrapper.columnSpans(
                    of: text, columns: diffLayout.columns, offsets: max(length - 1, 0)..<length
                ).last
                NSRect(
                    x: textX + CGFloat(last?.columns.upperBound ?? 0) * width,
                    y: top + CGFloat(last?.visualLine ?? 0) * metrics.lineHeight,
                    width: width / 2, height: metrics.lineHeight
                ).fill()
            }
            return
        }
        let spans = LineWrapper.columnSpans(of: text, columns: diffLayout.columns, offsets: offsets)
        for (index, span) in spans.enumerated() {
            let extra = showsBreak && index == spans.count - 1 ? width / 2 : 0
            NSRect(
                x: textX + CGFloat(span.columns.lowerBound) * width,
                y: top + CGFloat(span.visualLine) * metrics.lineHeight,
                width: CGFloat(span.columns.count) * width + extra, height: metrics.lineHeight
            ).fill()
        }
    }
}
