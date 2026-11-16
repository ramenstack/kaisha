#!/usr/bin/env bash
# PostToolUse hook: format a Swift file after it is edited. Never blocks (always exits 0).
input="$(cat)"
file="$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty' 2>/dev/null)"
case "$file" in
    *.swift)
        [[ -f "$file" ]] && swift format --in-place "$file" >/dev/null 2>&1
        ;;
esac
exit 0
