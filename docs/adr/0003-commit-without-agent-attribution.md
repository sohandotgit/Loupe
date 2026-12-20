# 0003: Commits carry no agent attribution

- Status: Accepted
- Date: 2026-12-19

## Context

Agents often add `Co-Authored-By` or "Generated with" trailers to commits. Both this repository's
history and the commits Pilcrow makes for users on Accept should belong to the person.

## Decision

No commit, in this repository or made by the app, carries agent attribution. A `commit-msg` hook and a
CI check reject such trailers here. In the app, the agent is denied `git commit` and Pilcrow commits
accepted changes itself with the user's identity.

## Consequences

History reads as the person's own. Agent involvement is not recorded in git; if that's ever wanted,
it belongs in the app's own review data, not in commit messages.
