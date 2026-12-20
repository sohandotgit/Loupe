# 0007: Review an agent's change against a checkpoint tree, and commit only that change

- Status: Accepted
- Date: 2026-12-20

## Context

A reviewer asks an agent to change the code under review. The agent edits the working tree, which
usually holds the reviewer's own uncommitted work too. The reviewer must see exactly what the agent
did, then commit it with their own identity and nothing of the agent's, keep it uncommitted, or
undo it, without disturbing their other work, index or stashes.

## Decision

Before each change, `GitService` records the working tree as a tree object: it copies the index to
a temporary file, runs `git add --all` and `git write-tree` against that copy, and deletes it. No
commit, stash, ref or real index entry is made. After the agent stops, the change is the diff
between that tree and a fresh one, read again before committing or rejecting so touch-ups made in
an editor count.

Commit applies the change's binary patch to `HEAD` in a second temporary index, then runs
`git commit-tree` with the reviewer's message and `git update-ref HEAD` guarded by the old value.
The real index gets the same patch, or the touched paths reset to the new commit if their staged
content conflicts. Reject restores touched files from the checkpoint tree with `git restore
--worktree` and deletes files the agent created. A change that edits lines which aren't committed
yet can't be committed on its own, so Pilcrow offers Keep instead. One change is open per window at a
time. The agent may read and edit files but never run commands, so it cannot commit.

Hand edits typed into the diff replace whole lines in the working tree file, only if the file still
holds those lines as the diff showed them.

## Consequences

Commits carry no agent trailers and only the agent's edits. `commit-tree` doesn't run the
repository's commit hooks, which suits a commit Pilcrow writes itself but means a pre-commit
formatter won't touch it. Checkpoint trees are unreferenced objects that `git gc` prunes after its
grace period. Edits the reviewer makes elsewhere while a change is open become part of it.
