#!/bin/sh
# kaisha-statusline.sh — Claude Code status line wrapper installed by Kaisha's Enhanced Mode
# (PRD FR-10). Runs the user's ORIGINAL status line command with identical stdin and passes its
# output and exit code through unchanged; a copy of stdin goes to kaisha-bridge in the
# background. If Kaisha (or the bridge) is gone, the original status line still renders.
#
# The original command is the user's own status line string from settings.json, saved by the
# installer to $KAISHA_HOME/original-statusline (0600). It is run with `sh -c`, exactly as
# Claude Code itself runs status line commands.

KAISHA_HOME="${KAISHA_HOME:-$HOME/.kaisha}"
bridge="$KAISHA_HOME/bin/kaisha-bridge"
original_file="$KAISHA_HOME/original-statusline"

# Every fork/exec here adds to the status line's latency (PRD §7: p50 ≤ 10 ms), so the temp
# file is created with the shell's noclobber (O_EXCL) instead of mktemp, falling back to mktemp
# if the name is taken, and the original command is read with builtins instead of `cat`.
tmp="${TMPDIR:-/tmp}/kaisha-sl.$$"
if ! { set -C; : > "$tmp"; } 2>/dev/null; then
    tmp="$(mktemp "${TMPDIR:-/tmp}/kaisha-sl.XXXXXX")" || exit 0
fi
set +C
trap 'rm -f "$tmp"' EXIT HUP INT TERM
cat > "$tmp"

if [ -x "$bridge" ]; then
    # Open the input before backgrounding so the EXIT trap can't delete it first; the bridge runs
    # detached from our stdout so it can never add output or delay the status line.
    exec 3< "$tmp"
    "$bridge" statusline <&3 > /dev/null 2>&1 &
    exec 3<&-
fi

if [ -r "$original_file" ]; then
    original=""
    while IFS= read -r line || [ -n "$line" ]; do
        original="${original:+$original
}$line"
    done < "$original_file"
    if [ -n "$original" ]; then
        sh -c "$original" < "$tmp"
        exit $?
    fi
fi
exit 0
