# Pilcrow

A native macOS app for reviewing git diffs, with coding agents (Claude Code, Codex, opencode) answering
questions about a selection or modifying it.

## Commands

- `make setup` installs the git hooks (format, lint, commit-message check). Run once per clone.
- `make format` formats everything; `make format-check` and `make lint` are what CI runs.
- `make test-packages` builds every PilcrowKit module and runs its tests. Fast; use it while iterating.
- `make test-app` builds the app and runs its unit tests.

Requires Xcode 27.2 or later (the project uses the JSON `project.xcproj` format). Minimum macOS is 26.

## Layout

- `Pilcrow/` is the app target: `@main`, windows, menus and dependency wiring only.
- `Packages/PilcrowKit` holds everything else as small library targets, in three layers:
  - Core (Foundation only): `DiffModel`, `GitKit`, `Highlighting`, `AgentKit`, `ChangeBrief`, `Persistence`
  - UI: `DesignSystem`, `DiffTextView` (AppKit TextKit 2)
  - Features: `DiffFeature`, `ReviewFeature`, `OnboardingFeature`, `SettingsFeature`
- A target imports only what it declares in `Package.swift`, and only from its own layer or below.
  Core never imports SwiftUI or AppKit (SwiftLint `core_imports_no_ui`).
- New modules go in `Package.swift`; add a product only if the app target links it.

## Rules

- All UI is native SwiftUI or AppKit, using system Liquid Glass materials and controls. No web views,
  no custom imitations of system controls.
- Performance and smoothness come first. The main thread only lays out and draws; parsing, git and
  highlighting run in actors and hand back immutable `Sendable` snapshots.
- Swift 6 language mode and warnings as errors everywhere. UI and feature targets default to `@MainActor`.
- State lives in small `@Observable` models, one per screen or item. Services are protocols injected
  through initialisers. No singletons.
- Tests use Swift Testing. Core logic is tested in the package, not through the app.
- `internal` by default, `public` only for a module's real API, `private` for helpers.
- Errors are typed enums per module with messages a user can understand. Never swallow errors.
- Use `os.Logger`, never `print`.

## Commits

Commit messages must carry no agent attribution: no `Co-Authored-By` trailers for an agent and no
"Generated with" lines. The `commit-msg` hook and CI both reject them.

## Decisions

Architecture decisions are recorded in `docs/adr/`. Add one when making a choice that is hard to reverse.
