#!/usr/bin/env bash
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCAN="$SCRIPT_DIR/dead-code-scan.sh"
FIXTURES="$SCRIPT_DIR/../evals/fixtures"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

FAILED=0
CASE_NUM=0

pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3" >&2
}
assert_exit() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "exit $2" "exit $3"; fi
}
assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "contains: $3" "$2" ;;
  esac
}
assert_not_contains() {
  case "$2" in
    *"$3"*) fail "$1" "absent: $3" "present" ;;
    *) pass "$1" ;;
  esac
}
assert_equal() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "$2" "$3"; fi
}

REAL_PATH="$PATH"
BIN_DIR="$TEST_TMPDIR/bin"
mkdir -p "$BIN_DIR"

cat >"$BIN_DIR/knip" <<'REPLAYER_EOF'
#!/usr/bin/env bash
case "${1:-}" in
--version)
  printf '6.32.2\n'
  exit 0
  ;;
*) ;;
esac
if [[ -n "${FAKE_KNIP_OUT:-}" && -f "${FAKE_KNIP_OUT:-}" ]]; then
  cat "$FAKE_KNIP_OUT"
fi
if [[ -n "${FAKE_KNIP_ERR:-}" && -f "${FAKE_KNIP_ERR:-}" ]]; then
  cat "$FAKE_KNIP_ERR" >&2
fi
exit "${FAKE_KNIP_EXIT:-0}"
REPLAYER_EOF

cat >"$BIN_DIR/vulture" <<'REPLAYER_EOF'
#!/usr/bin/env bash
case "${1:-}" in
--version)
  printf 'vulture 2.16\n'
  exit 0
  ;;
*) ;;
esac
if [[ -n "${FAKE_VULTURE_OUT:-}" && -f "${FAKE_VULTURE_OUT:-}" ]]; then
  cat "$FAKE_VULTURE_OUT"
fi
if [[ -n "${FAKE_VULTURE_ERR:-}" && -f "${FAKE_VULTURE_ERR:-}" ]]; then
  cat "$FAKE_VULTURE_ERR" >&2
fi
exit "${FAKE_VULTURE_EXIT:-0}"
REPLAYER_EOF

cat >"$BIN_DIR/gopls" <<'REPLAYER_EOF'
#!/usr/bin/env bash
case "${1:-}" in
version)
  printf 'golang.org/x/tools/gopls v0.20.0\n'
  exit 0
  ;;
*) ;;
esac
gopls_root="$(git rev-parse --show-toplevel 2>/dev/null)"
if [[ -n "${FAKE_GOPLS_OUT:-}" && -f "${FAKE_GOPLS_OUT:-}" ]]; then
  sed "s|/gopls-fixture|$gopls_root|" "$FAKE_GOPLS_OUT"
fi
if [[ -n "${FAKE_GOPLS_ERR:-}" && -f "${FAKE_GOPLS_ERR:-}" ]]; then
  cat "$FAKE_GOPLS_ERR" >&2
fi
exit "${FAKE_GOPLS_EXIT:-0}"
REPLAYER_EOF

chmod +x "$BIN_DIR/knip" "$BIN_DIR/vulture" "$BIN_DIR/gopls"
PATH="$BIN_DIR:$PATH"
export PATH

init_repo() {
  mkdir -p "$1"
  git -C "$1" init -q >/dev/null 2>&1
  git -C "$1" config user.email 'dead-code-test@example.invalid' >/dev/null 2>&1
  git -C "$1" config user.name 'dead-code-test' >/dev/null 2>&1
}

stage_repo() {
  git -C "$1" add -A >/dev/null 2>&1
}

