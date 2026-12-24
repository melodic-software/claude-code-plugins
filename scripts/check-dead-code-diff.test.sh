#!/usr/bin/env bash
# test-scope: scripts/check-dead-code-diff.sh scripts/run-lint-repo-hygiene.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
CHECK="$SCRIPT_DIR/check-dead-code-diff.sh"

# shellcheck source=lib/test-harness.sh
. "$SCRIPT_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=test-git-helpers.sh
. "$SCRIPT_DIR/test-git-helpers.sh" || exit 2

tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT
export CI=""

repo="$tmp/repo"
mkdir -p "$repo/src" "$repo/tests" "$tmp/bin"
git_init_test_repo "$repo" || exit 2
printf '%s\n' 'export const alive = 1;' 'export const preexistingUnused = 0;' "const \$store = 0;" 'const listed = 0;' \
  'export {' "  \$store," '  listed,' '};' >"$repo/src/app.mjs"
git -C "$repo" add -A
git -C "$repo" commit -q -m "base"
base_sha="$(git -C "$repo" rev-parse HEAD)"

run_check() {
  rc=0
  out="$(bash "$CHECK" --root "$repo" --base "$base_sha" "$@" 2>&1)" || rc=$?
}

expect() {
  local label="$1" want_rc="$2" needle="$3"
  if ((rc == want_rc)) && [[ "$out" == *"$needle"* ]]; then
    ok "$label"
  else
    bad "$label" "rc=$rc out=$out"
  fi
}

out=""
rc=0
out="$(DIFF_BASE="" bash "$CHECK" --root "$repo" 2>&1)" || rc=$?
expect "empty DIFF_BASE exits 0 with notice" 0 "No diff base"

cat >"$tmp/bin/knip-changed" <<'EOF'
#!/usr/bin/env bash
printf '{"files":[],"issues":[{"file":"src/app.mjs","exports":[{"name":"unusedExport"}],"types":[]}]}'
exit 1
EOF
cat >"$tmp/bin/knip-unrelated" <<'EOF'
#!/usr/bin/env bash
printf '{"files":["src/other.mjs"],"issues":[{"file":"src/other.mjs","exports":[{"name":"old"}],"types":[]}]}'
exit 1
EOF
cat >"$tmp/bin/knip-preexisting" <<'EOF'
#!/usr/bin/env bash
printf '{"files":[],"issues":[{"file":"src/app.mjs","exports":[{"name":"preexistingUnused"},{"name":"$store"},{"name":"listed"}],"types":[]}]}'
exit 1
EOF
chmod +x "$tmp/bin/knip-changed" "$tmp/bin/knip-unrelated" "$tmp/bin/knip-preexisting"

printf 'export const helper = 1;\n' >"$repo/tests/app.mjs"
git -C "$repo" add tests/app.mjs
git -C "$repo" commit -q -m "add test file"
KNIP_BIN="$tmp/bin/missing-knip" run_check --require-tools
expect "a change to test files only needs no knip" 0 "0 changed JS/TS production file(s)"

printf 'export const unusedExport = 2;\n' >>"$repo/src/app.mjs"
git -C "$repo" add src/app.mjs
git -C "$repo" commit -q -m "edit mjs"

KNIP_BIN="$tmp/bin/knip-unrelated" run_check
expect "knip findings outside changed files are filtered out" 0 "dead-code-diff (knip): 1 JS/TS file(s) checked, 0 findings."

KNIP_BIN="$tmp/bin/knip-preexisting" run_check
expect "pre-existing unused exports from base are not blamed on unrelated edits" 0 "dead-code-diff (knip): 1 JS/TS file(s) checked, 0 findings."

KNIP_BIN="$tmp/bin/knip-changed" run_check
expect "knip finding on changed JS/TS file fails with file and export" 1 "src/app.mjs: unused export unusedExport"

expect "a finding says how to fix it" 1 "Fix: delete each unused item above."
expect "the fix covers a default export" 1 "('export default' for a default export)"
expect "the fix covers an export list" 1 "take the name out of the 'export { }' list"
expect "a finding says what is not a fix" 1 "Not a fix: an entry in a knip configuration"

cat >"$tmp/bin/knip-reads-exports" <<'EOF'
#!/usr/bin/env bash
line="$(grep -n '^export const unusedExport' src/app.mjs | cut -d: -f1)"
[[ -z "$line" ]] || finding="{\"name\":\"unusedExport\",\"line\":$line}"
printf '{"issues":[{"file":"src/app.mjs","exports":[%s]}]}' "${finding:-}"
EOF
chmod +x "$tmp/bin/knip-reads-exports"
KNIP_BIN="$tmp/bin/knip-reads-exports" run_check
expect "a finding names the line that knip gives" 1 "src/app.mjs:9: unused export unusedExport"
sed 's/^export const unusedExport/const unusedExport/' "$repo/src/app.mjs" >"$tmp/app.mjs"
cp "$tmp/app.mjs" "$repo/src/app.mjs"
git -C "$repo" commit -qam "drop the export"
KNIP_BIN="$tmp/bin/knip-reads-exports" run_check
expect "dropping the export, as the message says, clears the finding" 0 "0 findings."

KNIP_BIN="$tmp/bin/missing-knip" run_check
expect "missing knip degrades gracefully locally with notice" 0 "knip not installed"

KNIP_BIN="$tmp/bin/missing-knip" run_check --require-tools
expect "missing knip fails closed (exit 2) with --require-tools" 2 "knip is required"

cat >"$tmp/bin/knip-stall" <<'EOF'
#!/usr/bin/env bash
for _ in $(seq 1 200); do
  [[ -e "${KNIP_RELEASE:?}" ]] && break
  sleep 0.05
done
printf '{"files":[],"issues":[]}'
EOF
chmod +x "$tmp/bin/knip-stall"
leak_dir="$tmp/leak"
mkdir -p "$leak_dir"
TMPDIR="$leak_dir" KNIP_BIN="$tmp/bin/knip-stall" KNIP_RELEASE="$tmp/knip-release" \
  bash "$CHECK" --root "$repo" --base "$base_sha" >/dev/null 2>&1 &
check_pid=$!
for _ in $(seq 1 200); do
  [[ -n "$(ls -A "$leak_dir")" ]] && break
  sleep 0.05
done
seen_err="$(ls -A "$leak_dir")"
kill -TERM "$check_pid" 2>/dev/null
wait "$check_pid" 2>/dev/null
: >"$tmp/knip-release"
leftover="$(ls -A "$leak_dir")"
if [[ -n "$seen_err" && -z "$leftover" ]]; then
  ok "a check terminated while knip runs leaves no knip stderr file behind"
else
  bad "a check terminated while knip runs leaves no knip stderr file behind" "seen=${seen_err:-<none>} left=${leftover:-<none>}"
fi

test_harness::report
