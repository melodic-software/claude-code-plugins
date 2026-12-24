#!/usr/bin/env bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/fetch-annotations.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=plugins/source-control/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

command -v jq >/dev/null 2>&1 || skip_suite "jq not installed"

FIXTURE_CHECK_RUNS="$TEST_TMPDIR/check-runs.json"
cat >"$FIXTURE_CHECK_RUNS" <<'JSON'
{
  "total_count": 3,
  "check_runs": [
    {"id": 100, "name": "build", "conclusion": "success", "status": "completed"},
    {"id": 200, "name": "test", "conclusion": "failure", "status": "completed"},
    {"id": 300, "name": "lint", "conclusion": "neutral", "status": "completed"}
  ]
}
JSON

FIXTURE_ANNOT_100="$TEST_TMPDIR/annot-100.json"
echo '[]' >"$FIXTURE_ANNOT_100"

FIXTURE_ANNOT_200="$TEST_TMPDIR/annot-200.json"
cat >"$FIXTURE_ANNOT_200" <<'JSON'
[
  {
    "path": "src/Foo.cs",
    "start_line": 42,
    "end_line": 42,
    "annotation_level": "failure",
    "title": "CS0246",
    "message": "type or namespace 'Bar' could not be found"
  },
  {
    "path": "src/Foo.cs",
    "start_line": 99,
    "end_line": 100,
    "annotation_level": "warning",
    "title": "CS0168",
    "message": "variable declared but never used"
  }
]
JSON

FIXTURE_ANNOT_300="$TEST_TMPDIR/annot-300.json"
cat >"$FIXTURE_ANNOT_300" <<'JSON'
[
  {
    "path": "README.md",
    "start_line": 10,
    "end_line": 10,
    "annotation_level": "notice",
    "title": "MD013",
    "message": "Line length exceeds 80 chars"
  }
]
JSON

FIXTURE_ANNOTFAIL_CHECK_RUNS="$TEST_TMPDIR/check-runs-annotfail.json"
cat >"$FIXTURE_ANNOTFAIL_CHECK_RUNS" <<'JSON'
{
  "total_count": 1,
  "check_runs": [
    {"id": 999, "name": "rate-limited-check", "conclusion": "failure", "status": "completed"}
  ]
}
JSON

FIXTURE_EMPTY_CHECK_RUNS="$TEST_TMPDIR/check-runs-empty.json"
cat >"$FIXTURE_EMPTY_CHECK_RUNS" <<'JSON'
{"total_count": 0, "check_runs": []}
JSON

STUB_DIR="$TEST_TMPDIR/stubs"
mkdir -p "$STUB_DIR"
cat >"$STUB_DIR/gh" <<STUB_EOF
#!/usr/bin/env bash
set -uo pipefail
case "\$1" in
  pr)
    if [[ "\$2" == "view" ]]; then
      pr_num="\$3"
      case "\$pr_num" in
        1) echo "abc1234" ;;
        2) exit 1 ;;
        3) echo "empty5678" ;;
        4) echo "fail9999" ;;
        5) echo "annotfail99" ;;
        6) echo "malformed66" ;;
        *) printf 'gh-stub: unknown pr number %q\n' "\$pr_num" >&2; exit 1 ;;
      esac
      exit 0
    fi
    ;;
  api)
    # Skip --paginate flag if present
    args=()
    for a in "\$@"; do
      [[ "\$a" == "--paginate" ]] && continue
      args+=("\$a")
    done
    set -- "\${args[@]}"
    case "\$2" in
      *commits/abc1234/check-runs*) cat "$FIXTURE_CHECK_RUNS"; exit 0 ;;
      *commits/empty5678/check-runs*) cat "$FIXTURE_EMPTY_CHECK_RUNS"; exit 0 ;;
      *commits/malformed66/check-runs*) echo '{"message": "Bad gateway"}'; exit 0 ;;
      *commits/annotfail99/check-runs*) cat "$FIXTURE_ANNOTFAIL_CHECK_RUNS"; exit 0 ;;
      *check-runs/100/annotations*) cat "$FIXTURE_ANNOT_100"; exit 0 ;;
      *check-runs/200/annotations*) cat "$FIXTURE_ANNOT_200"; exit 0 ;;
      *check-runs/300/annotations*) cat "$FIXTURE_ANNOT_300"; exit 0 ;;
      *check-runs/999/annotations*) printf 'simulated 403 rate-limit\n' >&2; exit 1 ;;
      *) printf 'gh-stub: unknown api path %q\n' "\$2" >&2; exit 1 ;;
    esac
    ;;
  repo)
    if [[ "\$2" == "view" ]]; then
      echo "example-org/example-repo"
      exit 0
    fi
    ;;
  *) printf 'gh-stub: unknown command %q\n' "\$1" >&2; exit 1 ;;
