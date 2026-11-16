#!/usr/bin/env bash
# commit-msg hook: enforce Conventional Commits and the repo rule that commit
# messages carry no AI-tool attribution or vendor names.
set -euo pipefail

msg_file="${1:?usage: commit-msg-check.sh <commit-msg-file>}"
subject="$(head -n 1 "$msg_file")"

types='feat|fix|docs|refactor|test|chore|perf|ci|build|revert|style'
if ! printf '%s' "$subject" | grep -Eq "^(${types})(\([a-z0-9._/-]+\))?!?: .{1,100}$"; then
    echo "commit-msg: subject must follow Conventional Commits, e.g. 'feat(core): add registry watcher'" >&2
    echo "  got: $subject" >&2
    exit 1
fi

# Strip comment lines git adds, then check the whole message.
if grep -v '^#' "$msg_file" | grep -Eiq 'claude|anthropic|co-authored-by|generated with'; then
    echo "commit-msg: message must not mention AI tools/vendors or carry attribution trailers." >&2
    exit 1
fi
