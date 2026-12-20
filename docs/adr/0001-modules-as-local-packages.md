# 0001: Modules as targets in one local Swift package

- Status: Accepted
- Date: 2026-12-19

## Context

The app has slow, testable logic (git, diff parsing, highlighting, agent processes) and a UI that must
stay smooth. Keeping everything in the app target lets UI code reach into services and makes every
test a hosted app test.

## Decision

The app target stays thin. Everything else lives in `Packages/PilcrowKit` as small library targets in
three layers: core (Foundation only), UI, and features. A target may import only what it declares,
from its own layer or below. SwiftPM's explicit target dependency check enforces declarations, and a
SwiftLint rule keeps SwiftUI and AppKit out of core.

## Consequences

Core modules build and test in seconds with `swift test`, without launching the app. Boundaries are
checked by tools rather than review. Adding a module means editing `Package.swift`, and cross-module
API must be `public`.
