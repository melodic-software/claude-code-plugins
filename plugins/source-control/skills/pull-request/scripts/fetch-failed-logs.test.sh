#!/usr/bin/env bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/fetch-failed-logs.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=plugins/source-control/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

command -v unzip >/dev/null 2>&1 || skip_suite "unzip not installed"
command -v zip >/dev/null 2>&1 || skip_suite "zip not installed"

FIXTURE_BUILD="$TEST_TMPDIR/fixture-build"
mkdir -p "$FIXTURE_BUILD/build/" "$FIXTURE_BUILD/shell _ Bash (tests)/"
{
  printf '2026-05-08T10:00:00Z setup\n'
  printf '##[error]CS0246: type or namespace not found\n'
  printf '##[warning]NU1701: package downgrade\n'
} >"$FIXTURE_BUILD/0_build.txt"
{
  printf '2026-05-08T10:01:00Z tests starting\n'
  printf '##[error]Assert.Equal failure in MyTest\n'
  printf '##[error]Process completed with exit code 1.\n'
} >"$FIXTURE_BUILD/4_shell _ Bash (tests).txt"
printf 'Hosted Compute Agent\nVersion: 20260507.1.0\n' >"$FIXTURE_BUILD/build/system.txt"
printf 'Hosted Compute Agent\nVersion: 20260507.1.0\n' >"$FIXTURE_BUILD/shell _ Bash (tests)/system.txt"

FIXTURE_ZIP="$TEST_TMPDIR/run-logs.zip"
(cd "$FIXTURE_BUILD" && zip -qr "$FIXTURE_ZIP" .)

FIXTURE_JOB_TXT="$TEST_TMPDIR/job-logs.txt"
{
  printf '2026-05-08T10:00:00Z job starting\n'
  printf '##[error]ENOENT path not found\n'
  printf '##[warning]NETSDK1206: deprecated framework\n'
  printf 'job done\n'
} >"$FIXTURE_JOB_TXT"

STUB_DIR="$TEST_TMPDIR/stubs"
mkdir -p "$STUB_DIR"
cat >"$STUB_DIR/gh" <<STUB_EOF
#!/usr/bin/env bash
set -uo pipefail
case "\$1" in
  api)
    allow=0 path=''
    for a in "\${@:2}"; do
      case "\$a" in
        --allow-escape-sequences)
          [[ -z "\${GH_STUB_OLD:-}" ]] || { echo 'unknown flag: --allow-escape-sequences' >&2; exit 1; }
          allow=1
          ;;
        *) path="\$a" ;;
      esac
    done
    case "\$path" in
      *runs/FAIL/logs) exit 1 ;;
      *runs/TINY/logs) printf 'BAD!\n'; exit 0 ;;
      *runs/*/logs) cat "$FIXTURE_ZIP"; exit 0 ;;
      *jobs/FAIL/logs) echo 'HTTP 404: Not Found' >&2; exit 1 ;;
      *jobs/ESC/logs)
        if [[ \$allow -eq 0 && -z "\${GH_STUB_OLD:-}" ]]; then
          echo 'the response contains terminal escape sequences; pass --allow-escape-sequences to output it anyway' >&2
          exit 1
        fi
        printf '\033[31m##[error]colored failure\033[0m\n'
        exit 0
        ;;
      *jobs/*/logs) cat "$FIXTURE_JOB_TXT"; exit 0 ;;
      *) printf 'gh-stub: unknown api path %q\n' "\$path" >&2; exit 1 ;;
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

run_script_with_scratch() {
  local scratch="$1"
  shift
  PATH="$STUB_DIR:$PATH" \
    FETCH_LOGS_REPO="example-org/example-repo" \
    FETCH_LOGS_SCRATCH="$scratch" \
    bash "$SCRIPT" "$@" 2>&1
}

run_script() {
  run_script_with_scratch "$TEST_TMPDIR/scratch" "$@"
}

run_script_with_scratch_silent() {
  run_script_with_scratch "$@" >/dev/null 2>&1
}

out=$(run_script 12345)
if [[ "$out" == *"0_build.txt"* && "$out" == *"##[error]CS0246"* &&
  "$out" == *"4_shell _ Bash (tests).txt"* && "$out" == *"##[error]Assert.Equal"* ]]; then
  pass "full-run ZIP emits error markers from real-shape top-level files"
else
  fail "full-run ZIP emits error markers from real-shape top-level files" "filename headers + error markers" "$out"
fi

