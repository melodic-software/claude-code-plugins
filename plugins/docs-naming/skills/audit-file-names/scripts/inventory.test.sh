#!/usr/bin/env bash
# test-scope: plugins/docs-naming/skills/audit-file-names/scripts/fixtures/tree/*
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG CLAUDE_PLUGIN_OPTION_FILE_NAMES
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SCRIPT_DIR/inventory.sh"
BUILD="$SCRIPT_DIR/fixtures/build-fixture.sh"
EDIT_CONFIG="$SCRIPT_DIR/fixtures/edit-config.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=plugins/docs-naming/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"

root="$(new_fixture)"
out="$(bash "$SUT" --root "$root" 2>"$TEST_TMPDIR/err")"

assert_lacks "the clean fixture does not warn about an empty root" "$(cat "$TEST_TMPDIR/err")" "empty root"
assert_eq "three offenders are found" "3" "$(printf '%s\n' "$out" | grep -c '^OFFENDER')"
assert_contains "an UPPER-KEBAB name is proposed in lower kebab" "$out" "OFFENDER	docs/Alpha-One.md	docs/alpha-one.md"
assert_contains "an all-caps name is proposed in lower kebab" "$out" "OFFENDER	docs/BETA.md	docs/beta.md"
assert_contains "an underscore becomes a hyphen" "$out" "OFFENDER	docs/Gamma_Three.md	docs/gamma-three.md"

assert_contains "a conventional uppercase basename is exempt" "$out" "EXEMPT	docs/README.md	exempt_basenames"
assert_contains "a tree listed in exempt_paths is exempt by path" "$out" "EXEMPT	docs/frozen/t/NOTES.md	exempt_paths"
assert_contains "a code file is exempt by extension" "$out" "EXEMPT	docs/tool.py	exempt_extensions"

assert_lacks "an already-legal dotted stem is not an offender" "$out" "docs/v1.2.schema.json	docs/"
assert_lacks "a legal historical record is not an offender" "$out" "OFFENDER	docs/adr/0001-historical.md"
assert_eq "no collision is reported on the clean tree" "0" "$(printf '%s\n' "$out" | grep -c '^COLLISION')"
assert_contains "the scanned count and roots are reported" "$out" "SCANNED	9	docs"

assert_eq "the tree is byte-identical after an inventory" "" "$(git -C "$root" status --porcelain)"

out="$(bash "$SUT" --root "$root" --config "$SCRIPT_DIR/fixtures/config.json")"
assert_eq "an explicit --config resolves the same three offenders" "3" "$(printf '%s\n' "$out" | grep -c '^OFFENDER')"

root="$(new_fixture collision)"
out="$(bash "$SUT" --root "$root")"
rc=$?
assert_contains "a proposal colliding with an existing path is reported" "$out" "COLLISION	docs/beta.md	docs/beta.md"
assert_eq "no offender is proposed while a collision stands" "0" "$(printf '%s\n' "$out" | grep -c '^OFFENDER')"
assert_eq "a collision still exits 0: it is a finding, not a crash" "0" "$rc"

root="$(new_fixture)"
bash "$EDIT_CONFIG" "$root" '.file_names.exempt_basenames = ["README.md"] | .file_names.exempt_extensions = []'
out="$(bash "$SUT" --root "$root")"
assert_lacks "an extension dropped from the config is no longer exempt" "$out" "EXEMPT	docs/tool.py"

root="$(new_fixture)"
bash "$EDIT_CONFIG" "$root" '.file_names.roots = ["build"]'
out="$(bash "$SUT" --root "$root")"
assert_eq "a different root inventories a different tree" "0" "$(printf '%s\n' "$out" | grep -c '^OFFENDER')"
assert_contains "the reported roots follow the configuration" "$out" "SCANNED	1	build"

root="$(new_fixture)"
mkdir -p "$root/tools/fixtures" "$root/docs/fixtures"
for f in tools/Notes_Here.md tools/LOUD.MD tools/fixtures/Kept_Name.md docs/fixtures/Judged_Name.md tools/Other_File.txt; do
  printf 'x\n' >"$root/$f"
