# 0008: Colour code with tree-sitter, and complete from the file's own words

- Status: Accepted
- Date: 2026-12-20

## Context

The diff and the hand editor showed code in one colour, and the editor offered no suggestions.
Both had to stay light: the main thread only draws, and the app shouldn't grow heavy for a nicety.

## Decision

`Highlighting` parses code with tree-sitter (`swift-tree-sitter` plus one SwiftPM grammar package
per language) and runs each grammar's highlight query, copied into the module, to map text to a
handful of token kinds. It's an actor; the diff view and editor apply its spans as colours only.
Each hunk side is parsed whole on every change: a few hundred lines take under a millisecond, so
incremental parsing isn't worth its state. Twelve languages to start.

Completion suggests names from the file being edited and the language's keywords (read from the
query's literals) in the system completion list. No language servers.

JavaScript, TypeScript's base, Python, CSS and YAML are pinned to the last releases whose manifests
list their external scanners: later ones look for `src/scanner.c` relative to the working directory,
which Xcode doesn't set, and fail to link.

## Consequences

Accurate colour for common languages at a cost of a few MB of parse tables, and a first build that
compiles the grammars. A hunk is parsed without the rest of its file, so a hunk that starts inside a
block comment or multi-line string can be coloured wrongly. Suggestions know names, not types: no
members after a dot, no signatures. Adding a language is a package, a query file and a case.