subshell_hits="$(grep -c -F "\$(dc_lang_of_path" "$SCAN" || true)"
assert_equal "dead-code-scan.sh has zero command-substitution calls to dc_lang_of_path" "0" "$subshell_hits"

ENVOPT_REPO="$TEST_TMPDIR/env-option"
init_repo "$ENVOPT_REPO"
printf '%s\n' '#!/usr/bin/env -S -u PYTHONPATH bash' 'unused_helper() { :; }' >"$ENVOPT_REPO/tool-launcher"
stage_repo "$ENVOPT_REPO"

# shellcheck source=lib/dead-code-shapes.sh
source "$SCRIPT_DIR/lib/dead-code-shapes.sh"
dc_lang_of_path_reply "src/app.ts"
assert_equal "dc_lang_of_path_reply classifies .ts in-process" "ts" "$DC_LANG"
dc_lang_of_path_reply "pkg/mod.py"
assert_equal "dc_lang_of_path_reply classifies .py in-process" "py" "$DC_LANG"
dc_lang_of_path_reply "cmd/main.go"
assert_equal "dc_lang_of_path_reply classifies .go in-process" "go" "$DC_LANG"
dc_lang_of_path_reply "scripts/run.sh"
assert_equal "dc_lang_of_path_reply classifies .sh in-process" "shell" "$DC_LANG"
dc_lang_of_path_reply "scripts/run.ps1"
assert_equal "dc_lang_of_path_reply classifies .ps1 in-process" "pwsh" "$DC_LANG"
dc_lang_of_path_reply "src/Order.cs"
assert_equal "dc_lang_of_path_reply classifies .cs in-process" "cs" "$DC_LANG"
dc_lang_of_path_reply "src/lib.rs"
assert_equal "dc_lang_of_path_reply classifies .rs as nolane" "nolane" "$DC_LANG"
dc_lang_of_path_reply "README.md"
assert_equal "dc_lang_of_path_reply classifies .md as other" "other" "$DC_LANG"
dc_lang_of_path_reply "$ENVOPT_REPO/tool-launcher"
assert_equal "dc_lang_of_path_reply classifies extensionless env-bash script as shell" "shell" "$DC_LANG"

for excl_path in \
  "fixtures/dead.py" \
  "pkg/fixtures/dead.sh" \
  "src/__fixtures__/dead.ts" \
  "__fixtures__/sample.go" \
  "pkg/testdata/dead.go" \
  "testdata/sample.py" \
  "plugins/x/evals/fixtures/dead.sh"; do
  excl_rc=0
  dc_is_excluded_path "$excl_path" || excl_rc=$?
  assert_exit "dc_is_excluded_path excludes $excl_path" 0 "$excl_rc"
done

for keep_path in \
  "src/fixture_helper.py" \
  "src/my_testdata.go" \
  "lib/fixtures_loader.ts" \
  "scripts/check.sh"; do
  keep_rc=0
  dc_is_excluded_path "$keep_path" || keep_rc=$?
  assert_exit "dc_is_excluded_path keeps non-fixture path $keep_path" 1 "$keep_rc"
done

FIX_REPO="$TEST_TMPDIR/fixture-exclusions"
init_repo "$FIX_REPO"
mkdir -p "$FIX_REPO/node_modules" \
  "$FIX_REPO/src" \
  "$FIX_REPO/fixtures" \
  "$FIX_REPO/pkg/fixtures" \
  "$FIX_REPO/src/__fixtures__" \
  "$FIX_REPO/pkg/testdata"
printf 'restored\n' >"$FIX_REPO/node_modules/marker"
printf '%s\n' '{"name":"fixrepo","version":"0.0.0","private":true}' >"$FIX_REPO/package.json"
printf 'module fixrepo\n\ngo 1.21\n' >"$FIX_REPO/go.mod"
printf '%s\n' 'export function liveDeadTs() { return 1; }' >"$FIX_REPO/src/live.ts"
printf '%s\n' 'export function fixtureDeadTs() { return 1; }' >"$FIX_REPO/src/__fixtures__/dead.ts"
printf '%s\n' 'def live_dead_py():' '    return 1' >"$FIX_REPO/src/live.py"
printf '%s\n' 'def fixture_dead_py():' '    return 1' >"$FIX_REPO/fixtures/dead.py"
printf '%s\n' 'def testdata_dead_py():' '    return 1' >"$FIX_REPO/pkg/testdata/dead.py"
printf '%s\n' 'package fixrepo' 'func liveDeadGo() {}' >"$FIX_REPO/src/live.go"
printf '%s\n' 'package testdata' 'func fixtureDeadGo() {}' >"$FIX_REPO/pkg/testdata/dead.go"
printf '%s\n' '#!/usr/bin/env bash' 'live_dead_sh() { :; }' >"$FIX_REPO/src/live.sh"
printf '%s\n' '#!/usr/bin/env bash' 'fixture_dead_sh() { :; }' >"$FIX_REPO/pkg/fixtures/dead.sh"
printf '%s\n' '#!/usr/bin/env bash' 'dunder_fixture_sh() { :; }' >"$FIX_REPO/src/__fixtures__/dead.sh"
printf '%s\n' '#!/usr/bin/env bash' 'testdata_dead_sh() { :; }' >"$FIX_REPO/pkg/testdata/dead.sh"
stage_repo "$FIX_REPO"

FIX_KNIP_OUT="$TEST_TMPDIR/fix-knip.json"
cat >"$FIX_KNIP_OUT" <<'EOF'
{
  "issues": [
    {
      "file": "src/live.ts",
      "exports": [{"name": "liveDeadTs", "line": 1}]
    },
    {
      "file": "src/__fixtures__/dead.ts",
      "exports": [{"name": "fixtureDeadTs", "line": 1}]
    }
  ]
}
EOF
FIX_VUL_OUT="$TEST_TMPDIR/fix-vulture.txt"
cat >"$FIX_VUL_OUT" <<'EOF'
src/live.py:1: unused function 'live_dead_py' (60% confidence)
fixtures/dead.py:1: unused function 'fixture_dead_py' (60% confidence)
pkg/testdata/dead.py:1: unused function 'testdata_dead_py' (60% confidence)
EOF
FIX_GOPLS_OUT="$TEST_TMPDIR/fix-gopls.txt"
cat >"$FIX_GOPLS_OUT" <<'EOF'
/gopls-fixture/src/live.go:2:6-16: function "liveDeadGo" is unused
/gopls-fixture/pkg/testdata/dead.go:2:6-19: function "fixtureDeadGo" is unused
EOF

fix_all_out="$(cd "$FIX_REPO" && FAKE_KNIP_OUT="$FIX_KNIP_OUT" FAKE_VULTURE_OUT="$FIX_VUL_OUT" FAKE_GOPLS_OUT="$FIX_GOPLS_OUT" bash "$SCAN" 2>/dev/null)"
assert_contains "knip excludes __fixtures__/ from input count" "$fix_all_out" "Analyzer: knip | root=. | state=ran | files=1 |"
assert_contains "vulture excludes fixtures/ and testdata/ from input count" "$fix_all_out" "Analyzer: vulture | root=. | state=ran | files=1 |"
assert_contains "gopls excludes testdata/ from input count" "$fix_all_out" "Analyzer: gopls | root=. | state=ran | files=1 |"
assert_contains "grep excludes fixtures/, __fixtures__/, and testdata/ from input count" "$fix_all_out" "Analyzer: grep | root=. | state=ran | files=1 |"
assert_contains "live TS finding survives fixture filtering" "$fix_all_out" "File: src/live.ts"
assert_contains "live Python finding survives fixture filtering" "$fix_all_out" "File: src/live.py"
assert_contains "live Go finding survives fixture filtering" "$fix_all_out" "File: src/live.go"
assert_contains "live shell finding survives fixture filtering" "$fix_all_out" "File: src/live.sh"
assert_not_contains "no __fixtures__ TS finding emitted" "$fix_all_out" "src/__fixtures__/dead.ts"
assert_not_contains "no fixtures/ Python finding emitted" "$fix_all_out" "fixtures/dead.py"
assert_not_contains "no testdata/ Python finding emitted" "$fix_all_out" "pkg/testdata/dead.py"
assert_not_contains "no testdata/ Go finding emitted" "$fix_all_out" "pkg/testdata/dead.go"
assert_not_contains "no fixtures/ shell finding emitted" "$fix_all_out" "pkg/fixtures/dead.sh"
assert_not_contains "no __fixtures__/ shell finding emitted" "$fix_all_out" "src/__fixtures__/dead.sh"
assert_not_contains "no testdata/ shell finding emitted" "$fix_all_out" "pkg/testdata/dead.sh"

SH_REPO="$TEST_TMPDIR/sh-repo"
init_repo "$SH_REPO"
cp "$FIXTURES/dead-and-dynamic.sh" "$SH_REPO/"
printf '#!/usr/bin/env bash\norphan_helper() {\n  :\n}\n' >"$SH_REPO/extra.sh"
stage_repo "$SH_REPO"
root_out="$(cd "$TEST_TMPDIR" && bash "$SCAN" --analyzer grep --root "$SH_REPO" 2>/dev/null)"
repo_exit=0
repo_out="$(cd "$TEST_TMPDIR" && bash "$SCAN" --analyzer grep --repo "$SH_REPO" 2>/dev/null)" || repo_exit=$?
assert_exit "--repo scan exits 0" 0 "$repo_exit"
assert_equal "--repo matches --root output byte-for-byte" "$root_out" "$repo_out"
root_tgt_out="$(cd "$TEST_TMPDIR" && bash "$SCAN" --analyzer grep --root "$SH_REPO" dead-and-dynamic.sh 2>/dev/null)"
repo_tgt_out="$(cd "$TEST_TMPDIR" && bash "$SCAN" --analyzer grep --repo "$SH_REPO" dead-and-dynamic.sh 2>/dev/null)"
assert_equal "--repo resolves relative targets identically to --root" "$root_tgt_out" "$repo_tgt_out"
badrepo_exit=0
badrepo_err="$(bash "$SCAN" --repo "$TEST_TMPDIR/no-such-dir" 2>&1)" || badrepo_exit=$?
assert_exit "--repo that is not a directory exits 2" 2 "$badrepo_exit"
assert_contains "--repo error names --repo" "$badrepo_err" "--repo must be a directory"

json_exit=0
json_all="$(cd "$FIX_REPO" && FAKE_KNIP_OUT="$FIX_KNIP_OUT" FAKE_VULTURE_OUT="$FIX_VUL_OUT" FAKE_GOPLS_OUT="$FIX_GOPLS_OUT" bash "$SCAN" --json 2>/dev/null)" || json_exit=$?
assert_exit "--json scan exits 0" 0 "$json_exit"
json_check_exit=0
json_check_err="$(python3 -c '
import json, sys
d = json.loads(sys.stdin.read())
assert set(["analyzers", "findings", "gaps", "uncovered", "notes", "summary"]).issubset(d.keys()), d.keys()
by_name = {a["name"]: a for a in d["analyzers"]}
assert set(by_name.keys()) == {"knip", "vulture", "gopls", "grep"}, by_name.keys()
for name in ("knip", "vulture", "gopls", "grep"):
    assert by_name[name]["status"] == "ok", by_name[name]
    assert by_name[name]["files"] == 1, by_name[name]
assert by_name["knip"]["count"] == 1, by_name["knip"]
assert by_name["vulture"]["count"] == 1, by_name["vulture"]
assert by_name["gopls"]["count"] == 1, by_name["gopls"]
assert by_name["grep"]["count"] == 2, by_name["grep"]
assert d["gaps"] == [], d["gaps"]
assert d["uncovered"] == [], d["uncovered"]
assert len(d["findings"]) == 5, d["findings"]
for f in d["findings"]:
    assert set(["analyzer", "shape", "path", "line", "symbol", "tier"]).issubset(f.keys()), f
    assert isinstance(f["line"], int) and isinstance(f["tier"], int), f
    assert "fixtures" not in f["path"] and "testdata" not in f["path"], f
by_analyzer = {f["analyzer"]: f for f in d["findings"] if f["shape"] != "unreferenced-file"}
assert by_analyzer["knip"]["symbol"] == "liveDeadTs" and by_analyzer["knip"]["tier"] == 2, by_analyzer["knip"]
assert by_analyzer["vulture"]["symbol"] == "live_dead_py" and by_analyzer["vulture"]["tier"] == 2, by_analyzer["vulture"]
assert by_analyzer["gopls"]["symbol"] == "liveDeadGo" and by_analyzer["gopls"]["tier"] == 1, by_analyzer["gopls"]
assert by_analyzer["grep"]["symbol"] == "live_dead_sh" and by_analyzer["grep"]["tier"] == 1, by_analyzer["grep"]
assert d["summary"]["candidates"]["total"] == 5 and d["summary"]["candidates"]["emitted"] == 5, d["summary"]
' <<<"$json_all" 2>&1)" || json_check_exit=$?
assert_exit "--json multi-analyzer schema, counts, symbols, and fixture exclusions valid" 0 "$json_check_exit"
if [[ "$json_check_exit" -ne 0 ]]; then
  printf '  json check stderr: %s\n' "$json_check_err" >&2
fi

KNIPLESS=""
IFS=':' read -ra _kdirs <<<"$REAL_PATH"
for _kd in "${_kdirs[@]}"; do
  [[ -z "$_kd" ]] && continue
  [[ -x "$_kd/knip" ]] && continue
  KNIPLESS="${KNIPLESS:+$KNIPLESS:}$_kd"
done
TOOL_REPO="$TEST_TMPDIR/no-knip"
init_repo "$TOOL_REPO"
mkdir -p "$TOOL_REPO/node_modules"
printf 'restored\n' >"$TOOL_REPO/node_modules/marker"
printf '%s\n' '{"name":"tool","version":"0.0.0","private":true}' >"$TOOL_REPO/package.json"
printf '%s\n' 'export const only = 1' >"$TOOL_REPO/only.mjs"
stage_repo "$TOOL_REPO"
json_gap_exit=0
json_gap="$(cd "$TOOL_REPO" && PATH="$KNIPLESS" bash "$SCAN" --analyzer knip --json 2>/dev/null)" || json_gap_exit=$?
assert_exit "--json unavailable analyzer scan exits 0" 0 "$json_gap_exit"
json_gap_check=0
python3 -c '
import json, sys
d = json.loads(sys.stdin.read())
assert len(d["analyzers"]) == 1 and d["analyzers"][0]["status"] == "unavailable", d["analyzers"]
assert d["analyzers"][0]["count"] == 0, d["analyzers"]
assert len(d["gaps"]) == 1 and d["gaps"][0]["analyzer"] == "knip", d["gaps"]
assert "knip not resolvable" in d["gaps"][0]["reason"], d["gaps"]
assert d["findings"] == [], d["findings"]
assert len(d["uncovered"]) == 1 and d["uncovered"][0]["path"] == "only.mjs", d["uncovered"]
' <<<"$json_gap" 2>/dev/null || json_gap_check=$?
assert_exit "--json records unavailable analyzer as status=unavailable and explicit gap" 0 "$json_gap_check"

TS_REPO="$TEST_TMPDIR/ts-repo"
init_repo "$TS_REPO"
mkdir -p "$TS_REPO/node_modules"
printf 'restored\n' >"$TS_REPO/node_modules/marker"
printf '%s\n' '{"name":"fixture","version":"0.0.0","private":true}' >"$TS_REPO/package.json"
cp "$FIXTURES/ts-orphan.ts" "$FIXTURES/ts-used.ts" "$FIXTURES/ts-entry.ts" \
  "$FIXTURES/dead-and-dynamic.ts" "$TS_REPO/"
stage_repo "$TS_REPO"

json_deg_check=0
json_deg="$(cd "$TS_REPO" && FAKE_KNIP_OUT="$FIXTURES/knip-report.json" FAKE_KNIP_ERR="$FIXTURES/knip-degraded.stderr.txt" FAKE_KNIP_EXIT=1 bash "$SCAN" --analyzer knip --json 2>/dev/null)"
python3 -c '
import json, sys
d = json.loads(sys.stdin.read())
assert d["analyzers"][0]["status"] == "unavailable" and d["analyzers"][0]["state"] == "degraded", d["analyzers"]
assert d["findings"] == [], d["findings"]
assert len(d["gaps"]) == 1 and d["gaps"][0]["analyzer"] == "knip" and d["gaps"][0]["state"] == "degraded", d["gaps"]
' <<<"$json_deg" 2>/dev/null || json_deg_check=$?
assert_exit "--json records degraded analyzer as unavailable gap with zero findings" 0 "$json_deg_check"

json_cap_check=0
json_cap="$(cd "$TS_REPO" && FAKE_KNIP_OUT="$FIXTURES/knip-report.json" FAKE_KNIP_EXIT=1 bash "$SCAN" --analyzer knip --max 1 --json 2>/dev/null)"
python3 -c '
import json, sys
d = json.loads(sys.stdin.read())
assert len(d["findings"]) == 1, d["findings"]
assert d["analyzers"][0]["count"] == 1, d["analyzers"]
assert d["summary"]["candidates"] == {"total": 3, "emitted": 1, "dropped_by_cap": 2, "cap": 1}, d["summary"]
' <<<"$json_cap" 2>/dev/null || json_cap_check=$?
assert_exit "--json honors --max cap in findings, analyzer count, and summary" 0 "$json_cap_check"

UNATT_REPO="$TEST_TMPDIR/unattended-ro"
init_repo "$UNATT_REPO"
cp "$FIXTURES/dead-and-dynamic.sh" "$UNATT_REPO/"
git -C "$UNATT_REPO" add -A >/dev/null 2>&1
git -C "$UNATT_REPO" commit -q -m "initial" >/dev/null 2>&1
status_before="$(git -C "$UNATT_REPO" status --porcelain)"
unatt_exit=0
unatt_out="$(cd "$TEST_TMPDIR" && TMPDIR="$UNATT_REPO" bash "$SCAN" --unattended --repo "$UNATT_REPO" --analyzer grep --json 2>/dev/null)" || unatt_exit=$?
status_after="$(git -C "$UNATT_REPO" status --porcelain)"
assert_exit "--unattended --repo --json exits 0" 0 "$unatt_exit"
assert_equal "--unattended leaves repository git status unchanged even with TMPDIR in repo" "$status_before" "$status_after"
unatt_json_ok=0
python3 -c '
import json, sys
d = json.loads(sys.stdin.read())
assert d["analyzers"][0]["status"] == "ok" and len(d["findings"]) == 3, d
' <<<"$unatt_out" 2>/dev/null || unatt_json_ok=$?
assert_exit "--unattended --json emits valid JSON with expected findings" 0 "$unatt_json_ok"

if [[ "$FAILED" -eq 0 ]]; then
  printf '\nAll %d checks passed.\n' "$CASE_NUM"
  exit 0
fi
printf '\n%d/%d checks failed.\n' "$FAILED" "$CASE_NUM" >&2
exit 1
