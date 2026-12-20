#!/usr/bin/env bash
# test-scope: .claude/settings.json
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/audit.sh"

# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

rc=0
OUT=$(bash "$SCRIPT" --help) || rc=$?
assert_exit "--help exits 0" 0 "$rc"
assert_contains "--help names the read-only default" "$OUT" "every read-only stage"
assert_contains "--help prices the oracle" "$OUT" "SPAWNS A REAL"
assert_contains "--help warns about critique" "$OUT" "truncate or return nothing"

rc=0
ERR=$(bash "$SCRIPT" --not-a-flag 2>&1) || rc=$?
assert_exit "an unknown argument exits 2" 2 "$rc"
assert_contains "and names the argument" "$ERR" "--not-a-flag"

rc=0
OUT=$(bash "$SCRIPT") || rc=$?
assert_exit "a bare run exits 0" 0 "$rc"
assert_contains "the default runs the inventory" "$OUT" "===== Scopes and surfaces ====="
assert_contains "the default runs the merge" "$OUT" "===== Effective set ====="
assert_contains "the default runs the entry diff" "$OUT" "===== Auto-mode entry diff ====="
assert_contains "the default runs the plane lint" "$OUT" "===== Permission-plane lint ====="
assert_contains "the default runs managed conformance" "$OUT" "===== Managed conformance ====="
assert_contains "the default runs the block lint" "$OUT" "===== autoMode block lint ====="

assert_contains "the merge summarized" "$OUT" "merge summary"
assert_contains "the entry diff summarized" "$OUT" "entry-diff summary"
assert_contains "the plane lint summarized" "$OUT" "lint summary"
assert_contains "managed conformance summarized" "$OUT" "managed conformance summary"
assert_contains "the block lint summarized" "$OUT" "automode summary"

assert_eq "the inventory ran exactly once" 1 "$(count_matching "$OUT" 'NOTE: local scope anchored')"

OUT_SCOPES=$(bash "$SCRIPT" --scopes)
assert_contains "--scopes runs the inventory" "$OUT_SCOPES" "===== Scopes and surfaces ====="
assert_not_contains "--scopes stops before the merge" "$OUT_SCOPES" "===== Effective set ====="
assert_not_contains "--scopes stops before the lint" "$OUT_SCOPES" "===== Permission-plane lint ====="

OUT_LINT=$(bash "$SCRIPT" --lint)
assert_contains "--lint runs the lint" "$OUT_LINT" "lint summary"
assert_not_contains "--lint does not run the entry diff" "$OUT_LINT" "entry-diff summary"
assert_not_contains "--lint does not run managed conformance" "$OUT_LINT" "managed conformance summary"

OUT_MANAGED=$(bash "$SCRIPT" --managed)
assert_contains "--managed runs managed conformance" "$OUT_MANAGED" "managed conformance summary"
assert_not_contains "--managed does not run the lint" "$OUT_MANAGED" "lint summary"

OUT_BLOCK=$(bash "$SCRIPT" --block)
assert_contains "--block runs the block lint" "$OUT_BLOCK" "automode summary"
assert_not_contains "--block skips the inventory entirely" "$OUT_BLOCK" "===== Scopes and surfaces ====="

assert_not_contains "the default names no oracle section" "$OUT" "oracle"
assert_not_contains "the default names no critique section" "$OUT" "critique"

assert_contains "the entry diff keeps its status token" "$OUT" "entry-diff summary allow_before="
assert_contains "the plane lint keeps its status token" "$OUT" "checks_run=12 status="
assert_contains "the diff keeps its own DIFF-NOTE records" "$OUT" "DIFF-NOTE:"

STUB_DIR="$(mktemp -d)"
trap 'rm -rf "$STUB_DIR"' EXIT
for real in "$SCRIPT_DIR"/*.sh; do
  case "$(basename "$real")" in
    *.test.sh) continue ;;
    *) cp "$real" "$STUB_DIR/" ;;
  esac
done
cat >"$STUB_DIR/permission-state.sh" <<'STUB'
#!/usr/bin/env bash
echo "ERROR: jq required" >&2
exit 2
STUB

rc=0
OUT_FAIL=$(bash "$STUB_DIR/audit.sh" 2>/dev/null) || rc=$?
assert_exit "a failed inventory propagates its exit status" 2 "$rc"
assert_not_contains "and no stage output is printed" "$OUT_FAIL" "====="

rc=0
ERR_FAIL=$(bash "$STUB_DIR/audit.sh" 2>&1 >/dev/null) || rc=$?
assert_contains "the error names the real status, not 0" "$ERR_FAIL" "failed (exit 2)"

# --- #20901: --repo, --json, --unattended, candidate-handoff/v1 ---
REPO_FIX="$STUB_DIR/target-repo"
mkdir -p "$REPO_FIX/.claude"
git -C "$REPO_FIX" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false init -q -b main
cat >"$REPO_FIX/.claude/settings.json" <<'JSON'
{
  "disableAutoMode": true,
  "permissions": {
    "allow": ["Bash(*)"]
  }
}
JSON
git -C "$REPO_FIX" add .claude/settings.json
git -C "$REPO_FIX" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m init

JSON_OUT="$STUB_DIR/handoff.json"
rc=0
(cd "$STUB_DIR" && bash "$SCRIPT" --repo "$REPO_FIX" --json --unattended >"$JSON_OUT") || rc=$?
assert_exit "--repo --json --unattended exits 0" 0 "$rc"
assert_eq "--repo --json --unattended writes nothing to target repo" "" "$(git -C "$REPO_FIX" status --porcelain)"
assert_eq "schema_version is candidate-handoff/v1" "candidate-handoff/v1" \
  "$(jq -r '.schema_version' "$JSON_OUT")"
assert_eq "producer names harness-config/audit-permission-state" "harness-config/audit-permission-state" \
  "$(jq -r '.producer.plugin + "/" + .producer.skill' "$JSON_OUT")"
assert_contains "lint finding C5-disableType is surfaced as a candidate" "$(cat "$JSON_OUT")" "C5-disableType"

ROOT_TOP="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null || true)"
SCHEMA_FILE="$ROOT_TOP/docs/contracts/candidate-handoff/candidate-handoff.schema.json"
if command -v check-jsonschema >/dev/null 2>&1 && [[ -f "$SCHEMA_FILE" ]]; then
  if check-jsonschema --schemafile "$SCHEMA_FILE" "$JSON_OUT" >/dev/null 2>&1; then
    assert_exit "candidate-handoff/v1 output validates against schema" 0 0
  else
    assert_exit "candidate-handoff/v1 output validates against schema" 0 1
  fi
fi

rc=0
OUT_BAD_REPO=$(bash "$SCRIPT" --repo "$STUB_DIR/no-such-dir" --json 2>/dev/null) || rc=$?
assert_exit "missing --repo exits 2" 2 "$rc"
assert_eq "missing --repo prints empty stdout" "" "$OUT_BAD_REPO"

report_and_exit