done
git -C "$root" add -A
git -C "$root" commit -qm extra
bash "$EDIT_CONFIG" "$root" '.file_names.roots += [{"path": ".", "extensions": ["md"], "exempt_paths": ["**/fixtures/**"]}]'
out="$(bash "$SUT" --root "$root")"
assert_contains "a markdown file outside docs is an offender" "$out" "OFFENDER	tools/Notes_Here.md	tools/notes-here.md"
assert_contains "the extension filter matches in any case" "$out" "OFFENDER	tools/LOUD.MD	tools/loud.md"
assert_contains "a root's exempt path is exempt" "$out" "EXEMPT	tools/fixtures/Kept_Name.md	root exempt_paths"
assert_contains "a path another root claims stays judged" "$out" "OFFENDER	docs/fixtures/Judged_Name.md	docs/fixtures/judged-name.md"
assert_lacks "an extension the root does not claim is out of scope" "$out" "tools/Other_File.txt"
assert_lacks "a tools/ script is out of the markdown root" "$out" "tools/gen.sh"
assert_contains "the reported roots label the extension filter" "$out" "SCANNED	15	docs,. (*.md)"

for ex in '**/zzz/**' '**/fixtures/**'; do
  root="$(new_fixture)"
  mkdir -p "$root/tools/fixtures"
  printf 'x\n' >"$root/tools/Notes_Here.md"
  printf 'x\n' >"$root/tools/fixtures/Kept_Name.md"
  git -C "$root" add -A
  git -C "$root" commit -qm extra
  bash "$EDIT_CONFIG" "$root" --arg ex "$ex" '.file_names.roots += [{"path": "tools", "extensions": ["md"], "exempt_paths": [$ex]}]'
  out="$(bash "$SUT" --root "$root")"
  assert_contains "a nested root still judges its offender ($ex)" "$out" "OFFENDER	tools/Notes_Here.md	tools/notes-here.md"
  if [[ "$ex" == '**/zzz/**' ]]; then
    assert_contains "an exempt glob matching nothing exempts nothing" "$out" "OFFENDER	tools/fixtures/Kept_Name.md"
  else
    assert_contains "a nested root's exempt glob exempts its path" "$out" "EXEMPT	tools/fixtures/Kept_Name.md	root exempt_paths"
  fi
done

for bad in '"../x"' '{"path": ".", "exempt_paths": ["/abs/**"]}'; do
  root="$(new_fixture)"
  bash "$EDIT_CONFIG" "$root" --argjson r "$bad" '.file_names.roots += [$r]'
  bash "$SUT" --root "$root" >/dev/null 2>&1
  assert_eq "a root outside the repository fails the audit ($bad)" "2" "$?"
done

root="$(new_fixture)"
bash "$EDIT_CONFIG" "$root" '.file_names.roots = ["nowhere"]'
out="$(bash "$SUT" --root "$root" 2>"$TEST_TMPDIR/err")"
rc=$?
assert_eq "an empty root still exits 0" "0" "$rc"
assert_contains "an empty root still prints the SCANNED row" "$out" "SCANNED	0	nowhere"
assert_contains "an empty root warns on stderr" "$(cat "$TEST_TMPDIR/err")" "this is an empty root, not a clean tree"

root="$(new_fixture)"
git -C "$root" rm -rq docs
out="$(bash "$SUT" --root "$root" 2>"$TEST_TMPDIR/err")"
rc=$?
assert_eq "a configured root with every tracked file removed exits 0" "0" "$rc"
assert_contains "a configured root with no tracked files reports zero scanned" "$out" "SCANNED	0	docs"
assert_contains "a configured root with no tracked files warns on stderr" "$(cat "$TEST_TMPDIR/err")" "this is an empty root, not a clean tree"

