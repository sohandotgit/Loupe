# Highlight queries

The `.scm` files here are the `highlights.scm` queries of each grammar, copied unchanged and
concatenated where one language builds on another (TypeScript and TSX on JavaScript, with JavaScript
first so the more specific patterns come later and win). All are MIT licensed.

| File | Source |
| --- | --- |
| swift.scm | alex-pinkus/tree-sitter-swift, branch with-generated-files (82bb3a5) |
| javascript.scm | tree-sitter/tree-sitter-javascript `highlights.scm` + `highlights-jsx.scm` |
| typescript.scm | tree-sitter-javascript `highlights.scm` + tree-sitter/tree-sitter-typescript `highlights.scm` |
| tsx.scm | tree-sitter-javascript `highlights.scm` + `highlights-jsx.scm` + tree-sitter-typescript `highlights.scm` |
| python.scm, go.scm, rust.scm, json.scm, c.scm, css.scm, bash.scm | tree-sitter/tree-sitter-<language> |
| yaml.scm | tree-sitter-grammars/tree-sitter-yaml |

Versions: the ones `Package.swift` pins (JavaScript 0.23.1, TypeScript 0.23.2, Python 0.23.6,
CSS 0.23.2 and YAML 0.7.0 are pinned exactly: later releases drop their scanners when built by Xcode).

To update one, copy the grammar's file again at the version `Package.swift` resolves.
