#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/detect-languages.sh"
: "$SCRIPT_DIR/pathglob.py"

FAILED=0
CASE_NUM=0
# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

out="$(bash "$SCRIPT" a/one.ts b/two.py c/three.sh d/four.go e/Five.cs f/notes.md g/six.MJS h/Makefile i/data.JSON)"
assert_eq "extension map classifies every language and the rest as other" \
  "$(printf 'typescript\ta/one.ts\npython\tb/two.py\nbash\tc/three.sh\ngo\td/four.go\ndotnet\te/Five.cs\nother\tf/notes.md\ntypescript\tg/six.MJS\nother\th/Makefile\nother\ti/data.JSON')" "$out"

out="$(bash "$SCRIPT" --disable python a/one.ts b/two.py)"
assert_eq "--disable drops the language" "$(printf 'typescript\ta/one.ts')" "$out"

out="$(bash "$SCRIPT" --disable other a/one.ts f/notes.md)"
assert_eq "--disable other drops the catch-all language" "$(printf 'typescript\ta/one.ts')" "$out"

out="$(bash "$SCRIPT" --globs 'bash=scripts/**/*.bats,*.zsh' scripts/x/y.bats top.zsh other.sh)"
assert_eq "--globs replaces the extension map for that language" \
  "$(printf 'bash\tscripts/x/y.bats\nbash\ttop.zsh')" "$out"

ext_files=() ext_expected=""
for pair in ts:typescript tsx:typescript mts:typescript cts:typescript js:typescript jsx:typescript \
  mjs:typescript cjs:typescript py:python pyi:python sh:bash bash:bash go:go cs:dotnet txt:other; do
  ext_files+=("x.${pair%%:*}")
  ext_expected+="${pair#*:}"$'\t'"x.${pair%%:*}"$'\n'
done
assert_eq "every mapped extension without --globs" "${ext_expected%$'\n'}" "$(bash "$SCRIPT" "${ext_files[@]}")"
assert_eq "an unrelated --globs classifies every extension the same way" \
  "${ext_expected%$'\n'}" "$(bash "$SCRIPT" --globs 'custom=*.zzz' "${ext_files[@]}")"

out="$(bash "$SCRIPT" $'dir\x5cwin.py')"
assert_eq "backslashes are normalized to forward slashes" "$(printf 'python\tdir/win.py')" "$out"

out="$(bash "$SCRIPT")"
rc=$?
assert_eq "no files is an empty result with exit 0" "0:" "$rc:$out"

bash "$SCRIPT" --globs nonsense a.py >/dev/null 2>&1
assert_eq "malformed --globs is a usage error" "2" "$?"

err_file="$(mktemp)"
trap 'rm -f "$err_file"' EXIT
out="$(bash "$SCRIPT" --globs 'python=[z-a]' a.py 2>"$err_file")"
rc=$?
err="$(cat "$err_file")"
assert_eq "an uncompilable glob exits 2 rather than measuring nothing" "2:" "$rc:$out"
assert_contains "the message names the glob that could not be used" "$err" "[z-a]"

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
exit $((FAILED > 0 ? 1 : 0))
