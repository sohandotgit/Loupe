# 0002: SwiftUI shell with an AppKit TextKit 2 diff view

- Status: Accepted
- Date: 2026-12-19

## Context

Diffs can run to tens of thousands of lines, viewed side by side with selection, gutters and inline
threads. Scrolling must stay smooth. SwiftUI lists and text don't give that control at this size, and
a web view would break the native Liquid Glass feel.

## Decision

Windows, sidebar, toolbars, composer and settings are SwiftUI. The diff itself is an AppKit view on
TextKit 2 in the `DiffTextView` module, wrapped for SwiftUI, reading row positions from a
line-alignment table computed in `DiffModel`.

## Consequences

Viewport-based layout and precise selection with native materials everywhere. The diff view needs
more code and its own tests for layout math and selection mapping.
