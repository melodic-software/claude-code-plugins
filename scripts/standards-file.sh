#!/usr/bin/env bash
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 2

if [[ $# -ne 1 || "$1" == -* ]]; then
  cat >&2 <<'USAGE'
Print the path of one file of the standards repository, as the git hooks read it.

Usage: scripts/standards-file.sh <path in the standards repository>

The text is that of origin's default branch in the local clone: STANDARDS_DIR, else the one under the
ghq root. Read the printed file, do not edit it.
Exit 0: printed. 1: the file was not read, with the cause and the fix. 2: usage.
USAGE
  exit 2
fi

RT_PLUGIN=standards-file
# shellcheck source=lib/git-hooks/resolve-tool.sh
. "$root/lib/git-hooks/resolve-tool.sh" || exit 2

noted="$(mktemp)" || exit 2
trap 'rm -f "$noted"' EXIT
if rt_standards_file "$root" "$1" 2>"$noted"; then
  printf '%s\n' "$RT_STANDARDS_FILE"
  exit 0
fi
if [[ -s "$noted" ]]; then
  cat "$noted" >&2
elif [[ -n "${STANDARDS_DIR:-}" ]]; then
  printf 'standards-file: STANDARDS_DIR %q has no %q. Fix: set it to a current clone of %q. Not a fix: a copy of the file here.\n' "$STANDARDS_DIR" "$1" "$ORG_REPOSITORY" >&2
else
  printf 'standards-file: no clone of %q has %q. Fix: ghq get --update %q. Not a fix: a copy of the file here.\n' "$ORG_REPOSITORY" "$1" "$ORG_REPOSITORY" >&2
fi
exit 1
