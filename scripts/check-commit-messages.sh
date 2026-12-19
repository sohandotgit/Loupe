#!/bin/sh
# Fails if any commit message carries coding-agent attribution.
#   Usage: scripts/check-commit-messages.sh <base> <head>   checks every commit in base..head
#          scripts/check-commit-messages.sh --file <path>   checks one message (commit-msg hook)
set -eu

pattern='^(Co-authored-by:.*(claude|anthropic|codex|openai|opencode|copilot|cursor)|.*generated with \[?(claude|codex|opencode))'

if [ "${1:-}" = "--file" ]; then
    if grep -iEq "$pattern" "$2"; then
        echo "error: commit message contains agent attribution. Remove the trailer and commit again." >&2
        exit 1
    fi
    exit 0
fi

commits=$(git rev-list "$1..$2")
status=0
for sha in $commits; do
    if git log -1 --format=%B "$sha" | grep -iEq "$pattern"; then
        echo "error: commit $(git log -1 --format='%h %s' "$sha") contains agent attribution." >&2
        status=1
    fi
done
exit $status