out=$(run_script --job 99999)
if [[ "$out" == *"##[error]ENOENT"* && "$out" != *"job done"* ]]; then
  pass "per-job mode greps error/warning markers only"
else
  fail "per-job mode greps error/warning markers only" "ENOENT marker but no plain content" "$out"
fi

out=$(run_script --job ESC)
ec=$?
if [[ $ec -eq 0 && "$out" == *"##[error]colored failure"* ]]; then
  pass "per-job mode fetches a log that holds terminal escape sequences"
else
  fail "per-job mode fetches a log that holds terminal escape sequences" "exit 0 + colored marker" "exit $ec, out: $out"
fi

out=$(GH_STUB_OLD=1 run_script --job ESC)
ec=$?
if [[ $ec -eq 0 && "$out" == *"##[error]colored failure"* ]]; then
  pass "per-job mode falls back when gh predates --allow-escape-sequences"
else
  fail "per-job mode falls back when gh predates --allow-escape-sequences" "exit 0 + colored marker" "exit $ec, out: $out"
fi

out=$(run_script_with_scratch "$TEST_TMPDIR/scratch-jobfail" --job FAIL)
ec=$?
if [[ $ec -eq 2 && "$out" == *"HTTP 404: Not Found"* ]]; then
  pass "per-job gh api failure exits 2 and reports gh's error"
else
  fail "per-job gh api failure exits 2 and reports gh's error" "exit 2 + gh stderr" "exit $ec, out: $out"
fi

out=$(run_script 12345 --raw)
if [[ "$out" == *"Hosted Compute Agent"* && "$out" == *"##[error]CS0246"* ]]; then
  pass "--raw dumps full content unfiltered (incl. per-job system.txt)"
else
  fail "--raw dumps full content unfiltered (incl. per-job system.txt)" "all txt files dumped" "$out"
fi

out=$(run_script 22222 --keep-zip)
assert_file_exists "--keep-zip preserves ZIP under scratch/" "$TEST_TMPDIR/scratch/run-22222-logs.zip"

run_script_with_scratch_silent "$TEST_TMPDIR/scratch5" 33333 --max-bytes 10
assert_exit "size cap returns exit 3" 3 "$?"

run_script_with_scratch_silent "$TEST_TMPDIR/scratch6" FAIL
assert_exit "gh api failure returns exit 2" 2 "$?"

out=$(run_script_with_scratch "$TEST_TMPDIR/scratch7" TINY)
ec=$?
if [[ $ec -eq 2 && "$out" == *"likely an API error"* ]]; then
  pass "tiny non-ZIP response exits 2 with diagnostic"
else
  fail "tiny non-ZIP response exits 2 with diagnostic" "exit 2 + diagnostic" "exit $ec, out: $out"
fi

ec=0
run_script_with_scratch_silent "$TEST_TMPDIR/scratch8" || ec=$?
assert_exit "missing run-id and --job exits 1" 1 "$ec"

{
  printf '2026-05-08T10:02:00.000Z ##[group]Restore packages\n'
  printf '2026-05-08T10:02:01.500Z restoring...\n'
  printf '2026-05-08T10:02:03.250Z ##[endgroup]\n'
  printf '2026-05-08T10:02:04.000Z ##[notice]informational note\n'
  printf '2026-05-08T10:02:05.000Z 0 tests passed\n'
  printf '2026-05-08T10:02:06.000Z Retrying download (attempt 2 of 3)\n'
} >>"$FIXTURE_BUILD/0_build.txt"
(cd "$FIXTURE_BUILD" && zip -qr "$FIXTURE_ZIP" .)

out=$(run_script 12345 --errors-only)
if [[ "$out" == *"##[error]CS0246"* && "$out" != *"##[warning]NU1701"* ]]; then
  pass "--errors-only excludes warning markers"
else
  fail "--errors-only excludes warning markers" "errors yes warnings no" "$out"
fi

out=$(run_script 12345 --notices)
assert_contains "--notices surfaces notice markers" "$out" "##[notice]informational"

out=$(run_script 12345 --groups)
if [[ "$out" == *"##[group]Restore packages"* && "$out" == *"##[endgroup]"* ]]; then
  pass "--groups extracts group/endgroup structure"
else
  fail "--groups extracts group/endgroup structure" "group markers" "$out"
fi

out=$(run_script 12345 --timing)
if [[ "$out" == *"timing"* && "$out" =~ [[:space:]]+3250[[:space:]]+ms[[:space:]]+Restore\ packages ]]; then
  pass "--timing computes 3250 ms duration for Restore packages group"