esac
STUB_EOF
chmod +x "$STUB_DIR/gh"

run_script() {
  PATH="$STUB_DIR:$PATH" \
    FETCH_ANNOT_REPO="example-org/example-repo" \
    bash "$SCRIPT" "$@" 2>&1
}

run_script_silent() {
  run_script "$@" >/dev/null 2>&1
}

out=$(run_script 1)
line_count=$(printf '%s\n' "$out" | grep -c '^{' || true)
if [[ "$line_count" -eq 3 ]]; then
  pass "all-mode emits annotations from every check-run with non-empty list"
else
  fail "all-mode emits annotations from every check-run with non-empty list" "3 JSONL lines" "$line_count lines: $out"
fi

out=$(run_script 1 --failed)
line_count=$(printf '%s\n' "$out" | grep -c '^{' || true)
if [[ "$line_count" -eq 2 ]]; then
  pass "--failed filters to failure-conclusion only"
else
  fail "--failed filters to failure-conclusion only" "2 JSONL lines (test annotations)" "$line_count lines: $out"
fi

out=$(run_script 3)
ec=$?
if [[ $ec -eq 0 && -z "${out//[[:space:]]/}" ]]; then
  pass "empty check-runs exits 0 with no output"
else
  fail "empty check-runs exits 0 with no output" "exit 0 + empty out" "exit $ec, out: $out"
fi

run_script_silent
assert_exit "missing pr-number exits 1" 1 "$?"

run_script_silent 2
assert_exit "gh pr view failure exits 2" 2 "$?"

run_script_silent 5
assert_exit "annotations API failure exits 2" 2 "$?"

run_script_silent 4
assert_exit "check-runs API failure exits 2" 2 "$?"

run_script_silent 6
assert_exit "a check-runs response with no check_runs list exits 2" 2 "$?"

out=$(run_script 1)
schema_ok=1
while IFS= read -r line; do
  [[ -z "$line" ]] && continue
  if ! printf '%s' "$line" |
    jq -e 'has("check_run_id") and has("check_run_name") and has("level") and has("path") and has("start_line") and has("title") and has("message")' \
      >/dev/null 2>&1; then
    schema_ok=0
    break
  fi
done <<<"$out"
if [[ $schema_ok -eq 1 ]]; then
  pass "every JSONL line has required schema fields"
else
  fail "every JSONL line has required schema fields" "all lines pass jq schema check" "$out"
fi

name_val=$(printf '%s' "$out" | head -1 | jq -r '.check_run_name')
assert_eq "check_run_name carries the check run's name, not a stringified null" \
  "test" "$name_val"

help_out=$(run_script --help)
help_ec=$?
if [[ $help_ec -eq 0 && "$help_out" == *"0  success"* && "$help_out" == *"1  invalid argument"* &&
  "$help_out" == *"2  gh api call failed"* && "$help_out" == *"5  prerequisite missing (gh, jq)"* ]]; then
  pass "--help emits the full banner through the last documented exit code"
else
  fail "--help emits the full banner through the last documented exit code" \
    "exit 0 + all four exit codes" "exit $help_ec, out: $help_out"
fi

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GH_REPO
export GIT_CEILING_DIRECTORIES="$TEST_TMPDIR"
CHECKOUT="$TEST_TMPDIR/checkout" FORK="$TEST_TMPDIR/fork" NOREMOTE="$TEST_TMPDIR/noremote"
OUTSIDE="$TEST_TMPDIR/outside"
git init -q "$CHECKOUT"
git -C "$CHECKOUT" remote add origin https://github.com/acme/app.git
git init -q "$FORK"
git -C "$FORK" remote add origin https://github.com/me/app.git
git init -q "$NOREMOTE"
mkdir -p "$OUTSIDE"

DIR_STUB_DIR="$TEST_TMPDIR/dir-stubs"
mkdir -p "$DIR_STUB_DIR"
cat >"$DIR_STUB_DIR/gh" <<STUB_EOF
#!/usr/bin/env bash
if [[ "\$1 \$2" == "repo set-default" ]]; then
  echo "No default remote repository has been set." >&2
  exit 0
fi
if [[ "\$1 \$2 \$3" == "pr view 1" ]]; then
  [[ " \$* " == *" -R acme/app "* ]] && { echo abc1234; exit 0; }
  exit 1
fi
[[ "\$1" == api && " \$* " == *" repos/acme/app/"* ]] || exit 1
case "\$*" in
  *commits/abc1234/check-runs*) cat "$FIXTURE_CHECK_RUNS" ;;
  *check-runs/100/annotations*) cat "$FIXTURE_ANNOT_100" ;;
  *check-runs/200/annotations*) cat "$FIXTURE_ANNOT_200" ;;
  *check-runs/300/annotations*) cat "$FIXTURE_ANNOT_300" ;;
  *) exit 1 ;;