assert_exits "--help exits 0" 0 bash "$SUT" --help
assert_exits "an unknown argument exits 2" 2 bash "$SUT" --frobnicate
assert_exits "a root that is not a git repository exits 2" 2 bash "$SUT" --root "$TEST_TMPDIR"

root="$(new_fixture)"
bash "$EDIT_CONFIG" "$root" '.file_names.rule = "SCREAMING_SNAKE"'
assert_exits "an unimplemented rule exits 2 rather than guessing" 2 bash "$SUT" --root "$root"

_repo_root="$SCRIPT_DIR"
while [[ -n "$_repo_root" && ! -f "$_repo_root/.claude-plugin/marketplace.json" ]]; do _repo_root="${_repo_root%/*}"; done
[[ -n "$_repo_root" ]] || {
  echo 'cannot locate repo root (.claude-plugin/marketplace.json)' >&2
  exit 2
}
SCHEMA="$_repo_root/docs/contracts/candidate-handoff/candidate-handoff.schema.json"
validator="${CHECK_JSONSCHEMA_BIN:-check-jsonschema}"
assert_handoff_valid() {
  local file="$TEST_TMPDIR/envelope-$CASES.json" verdict
  printf '%s\n' "$2" >"$file"
  if ! command -v "$validator" >/dev/null 2>&1 || [[ ! -f "$SCHEMA" ]]; then
    printf 'skip: %s (%s or the schema is missing)\n' "$1" "$validator"
    return
  fi
  verdict="$("$validator" --schemafile "$SCHEMA" "$file" 2>&1)" && verdict=valid
  assert_eq "$1" "valid" "$verdict"
}

root="$(new_fixture)"
tsv="$(bash "$SUT" --root "$root")"
json="$(bash "$SUT" --repo "$root" --json --unattended)"
assert_eq "--json prints one JSON document" "candidate-handoff/v1" "$(jq -r '.schema_version' <<<"$json")"
assert_handoff_valid "the --json envelope validates against candidate-handoff/v1" "$json"
assert_eq "the envelope names its producer" "docs-naming/audit-file-names/skills/audit-file-names/scripts/inventory.sh" \
  "$(jq -r '.producer | "\(.plugin)/\(.skill)/\(.script)"' <<<"$json")"
assert_eq "a clean run's status is ok" "ok" "$(jq -r '.status' <<<"$json")"
assert_eq "each OFFENDER row is one candidate, in TSV order" \
  "$(printf '%s\n' "$tsv" | awk -F'\t' '$1 == "OFFENDER" {print $2 "\t" $3}')" \
  "$(jq -r '.candidates[] | "\(.locations[0].path)\t\(.metrics.proposed)"' <<<"$json")"
assert_eq "an offender candidate has a stable id and its dimension" "file-name-rule:docs/Alpha-One.md file-name-rule" \
  "$(jq -r '.candidates[0] | "\(.id) \(.dimension)"' <<<"$json")"
assert_eq "the envelope reports the scanned count" "9" "$(jq -r '.candidates[0].metrics.scanned' <<<"$json")"
assert_eq "the tree is byte-identical after a --json --unattended run" "" "$(git -C "$root" status --porcelain)"

root="$(new_fixture collision)"
json="$(bash "$SUT" --repo "$root" --json)"
assert_handoff_valid "a collision envelope validates" "$json"
assert_eq "a collision is a human-gated candidate and no offender is proposed" "file-name-collision:docs/beta.md true" \
  "$(jq -r '[.candidates[] | "\(.id) \(.human_gated)"] | join(",")' <<<"$json")"

root="$(new_fixture)"
bash "$EDIT_CONFIG" "$root" '.file_names.roots = ["nowhere"]'
json="$(bash "$SUT" --repo "$root" --json 2>/dev/null)"
assert_handoff_valid "an empty-root envelope validates" "$json"
assert_eq "an empty root is a gap, not a clean tree" "gap root-empty" "$(jq -r '"\(.status) \(.gaps[0].code)"' <<<"$json")"