else
  fail "--timing computes 3250 ms duration for Restore packages group" "3250 ms Restore packages" "$out"
fi

PARTIAL="$TEST_TMPDIR/partial/skills/pull-request/scripts"
mkdir -p "$PARTIAL"
cp -R "${SCRIPT_DIR%/*/*/*}/lib" "$TEST_TMPDIR/partial/"
cp "$SCRIPT" "$PARTIAL/"
out=$(SCRIPT="$PARTIAL/fetch-failed-logs.sh" run_script 12345 --timing)
assert_exit "--timing without its awk program exits 5" 5 "$?"
assert_eq "--timing without its awk program names the file and the fix" \
  "fetch-failed-logs: cannot read $PARTIAL/group-timing.awk; reinstall the source-control plugin" "$out"
out=$(SCRIPT="$PARTIAL/fetch-failed-logs.sh" run_script 12345)
assert_contains "without the timing program the error markers still print" "$out" "##[error]CS0246"

out=$(run_script 12345 --suspicious)
if [[ "$out" == *"0 tests"* && "$out" == *"Retrying"* ]]; then
  pass "--suspicious greps retry + 0-tests patterns"
else
  fail "--suspicious greps retry + 0-tests patterns" "0 tests + Retrying" "$out"
fi

out=$(run_script 12345 --audit)
if [[ "$out" == *"groups (step structure)"* && "$out" == *"timing (per group"* && "$out" == *"suspicious patterns"* ]]; then
  pass "--audit macro emits groups + timing + suspicious sections"
else
  fail "--audit macro emits groups + timing + suspicious sections" "all 3 sections" "$out"
fi

help_out=$(run_script --help)
help_ec=$?
if [[ $help_ec -eq 0 && "$help_out" == *"0  log fetch + extraction succeeded"* &&
  "$help_out" == *"3  log payload exceeded the size cap"* &&
  "$help_out" == *"4  ZIP extraction failed"* &&
  "$help_out" == *"5  prerequisite missing (gh, unzip, or a file of this plugin)"* ]]; then
  pass "--help emits the full banner through the last documented exit code"
else
  fail "--help emits the full banner through the last documented exit code" \
    "exit 0 + exit codes 0, 3, 4 and 5" "exit $help_ec, out: $help_out"
fi

FOREIGN="$TEST_TMPDIR/codex-openai-codex"
OWN="$TEST_TMPDIR/source-control-melodic-software"
mkdir -p "$TEST_TMPDIR/mktemp-root"
PATH="$STUB_DIR:$PATH" FETCH_LOGS_REPO="example-org/example-repo" FETCH_LOGS_SCRATCH="" \
  TMPDIR="$TEST_TMPDIR/mktemp-root" CLAUDE_PLUGIN_DATA="$FOREIGN" bash "$SCRIPT" 12345 >/dev/null 2>&1
if [[ ! -e "$FOREIGN" ]]; then
  pass "a foreign CLAUDE_PLUGIN_DATA gets no scratch directory"
else
  fail "a foreign CLAUDE_PLUGIN_DATA gets no scratch directory" "absent" "present"
fi
PATH="$STUB_DIR:$PATH" FETCH_LOGS_REPO="example-org/example-repo" FETCH_LOGS_SCRATCH="" \
  TMPDIR="$TEST_TMPDIR/mktemp-root" CLAUDE_PLUGIN_DATA="$OWN" bash "$SCRIPT" 12345 >/dev/null 2>&1
if [[ -d "$OWN/scratch" ]]; then
  pass "an inherited value naming source-control holds the scratch directory"
else
  fail "an inherited value naming source-control holds the scratch directory" "$OWN/scratch" "absent"
fi

run_mktemp_scratch() {
  local root="$1"
  shift
  mkdir -p "$root"
  PATH="$STUB_DIR:$PATH" FETCH_LOGS_REPO="example-org/example-repo" FETCH_LOGS_SCRATCH="" \
    TMPDIR="$root" CLAUDE_PLUGIN_DATA="$FOREIGN" bash "$SCRIPT" "$@" >/dev/null 2>&1
}
for c in "ok:12345" "gh-fail:FAIL" "not-a-zip:TINY" "job:--job 777" "job-fail:--job FAIL"; do
  root="$TEST_TMPDIR/mktemp-${c%%:*}"
  read -ra scratch_args <<<"${c#*:}"
  run_mktemp_scratch "$root" "${scratch_args[@]}"
  assert_eq "mktemp scratch leaves nothing behind (${c%%:*})" "" "$(find "$root" -mindepth 1)"
