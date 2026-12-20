# 0005: Talk to Claude Code through print mode's JSON stream, not ACP

- Status: Accepted
- Date: 2026-12-20

## Context

The architecture planned one Agent Client Protocol (ACP) layer for every agent. Claude Code
speaks ACP only through a separate adapter package that the user would have to install, while
`claude --print --output-format stream-json` ships with every install, streams partial text and
tool calls, and resumes a session with `--resume`.

## Decision

`AgentKit` defines `AgentProviding`, which streams `AgentEvent`s. `ClaudeCodeProvider` runs
`claude` in print mode with the prompt on standard input and maps its JSON lines to events in
`ClaudeStreamParser`, skipping anything it doesn't know. Asking is read-only: only `Read`, `Grep`
and `Glob` are allowed, and tools that edit files, run commands or reach the network are refused.
The executable and `PATH` come from the user's login shell, since apps opened from the Finder
don't get the user's `PATH`.

## Consequences

Claude Code works with nothing extra installed, and each run is an ordinary process that stops
when its task is cancelled. Codex and opencode get their own providers behind the same protocol;
ACP can still be one of them. The parser follows a format Claude Code may change, so unknown
lines are ignored rather than treated as errors, and the user's own Claude Code settings and hooks
apply to Pilcrow's runs too.
