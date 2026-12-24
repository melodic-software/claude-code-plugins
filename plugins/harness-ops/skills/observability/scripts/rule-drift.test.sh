#!/usr/bin/env bash

set -uo pipefail
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
readonly SUT="$SCRIPT_DIR/rule-drift.sh"

# shellcheck source=plugins/harness-ops/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s — expected %q got %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

REPO="$TMP/repo"
mkdir -p "$REPO/.claude/rules" "$REPO/scripts" "$REPO/docs"
git -C "$REPO" init -q
printf 'x\n' >"$REPO/scripts/present.sh"
printf 'x\n' >"$REPO/docs/guide.md"
cat >"$REPO/.claude/rules/tracked.md" <<'EOF'
Run `scripts/present.sh` before a push. `scripts/missing.sh` is gone.
EOF
cat >"$REPO/.claude/rules/plugin.md" <<'EOF'
Before adding `"modules"` to a plugin's `hooks/hooks.json`, read the convention.
EOF
cat >"$REPO/.claude/rules/foreign.md" <<'EOF'
Canonical record of the contract:
`components/policy/policy.json` in
`other-org/standards`.

`docs/absent.md` in `docs/guide.md` is still checked here.
EOF
git -C "$REPO" add -A

out="$(bash "$SUT" --root "$REPO")"
rc=$?
assert_exit "drift found => exit 1" 1 "$rc"
assert_contains "untracked repo path is drift" "$out" "DRIFT: tracked.md cites scripts/missing.sh"
assert_not_contains "tracked path is not drift" "$out" "scripts/present.sh"
assert_not_contains "a plugin's path is not drift" "$out" "hooks/hooks.json"
assert_not_contains "a path in another repository is not drift" "$out" "components/policy/policy.json"
assert_contains "'in' naming a path of this repo still checks the citation" "$out" "DRIFT: foreign.md cites docs/absent.md"
assert_contains "checked count covers every citation" "$out" "checked: 6 citation(s)"

printf '%s\r\n' "Read a plugin's \`hooks/hooks.json\` first." "" "This repo ships \`hooks/hooks.json\` too." \
  >"$REPO/.claude/rules/crlf.md"
out="$(bash "$SUT" --root "$REPO")"
assert_contains "CRLF blank line still ends the paragraph a plugin qualifier covers" "$out" \
  "DRIFT: crlf.md cites hooks/hooks.json"
rm "$REPO/.claude/rules/crlf.md"

cat >"$REPO/.claude/rules/forms.md" <<'EOF'
Tracked: `./scripts/present.sh` and `docs/../docs/guide.md`. Untracked: `./scripts/gone.sh`.
Outside: `../../elsewhere.md`. In a tracked owner: `docs/none.md` in `docs/guide.md`.
EOF
out="$(bash "$SUT" --root "$REPO" 2>&1 | grep -F forms.md)"
assert_eq "dotted path forms resolve and an out-of-tree path is drift" \
  "$(printf 'DRIFT: forms.md cites %s: not tracked\n' ./scripts/gone.sh ../../elsewhere.md docs/none.md)" "$out"
rm "$REPO/.claude/rules/forms.md"

rm "$REPO/.claude/rules/tracked.md" "$REPO/.claude/rules/foreign.md"
out="$(bash "$SUT" --root "$REPO")"
rc=$?
assert_exit "no drift => exit 0" 0 "$rc"
assert_contains "no drift line" "$out" "No drift detected."

mkdir -p "$TMP/norules"
git -C "$TMP/norules" init -q
bash "$SUT" --root "$TMP/norules" >/dev/null 2>&1
assert_exit "no rules directory => exit 2" 2 "$?"
assert_eq "a root outside a git work tree is named in the error" \
  "ERROR: not a git work tree: $TMP/missing" "$(bash "$SUT" --root "$TMP/missing" 2>&1)"
bash "$SUT" --bogus >/dev/null 2>&1
assert_exit "unknown argument => exit 2" 2 "$?"

printf '\n%d passed, %d failed\n' "$((CASE_NUM - FAILED))" "$FAILED"
[[ "$FAILED" -eq 0 ]]