done
run_mktemp_scratch "$TEST_TMPDIR/mktemp-cap" 33333 --max-bytes 10
assert_exit "mktemp scratch: size cap returns exit 3" 3 "$?"
assert_eq "mktemp scratch: an exit 3 keeps the file its message names" "1" \
  "$(find "$TEST_TMPDIR/mktemp-cap" -name 'run-33333-logs.zip' | wc -l | tr -d ' ')"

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
[[ "\$1 \$2" == "api repos/acme/app/actions/runs/12345/logs" ]] || exit 1
cat "$FIXTURE_ZIP"
STUB_EOF
chmod +x "$DIR_STUB_DIR/gh"

run_outside() {
  (cd "$OUTSIDE" && PATH="$DIR_STUB_DIR:$PATH" FETCH_LOGS_SCRATCH="$TEST_TMPDIR/dir-scratch" \
    bash "$SCRIPT" "$@" 2>&1)
}

out=$(run_outside 12345 --dir "$CHECKOUT")
assert_contains "--dir from outside every checkout reads the checkout's repository" "$out" "##[error]CS0246"
run_outside 12345 >/dev/null
assert_exit "without --dir, a shell outside every checkout still resolves with gh repo view" 2 "$?"
out=$(cd "$OUTSIDE" && PATH="$DIR_STUB_DIR:$PATH" FETCH_LOGS_SCRATCH="$TEST_TMPDIR/dir-scratch" \
  FETCH_LOGS_REPO=acme/app bash "$SCRIPT" 12345 --dir "$FORK" 2>&1)
assert_contains "FETCH_LOGS_REPO wins over --dir" "$out" "##[error]CS0246"
out=$(cd "$OUTSIDE" && PATH="$DIR_STUB_DIR:$PATH" FETCH_LOGS_SCRATCH="$TEST_TMPDIR/dir-scratch" \
  GH_REPO=acme/app bash "$SCRIPT" 12345 --dir "$FORK" 2>&1)
assert_contains "GH_REPO names the base repository for a fork checkout" "$out" "##[error]CS0246"
run_outside 12345 --dir "$NOREMOTE" >/dev/null
assert_exit "a --dir checkout with no GitHub remote exits 2" 2 "$?"
run_outside 12345 --dir >/dev/null
assert_exit "--dir without a value is a usage error" 1 "$?"
run_outside 12345 --dir '' >/dev/null
assert_exit "an empty --dir is a usage error" 1 "$?"
run_outside 12345 --dir "$TEST_TMPDIR/missing" >/dev/null
assert_exit "--dir naming no directory is a usage error" 1 "$?"
run_outside 12345 --dir "$CHECKOUT" --dir "$FORK" >/dev/null
assert_exit "--dir given twice is a usage error" 1 "$?"

if [[ "${INTEGRATION:-0}" == "1" ]]; then
  if ! command -v gh >/dev/null 2>&1; then
    skip_case "INTEGRATION mode but gh CLI not available"
  elif [[ -z "${GH_TOKEN:-}" ]]; then
    skip_case "INTEGRATION mode but GH_TOKEN not set"
  elif [[ -z "${INTEGRATION_REPO:-}" || -z "${INTEGRATION_RUN_ID:-}" ]]; then
    skip_case "INTEGRATION mode but INTEGRATION_REPO / INTEGRATION_RUN_ID not set"
  else
    REAL_RUN_ID="$INTEGRATION_RUN_ID"
    INT_SCRATCH="$TEST_TMPDIR/int-scratch"
    out=$(FETCH_LOGS_REPO="$INTEGRATION_REPO" \
      FETCH_LOGS_SCRATCH="$INT_SCRATCH" \
      bash "$SCRIPT" "$REAL_RUN_ID" 2>&1)
    ec=$?
    if [[ $ec -eq 0 && "$out" == *"##[error]"* ]]; then
      pass "INTEGRATION: real run $REAL_RUN_ID returns error markers via API"
    else
      fail "INTEGRATION: real run $REAL_RUN_ID returns error markers via API" \
        "exit 0 + error marker in output" "exit $ec, head: $(printf '%s' "$out" | head -3)"
    fi
  fi
fi

[[ $FAILED -eq 0 ]] || exit 1
exit 0
