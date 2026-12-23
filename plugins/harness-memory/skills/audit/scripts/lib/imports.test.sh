#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=plugins/harness-memory/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*/*}/scripts/test-helpers.sh"
# shellcheck source=imports.sh
source "$SCRIPT_DIR/imports.sh"

DIR="$(cd "$TEST_TMPDIR" && pwd)"
FILE="$DIR/CLAUDE.md"

imports_of() {
  printf '%s\n' "$1" >"$FILE"
  il_imports_of "$FILE"
}

assert_eq "an escaped space stays in the path" \
  "$DIR/Design Docs/api-conventions.md" \
  "$(imports_of '- API conventions @Design\ Docs/api-conventions.md')"
assert_eq "several escaped spaces all stay" \
  "$DIR/a b c.md" \
  "$(imports_of '@a\ b\ c.md')"

assert_eq "a bare space ends the path" \
  "$DIR/Design" \
  "$(imports_of '@Design Docs/api-conventions.md')"

assert_eq "a double-quoted path is not imported" "" "$(imports_of '@"Design Docs/a.md"')"
assert_eq "a double-quoted path with backslashes is not imported" "" "$(imports_of '@"Design\ Docs/a.md"')"
assert_eq "a single-quoted path is not imported" "" "$(imports_of "@'a.md'")"
assert_eq "a quoted path leaves the plain import on its line" \
  "$DIR/real.md" \
  "$(imports_of '@"a.md" and @real.md')"

assert_eq "a plain import resolves against the file" "$DIR/README" "$(imports_of 'See @README for details')"
assert_eq "pin: trailing punctuation is not part of the path" "$DIR/a.md" "$(imports_of 'See @a.md.')"

mkdir -p "$DIR/Design Docs"
printf 'body\n' >"$DIR/Design Docs/a.md"
printf '%s\n' '@Design\ Docs/a.md' >"$FILE"
if il_reaches "$FILE" "$(il_realpath "$DIR/Design Docs/a.md")"; then
  pass "il_reaches follows an escaped-space import"
else
  fail "il_reaches follows an escaped-space import" "no path to Design Docs/a.md"
fi
assert_eq "il_walk lists the file as an import" \
  "import	$(il_realpath "$DIR/Design Docs/a.md")" \
  "$(il_walk "$FILE" | grep -v '^root')"

printf 'x\n' >"$DIR/x"
# shellcheck disable=SC2016  # the command must reach the file unexpanded
printf '%s\n' '@x|BASH_VERSINFO[$(id>pwned)]' '@x' >"$FILE"
WALK="$(cd "$DIR" && il_walk "$FILE" 2>&1)"
if [[ -e "$DIR/pwned" ]]; then
  fail "a command in an import path never runs" "il_walk created $DIR/pwned"
else
  pass "a command in an import path never runs"
fi
assert_eq "a path with a pipe does not hide the plain import it starts with" \
  "missing	$DIR/x|BASH_VERSINFO[\$(id>pwned)]
import	$(il_realpath "$DIR/x")" \
  "$(printf '%s\n' "$WALK" | grep -v '^root')"

report_and_exit