esac
STUB_EOF
chmod +x "$DIR_STUB_DIR/gh"

run_outside() {
  (cd "$OUTSIDE" && PATH="$DIR_STUB_DIR:$PATH" bash "$SCRIPT" "$@" 2>&1)
}

out=$(run_outside 1 --dir "$CHECKOUT")
assert_eq "--dir from outside every checkout reads the checkout's repository" 3 "$(printf '%s\n' "$out" | grep -c '^{')"
run_outside 1 >/dev/null
assert_exit "without --dir, a shell outside every checkout still resolves with gh repo view" 2 "$?"
out=$(cd "$OUTSIDE" && PATH="$DIR_STUB_DIR:$PATH" FETCH_ANNOT_REPO=acme/app bash "$SCRIPT" 1 --dir "$FORK" 2>&1)
assert_eq "FETCH_ANNOT_REPO wins over --dir" 3 "$(printf '%s\n' "$out" | grep -c '^{')"
out=$(cd "$OUTSIDE" && PATH="$DIR_STUB_DIR:$PATH" FETCH_ANNOT_REPO=acme/app bash "$SCRIPT" 1 2>&1)
assert_eq "FETCH_ANNOT_REPO without --dir names the repository on the PR head read too" 3 "$(printf '%s\n' "$out" | grep -c '^{')"
out=$(cd "$OUTSIDE" && PATH="$DIR_STUB_DIR:$PATH" GH_REPO=acme/app bash "$SCRIPT" 1 --dir "$FORK" 2>&1)
assert_eq "GH_REPO names the base repository for a fork checkout" 3 "$(printf '%s\n' "$out" | grep -c '^{')"
run_outside 1 --dir "$NOREMOTE" >/dev/null
assert_exit "a --dir checkout with no GitHub remote exits 2" 2 "$?"
run_outside 1 --dir >/dev/null
assert_exit "--dir without a value is a usage error" 1 "$?"
run_outside 1 --dir '' >/dev/null
assert_exit "an empty --dir is a usage error" 1 "$?"
run_outside 1 --dir "$TEST_TMPDIR/missing" >/dev/null
assert_exit "--dir naming no directory is a usage error" 1 "$?"
run_outside 1 --dir "$CHECKOUT" --dir "$FORK" >/dev/null
assert_exit "--dir given twice is a usage error" 1 "$?"

if [[ "${INTEGRATION:-0}" == "1" ]]; then
  if ! command -v gh >/dev/null 2>&1; then
    skip_case "INTEGRATION mode but gh CLI not available"
  elif [[ -z "${GH_TOKEN:-}" ]]; then
    skip_case "INTEGRATION mode but GH_TOKEN not set"
  elif [[ -z "${INTEGRATION_REPO:-}" ]]; then
    skip_case "INTEGRATION mode but INTEGRATION_REPO not set (owner/name)"
  else
    REAL_PR="${INTEGRATION_PR:-}"
    if [[ -z "$REAL_PR" ]]; then
      REAL_PR=$(gh pr list --repo "$INTEGRATION_REPO" --state merged --limit 1 --json number --jq '.[0].number' 2>/dev/null | tr -d '\r\n')
    fi
    if [[ -z "$REAL_PR" || "$REAL_PR" == "null" ]]; then
      skip_case "INTEGRATION mode but could not resolve a merged PR"
    else
      out=$(FETCH_ANNOT_REPO="$INTEGRATION_REPO" \
        bash "$SCRIPT" "$REAL_PR" 2>&1)
      ec=$?
      schema_ok=1
      if [[ -n "${out//[[:space:]]/}" ]]; then
        while IFS= read -r line; do
          [[ -z "$line" ]] && continue
          if ! printf '%s' "$line" |
            jq -e 'has("check_run_id") and has("level") and has("path")' \
              >/dev/null 2>&1; then
            schema_ok=0
            break
          fi
        done <<<"$out"
      fi
      if [[ $ec -eq 0 && $schema_ok -eq 1 ]]; then
        line_count=$(printf '%s\n' "$out" | grep -c '^{' || true)
        pass "INTEGRATION: PR #$REAL_PR returned $line_count annotations via API (schema OK)"
      else
        fail "INTEGRATION: PR #$REAL_PR via API" "exit 0 + schema OK" "exit $ec, schema_ok=$schema_ok, head: $(printf '%s' "$out" | head -3)"
      fi
    fi
  fi
fi

[[ $FAILED -eq 0 ]] || exit 1
exit 0