json="$(bash "$SUT" --repo "$TEST_TMPDIR" --json --unattended)"
rc=$?
assert_eq "a --json run outside a git repository still exits 0" "0" "$rc"
assert_handoff_valid "a not-a-repository envelope validates" "$json"
assert_eq "a --json run outside a git repository is a gap" "gap not-a-repository" "$(jq -r '"\(.status) \(.gaps[0].code)"' <<<"$json")"
assert_exits "an unreadable --repo is a usage error" 2 bash "$SUT" --repo "$TEST_TMPDIR/missing" --json

root="$(new_fixture)"
printf 'x\n' >"$root/docs/é_A.md"
git -C "$root" add -A
crlf_jq="$(crlf_jq_dir "$TEST_TMPDIR")" || exit 2
out="$(PATH="$crlf_jq:$PATH" bash "$SUT" --root "$root" 2>&1)"
assert_contains "a non-ASCII name is reported as written, with a CRLF jq" "$out" "OFFENDER	docs/é_A.md	docs/é-a.md"

root="$TEST_TMPDIR/scale"
mkdir -p "$root/docs/frozen" "$root/tools/kept"
jq '.file_names.roots = ["docs", {"path": "tools", "extensions": ["md"], "exempt_paths": ["tools/kept/**"]}]' \
  "$SCRIPT_DIR/fixtures/config.json" >"$root/config.json"
for i in $(seq 1 2500); do
  : >"$root/docs/frozen/Frozen_$i.md"
  : >"$root/tools/kept/Kept_$i.md"
  : >"$root/docs/name-$i.md"
  : >"$root/docs/Off_$i.md"
done
git -C "$root" init -q
git -C "$root" add -A
git -C "$root" -c user.email=f@example.invalid -c user.name=f -c commit.gpgsign=false commit -qm scale
start="$(date +%s%N)"
out="$(bash "$SUT" --root "$root" --config "$root/config.json")"
end="$(date +%s%N)"
assert_contains "the scale tree scans every path" "$out" "SCANNED	10000	docs,tools (*.md)"
assert_eq "thousands of exempt_paths matches are classified" "2500" "$(printf '%s\n' "$out" | grep -c '	exempt_paths$')"
assert_eq "thousands of root exempt_paths matches are classified" "2500" "$(printf '%s\n' "$out" | grep -c '	root exempt_paths$')"
assert_eq "thousands of offenders are proposed" "2500" "$(printf '%s\n' "$out" | grep -c '^OFFENDER')"
assert_contains "a scale offender is proposed in lower kebab" "$out" "OFFENDER	docs/Off_2500.md	docs/off-2500.md"
assert_eq "thousands of legal names stay silent" "0" "$(printf '%s\n' "$out" | grep -c 'docs/name-')"
if [[ "$start$end" =~ ^[0-9]+$ ]]; then
  elapsed_ms=$(((end - start) / 1000000))
  if [[ "$elapsed_ms" -lt 1000 ]]; then
    pass "ten thousand paths with thousands of exemptions classify in under one second (${elapsed_ms}ms)"
  else
    fail "ten thousand paths with thousands of exemptions classify in under one second" "<1000ms" "${elapsed_ms}ms"
  fi
else
  printf 'skip: date has no nanosecond clock; the scale timing did not run\n'
fi

mkdir -p "$TEST_TMPDIR/partial/skills/audit-file-names/scripts"
ln -s "${SCRIPT_DIR%/*/*/*}/lib" "$TEST_TMPDIR/partial/"
cp "$SUT" "$TEST_TMPDIR/partial/skills/audit-file-names/scripts/"
out="$(bash "$TEST_TMPDIR/partial/skills/audit-file-names/scripts/inventory.sh" --root "$root" 2>&1)"
assert_eq "a copy without its programs refuses to run" "2" "$?"
assert_contains "the refusal names the missing program" "$out" "/audit-file-names/scripts/judge-file-names.awk"

printf '\nPASS=%d FAIL=%d\n' "$((CASES - FAILED))" "$FAILED"
[[ "$FAILED" -eq 0 ]] || exit 1
