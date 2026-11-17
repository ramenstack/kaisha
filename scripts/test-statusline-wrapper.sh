#!/bin/sh
# Integration test for Bridge/kaisha-statusline.sh (PRD FR-10): the wrapper's stdout and exit
# code are byte-identical to running the original status line command directly — with the
# bridge installed, with it missing, and with no original command at all.
# Usage: scripts/test-statusline-wrapper.sh [path/to/kaisha-bridge]
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
wrapper="$root/Bridge/kaisha-statusline.sh"
input="$root/Packages/KaishaCore/Tests/KaishaCoreTests/Fixtures/statusline/full.json"
work="$(mktemp -d "${TMPDIR:-/tmp}/ksl.XXXXXX")" || exit 1
trap 'rm -r "$work"' EXIT
home="$work/h"
mkdir -p "$home/bin"
if [ -n "${1:-}" ]; then cp "$1" "$home/bin/kaisha-bridge"; fi
# An original command that depends on stdin, prints escape codes and multiple lines, and exits 3.
original='printf "\033[1;32m%s\033[0m\n" "$(wc -c | tr -d " ")"; printf "line two\tTAB\n"; exit 3'
printf '%s' "$original" > "$home/original-statusline"
chmod 600 "$home/original-statusline"

failures=0
compare() { # $1 = label
    sh -c "$original" < "$input" > "$work/expected"; expected_code=$?
    KAISHA_HOME="$home" sh "$wrapper" < "$input" > "$work/actual"; actual_code=$?
    if ! cmp -s "$work/expected" "$work/actual"; then echo "FAIL ($1): output differs"; failures=$((failures + 1)); fi
    if [ "$expected_code" -ne "$actual_code" ]; then
        echo "FAIL ($1): exit $actual_code, expected $expected_code"; failures=$((failures + 1))
    fi
}

compare "bridge present: ${1:+yes}"
# A multi-line original command (blank lines, a heredoc) must behave exactly the same.
original='printf "first\n"

cat <<END
heredoc line
END
exit 4'
printf '%s\n\n' "$original" > "$home/original-statusline"
compare "multi-line original"
original='printf "\033[1;32m%s\033[0m\n" "$(wc -c | tr -d " ")"; printf "line two\tTAB\n"; exit 3'
printf '%s' "$original" > "$home/original-statusline"
rm -f "$home/bin/kaisha-bridge"
compare "bridge missing"
rm -f "$home/original-statusline"
KAISHA_HOME="$home" sh "$wrapper" < "$input" > "$work/actual"; code=$?
if [ -s "$work/actual" ] || [ "$code" -ne 0 ]; then echo "FAIL (no original): expected empty output, exit 0"; failures=$((failures + 1)); fi

if [ "$failures" -ne 0 ]; then echo "status line wrapper: $failures failure(s)"; exit 1; fi
echo "status line wrapper: OK"
