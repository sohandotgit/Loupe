# 0004: Draw diff rows directly instead of laying them out with TextKit 2

- Status: Accepted
- Date: 2026-12-19
- Supersedes: the TextKit 2 part of 0002 (the SwiftUI shell and AppKit diff view stand)

## Context

The side-by-side view needs both columns to share one row layout: a row is as tall as its taller
side once long lines wrap, so lines stay level with each other. TextKit 2 lays out each text
container on its own, so keeping two of them aligned with wrapping means padding one side with
fake lines whose height depends on the other side's layout, and keeping two scroll views in step.

## Decision

`DiffTextView` draws rows itself in one AppKit view with Core Text. The font is monospaced, so
`DiffModel` wraps lines with arithmetic and builds a table of row offsets; the view draws only the
rows inside the dirty rectangle, found by binary search. Selection for Ask and Modify will be by
line, through the gutter, which this layout maps to rows directly.

## Consequences

Scrolling costs the same for any file length, both columns stay aligned with wrapping, and the
layout math is tested in the core package on any platform. In exchange, character-level text
selection, Find and full text accessibility are not free: they have to be added to this view, and
characters wider than one column (such as CJK or emoji) can be clipped at the end of a line.
