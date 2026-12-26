#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/audit.sh"

# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

if ! command -v jq >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1; then
  echo "SKIP: jq and python3 are required" >&2
  exit 0
fi

copy_scripts() {
  local real
  mkdir -p "$1"
  for real in "$SCRIPT_DIR"/*.{sh,awk,jq,py}; do
    case "$(basename "$real")" in
      *.test.sh) continue ;;
      *) cp "$real" "$1/" ;;
    esac
  done
}
settings_repo() {
  mkdir -p "$1/.claude"
  cat >"$1/.claude/settings.json"
  git -C "$1" init -q -b main
  git -C "$1" add .claude/settings.json
  git -C "$1" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m init
}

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
assert_contains "the plane lint keeps its status token" "$OUT" "checks_run=13 status="
assert_contains "the diff keeps its own DIFF-NOTE records" "$OUT" "DIFF-NOTE:"

STUB_DIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$STUB_DIR"' EXIT
copy_scripts "$STUB_DIR"
cat >"$STUB_DIR/permission-state.sh" <<'STUB'
#!/usr/bin/env bash
echo "ERROR: jq required" >&2
exit 2
STUB

rc=0
OUT_FAIL=$(bash "$STUB_DIR/audit.sh" 2>"$STUB_DIR/fail.err") || rc=$?
assert_exit "a failed inventory propagates its exit status" 2 "$rc"
assert_not_contains "and no stage output is printed" "$OUT_FAIL" "====="
assert_contains "the error names the real status, not 0" "$(cat "$STUB_DIR/fail.err")" "failed (exit 2)"

REPO_FIX="$STUB_DIR/target-repo"
settings_repo "$REPO_FIX" <<'JSON'
{
  "disableAutoMode": true,
  "permissions": {
    "allow": ["Bash(*)"]
  }
}
JSON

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
SCHEMA_FILE="$ROOT_TOP/schemas/candidate-handoff/candidate-handoff.schema.json"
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

NOCLAUDE_BIN="$STUB_DIR/noclude-bin"
mkdir -p "$NOCLAUDE_BIN"
for tool in bash python3 mktemp rm cat tr tail dirname git; do
  if command -v "$tool" >/dev/null 2>&1; then
    ln -sf "$(command -v "$tool")" "$NOCLAUDE_BIN/$tool"
  fi
done
SKIP_OUT="$STUB_DIR/block-skipped.json"
rc=0
(env -u AUTOMODE_CONFIG_FIXTURE -u AUTOMODE_DEFAULTS_FIXTURE PATH="$NOCLAUDE_BIN" bash "$SCRIPT" --repo "$REPO_FIX" --json --unattended --block >"$SKIP_OUT") || rc=$?
assert_exit "--block with claude absent exits 0" 0 "$rc"
assert_eq "--block with claude absent reports status=gap" "gap" "$(jq -r '.status' "$SKIP_OUT")"
assert_eq "--block with claude absent records block-lint-skipped gap" "block-lint-skipped" "$(jq -r '.gaps[0].code' "$SKIP_OUT")"

printf '{not json\n' >"$STUB_DIR/bad.json"
printf '{}\n' >"$STUB_DIR/empty-obj.json"
printf '[]\n' >"$STUB_DIR/array.json"
printf '{"allow":"not-a-list","soft_deny":[]}\n' >"$STUB_DIR/partial.json"

block_json() {
  AUTOMODE_CONFIG_FIXTURE="$STUB_DIR/$1" AUTOMODE_DEFAULTS_FIXTURE="$STUB_DIR/empty-obj.json" \
    bash "$SCRIPT" --repo "$REPO_FIX" --json --unattended --block
}
assert_block_gap() {
  local label="$1" status="$3" code="$4" out
  out=$(block_json "$2")
  assert_eq "$label block-lint reports status=$status" "$status" "$(jq -r '.status' <<<"$out")"
  assert_eq "$label block-lint records $code gap" "$code" "$(jq -r '.gaps[0].code' <<<"$out")"
}
assert_block_gap unparsable bad.json gap block-lint-unparsable
assert_block_gap unexpected-shape array.json gap block-lint-unexpected-shape
assert_block_gap partial partial.json partial block-lint-partial

READ_OUT=$(block_json empty-obj.json)
assert_eq "clean read block-lint reports status=ok" "ok" "$(jq -r '.status' <<<"$READ_OUT")"
assert_eq "clean read block-lint has empty gaps" "0" "$(jq -r '.gaps | length' <<<"$READ_OUT")"

CRED_REPO="$STUB_DIR/cred-repo"
printf '{}\n' | settings_repo "$CRED_REPO"
git -C "$CRED_REPO" remote add origin "https://user:tok_example_sentinel@git.example.com/project.git"

CRED_OUT="$STUB_DIR/cred-handoff.json"
ARGV_STUB="$STUB_DIR/argv-stub"
ARGV_LOG="$STUB_DIR/python-argv.log"
mkdir -p "$ARGV_STUB"
printf '#!%s\nprintf "%%s\\n" "$*" >>"%s"\nexec "%s" "$@"\n' "$real_bash" "$ARGV_LOG" "$(command -v python3)" >"$ARGV_STUB/python3"
chmod +x "$ARGV_STUB/python3"
rc=0
PATH="$ARGV_STUB:$PATH" bash "$SCRIPT" --repo "$CRED_REPO" --json --unattended --lint >"$CRED_OUT" || rc=$?
assert_exit "credentialed remote --lint --json exits 0" 0 "$rc"
CRED_BODY="$(cat "$CRED_OUT")"
assert_not_contains "credentialed remote never leaks @ to stdout" "$CRED_BODY" "@"
assert_not_contains "credentialed remote never leaks token to stdout" "$CRED_BODY" "tok_example_sentinel"
CRED_ARGV="$(cat "$ARGV_LOG")"
assert_contains "the python3 arguments of the report step are recorded" "$CRED_ARGV" "audit_json.py"
assert_not_contains "credentialed remote never puts the token on a command line" "$CRED_ARGV" "tok_example_sentinel"
assert_eq "credentialed single-segment remote normalizes to host/project" "git.example.com/project" "$(jq -r '.repo' "$CRED_OUT")"

git -C "$CRED_REPO" remote set-url origin "git@github.com:acme-org/sample-repo.git"
SCP_OUT="$STUB_DIR/scp-handoff.json"
bash "$SCRIPT" --repo "$CRED_REPO" --json --unattended --lint >"$SCP_OUT"
assert_eq "scp-style remote normalizes to owner/repo" "acme-org/sample-repo" "$(jq -r '.repo' "$SCP_OUT")"

OUT=$(bash "$SCRIPT" --repo "$REPO_FIX" --scopes --block)
assert_contains "--scopes --block runs the block lint" "$OUT" "===== autoMode block lint ====="

MANAGED_STUB_DIR="$STUB_DIR/managed-stubs"
copy_scripts "$MANAGED_STUB_DIR"
MANAGED_RECORDS="$STUB_DIR/managed-records.txt"
printf '#!/usr/bin/env bash\ncat "%s"\n' "$MANAGED_RECORDS" >"$MANAGED_STUB_DIR/permission-state.sh"
managed_json() {
  cat >"$MANAGED_RECORDS"
  bash "$MANAGED_STUB_DIR/audit.sh" --repo "$REPO_FIX" --json --unattended --managed
}

rc=0
MANAGED_NONE_OUT=$(
  managed_json <<'EOF'
managed file absent /etc/claude-code/managed-settings.json
user settings absent /tmp/test-home/.claude/settings.json
EOF
) || rc=$?
assert_exit "--managed with no-local-policy exits 0" 0 "$rc"
assert_eq "--managed with no-local-policy reports status=gap (not ok)" "gap" "$(jq -r '.status' <<<"$MANAGED_NONE_OUT")"
assert_eq "--managed with no-local-policy records managed-conformance-no-local-policy gap" \
  "managed-conformance-no-local-policy" "$(jq -r '.gaps[0].code' <<<"$MANAGED_NONE_OUT")"

rc=0
MANAGED_INC_OUT=$(
  managed_json <<'EOF'
managed file unreadable /etc/claude-code/managed-settings.json
user settings absent /tmp/test-home/.claude/settings.json
EOF
) || rc=$?
assert_exit "--managed with incomplete surface exits 0" 0 "$rc"
assert_eq "--managed with incomplete surface reports status=gap" "gap" "$(jq -r '.status' <<<"$MANAGED_INC_OUT")"
assert_contains "--managed with incomplete surface records managed-conformance-incomplete gap" \
  "$(jq -r '.gaps[].code' <<<"$MANAGED_INC_OUT")" "managed-conformance-incomplete"

rc=0
MANAGED_READ_OUT=$(
  managed_json <<'EOF'
managed file present /etc/claude-code/managed-settings.json
rule managed file deny Bash(rm -rf:*)
user settings absent /tmp/test-home/.claude/settings.json
EOF
) || rc=$?
assert_exit "--managed with readable managed policy exits 0" 0 "$rc"
assert_eq "--managed with readable managed policy reports status=ok" "ok" "$(jq -r '.status' <<<"$MANAGED_READ_OUT")"
assert_eq "--managed with readable managed policy has empty gaps" "0" "$(jq -r '.gaps | length' <<<"$MANAGED_READ_OUT")"

gap_line() { jq -r --arg code "$1" '.gaps[] | select(.code == $code) | "\(.surface)|\(.detail)"'; }
managed_gap() {
  printf '#!/usr/bin/env bash\ncat >/dev/null\n%s\n' "$1" >"$MANAGED_STUB_DIR/managed-conformance.sh"
  managed_json <<<"user settings invalid-json /tmp/test-home/.claude/settings.json" 2>/dev/null
}
GAP_OUT=$(managed_gap 'echo "MANAGED-NOTE: a stub note"')
assert_eq "an unreadable scope is a gap with its surface and path" \
  "user:settings|permission surface user:settings status is invalid-json (/tmp/test-home/.claude/settings.json)" \
  "$(gap_line scope-invalid-json <<<"$GAP_OUT")"
assert_eq "a conformance run without a summary carries its notes" \
  "managed-conformance|MANAGED-NOTE: a stub note" "$(gap_line managed-conformance-missing-summary <<<"$GAP_OUT")"
assert_eq "a silent conformance run says the summary is missing" \
  "managed-conformance|managed-conformance.sh exited 0 without a summary status line" \
  "$(managed_gap ':' | gap_line managed-conformance-missing-summary)"
assert_eq "a failed conformance run is a stage-failed gap" \
  "managed-conformance|stub broke" "$(managed_gap 'echo "stub broke" >&2; exit 3' | gap_line stage-failed)"
printf '#!/usr/bin/env bash\n' >"$MANAGED_STUB_DIR/automode-block-lint.sh"
assert_eq "a silent block lint says the summary is missing" \
  "automode-block-lint|automode-block-lint.sh exited 0 without a summary status line" \
  "$(bash "$MANAGED_STUB_DIR/audit.sh" --repo "$REPO_FIX" --json --unattended --block | gap_line block-lint-missing-summary)"
assert_contains "a partial block lint names its unusable section" \
  "$(block_json partial.json | gap_line block-lint-partial)" "automode-block-lint|BLOCK-NOTE: section(s) allow (str)"

report_and_exit
