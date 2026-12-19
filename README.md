# Loupe

A native macOS app for reviewing git diffs side by side, and asking a coding agent about, or to change,
the lines you select.

## Getting started

1. Open `Loupe.xcodeproj` in Xcode 27.2 or later.
2. Run `make setup` once to install the git hooks, and `brew install swiftlint` if you don't have it.
3. Build and run the `Loupe` scheme.

See [CLAUDE.md](CLAUDE.md) for the module layout and conventions, and [docs/adr](docs/adr) for decisions.
