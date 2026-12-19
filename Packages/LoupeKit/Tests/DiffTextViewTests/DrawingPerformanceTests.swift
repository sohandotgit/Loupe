import AppKit
import DiffModel
import Testing

@testable import DiffTextView

/// Scrolling budget: drawing one screen of a large diff must leave most of a 60 fps frame free.
@MainActor
struct DrawingPerformanceTests {
    private static let viewport = NSSize(width: 1100, height: 800)

    private static func largeFile(lines: Int) -> FileDiff {
        var diff = "diff --git a/Big.swift b/Big.swift\n--- a/Big.swift\n+++ b/Big.swift\n"
        diff += "@@ -1,\(lines) +1,\(lines) @@ struct Big {\n"
        for index in 0..<lines {
            diff +=
                "-    let value\(index) = compute(\(index)) // the original line, long enough to wrap\n"
        }
        for index in 0..<lines {
            diff +=
                "+    let value\(index) = compute(\(index)) * 2 // the modified line, long enough to wrap\n"
        }
        return UnifiedDiffParser().parse(diff)[0]
    }

    @Test func drawsAScreenOfALargeDiffWithinBudget() throws {
        let document = SideBySideDocument(file: Self.largeFile(lines: 20_000))
        let view = SideBySideDiffView(frame: NSRect(origin: .zero, size: Self.viewport))
        view.show(document)

        let clock = ContinuousClock()
        let layoutTime = clock.measure {
            view.fit(width: Self.viewport.width, minimumHeight: Self.viewport.height)
        }

        let bitmap = try #require(
            view.bitmapImageRepForCachingDisplay(in: NSRect(origin: .zero, size: Self.viewport)))
        let frames = 60
        let scrollRange = view.frame.height - Self.viewport.height
        let drawTime = clock.measure {
            for frame in 0..<frames {
                let top = scrollRange * CGFloat(frame) / CGFloat(frames - 1)
                view.cacheDisplay(in: NSRect(origin: NSPoint(x: 0, y: top), size: Self.viewport), to: bitmap)
            }
        }
        let perFrame = drawTime / frames

        Attachment.record("layout \(layoutTime), draw \(perFrame) per frame", named: "diff-view-timings.txt")
        #expect(layoutTime < .milliseconds(250), "Laying out 40,000 lines took \(layoutTime)")
        #expect(perFrame < .milliseconds(8), "Drawing one screen took \(perFrame)")
    }
}
