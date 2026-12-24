#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SCRIPT_DIR/check-dispatch-artifact.sh"

WORKROOT="$(mktemp -d)"
trap 'rm -rf "$WORKROOT"' EXIT

# shellcheck source=../lib/test-helpers.sh
source "$SCRIPT_DIR/../lib/test-helpers.sh"

run_raw() {
  local expected="$1" label="$2"
  shift 2
  local out actual
  out="$(bash "$SUT" "$@" 2>&1)"
  actual=$?
  if [[ "$actual" -eq "$expected" ]]; then
    pass "$label (exit $actual)"
  else
    fail "$label — expected exit $expected, got $actual: $out"
  fi
}

assert_stream() {
  local stream="$1" expected="$2" needle="$3" label="$4" ok=1
  if [[ "$captured" != *"$needle"* ]]; then
    fail "$label$stream lacked '$needle': $captured"
    ok=0
  fi
  if [[ "$actual" -ne "$expected" ]]; then
    fail "$label${stream% *} exit was $actual, expected $expected"
    ok=0
  fi
  if [[ "$ok" -eq 1 ]]; then
    pass "$label"
  fi
}

stdout_raw() {
  local want=("${@:1:3}") captured actual
  shift 3
  captured="$(bash "$SUT" "$@" 2>/dev/null)"
  actual=$?
  assert_stream ' — stdout' "${want[@]}"
}

stderr_raw() {
  local want=("${@:1:3}") captured actual
  shift 3
  captured="$(bash "$SUT" "$@" 2>&1 >/dev/null)"
  actual=$?
  assert_stream ': stderr' "${want[@]}"
}

INDEX_NAME=""
PREFIX=""
WORK=""

run() {
  local expected="$1" label="$2"
  shift 2
  run_raw "$expected" "$label [$INDEX_NAME]" --index-name "$INDEX_NAME" "$@"
}

stdout_has() {
  local expected="$1" needle="$2" label="$3"
  shift 3
  stdout_raw "$expected" "$needle" "$label [$INDEX_NAME]" --index-name "$INDEX_NAME" "$@"
}

stderr_has() {
  local expected="$1" needle="$2" label="$3"
  shift 3
  stderr_raw "$expected" "$needle" "$label [$INDEX_NAME]" --index-name "$INDEX_NAME" "$@"
}

slice() {
  local path="$WORK/$1"
  mkdir -p "$path"
  printf '%s' "$path"
}

sidecar() {
  local dir="$1" name="$2"
  shift 2
  mkdir -p "$dir"
  printf '%s\n' "$@" >"$dir/$name"
}

index() {
  local dir="$1"
  shift
  sidecar "$dir" "$INDEX_NAME" "$@"
}

suite() {
  INDEX_NAME="$1"
  PREFIX="${INDEX_NAME%.md}"
  WORK="$WORKROOT/$PREFIX"
  mkdir -p "$WORK"

  local good multi sub dupes blank stub placeholder orphan hollow
  local notdir occupied two_sub deep old_baseline future_baseline

  good="$(slice good)"
  index "$good" "# $PREFIX — payments rounding" '| Section | File |' \
    "| codebase | [$PREFIX-codebase.md]($PREFIX-codebase.md#codebase) |"
  sidecar "$good" "$PREFIX-codebase.md" '---' 'section: codebase' '---'
  run 0 "index plus its one named sidecar is usable" "$good"
  stdout_has 0 'sidecars=1 missing=0 freshness=unchecked pointer=unchecked status=usable' \
    "usable run reports its counts" "$good"

  run 0 "a trailing slash on the slice path is accepted" "$good/"

  dupes="$(slice dupes)"
  index "$dupes" "abstract for $PREFIX-tests.md" "table row for $PREFIX-tests.md"
  sidecar "$dupes" "$PREFIX-tests.md" 'content'
  stdout_has 0 'sidecars=1 missing=0 freshness=unchecked pointer=unchecked status=usable' \
    "a sidecar named twice counts once" "$dupes"

  multi="$(slice multi)"
  index "$multi" "$PREFIX-codebase.md" "$PREFIX-tests.md" "$PREFIX-config.md"
  sidecar "$multi" "$PREFIX-codebase.md" 'a'
  sidecar "$multi" "$PREFIX-tests.md" 'b'
  sidecar "$multi" "$PREFIX-config.md" 'c'
  run 0 "three named sidecars all present is usable" "$multi"
  run 0 "a matching --expect-sidecars passes" "$multi" --expect-sidecars 3

  sub="$(slice sub)"
  index "$sub/rounding-scope" "$PREFIX-codebase.md"
  sidecar "$sub/rounding-scope" "$PREFIX-codebase.md" 'a'
  run 0 "a parent-assigned sub-slice path is graded directly" "$sub/rounding-scope"
  stdout_has 0 "rounding-scope/$INDEX_NAME" "the graded index is the one at the given path" "$sub/rounding-scope"

  run 1 "an index one level below the given path is not found" "$sub"

  occupied="$(slice occupied)"
  index "$occupied" "$PREFIX-codebase.md"
  sidecar "$occupied" "$PREFIX-codebase.md" 'a'
  index "$occupied/other-scope" "$PREFIX-codebase.md"
  sidecar "$occupied/other-scope" "$PREFIX-codebase.md" 'b'
  run 0 "the root path is graded even when a sub-slice index coexists" "$occupied"
  stdout_has 0 "occupied/$INDEX_NAME" "the root invocation reports the root index" "$occupied"
  run 0 "a sub-slice path is graded even when the root is occupied" "$occupied/other-scope"
  stdout_has 0 "other-scope/$INDEX_NAME" "the sub-slice invocation reports the sub-slice index" "$occupied/other-scope"

  two_sub="$(slice two-sub)"
  index "$two_sub/scope-a" "$PREFIX-codebase.md"
  sidecar "$two_sub/scope-a" "$PREFIX-codebase.md" 'a'
  index "$two_sub/scope-b" "$PREFIX-codebase.md"
  sidecar "$two_sub/scope-b" "$PREFIX-codebase.md" 'b'
  run 0 "the first fan-out sub-slice is graded against its own path" "$two_sub/scope-a"
  run 0 "the second fan-out sub-slice is graded against its own path" "$two_sub/scope-b"
  run 1 "the un-synthesized root of a fan-out is unusable" "$two_sub"

  run 1 "an empty slice with no index is unusable" "$(slice empty-slice)"

  blank="$(slice blank-index)"
  : >"$blank/$INDEX_NAME"
  run 1 "an empty index is unusable" "$blank"

  stub="$(slice stub)"
  index "$stub" 'Reading src/payments/rounding.ts ...'
  run 1 "an index naming no sidecar is unusable" "$stub"
  stdout_has 1 'sidecars=0 missing=0 freshness=unchecked pointer=unchecked status=unusable' \
    "the no-sidecar branch reports the full verdict line" "$stub"

  placeholder="$(slice placeholder)"
  index "$placeholder" "sidecars are named $PREFIX-<section>.md"
  run 1 "the literal <section> placeholder does not count as a sidecar" "$placeholder"

  orphan="$(slice orphan)"
  index "$orphan" "$PREFIX-codebase.md" "$PREFIX-tests.md"
  sidecar "$orphan" "$PREFIX-codebase.md" 'a'
  run 1 "an index naming a sidecar that was never written is unusable" "$orphan"
  stdout_has 1 'sidecars=2 missing=1 freshness=unchecked pointer=unchecked status=unusable' \
    "the missing count is reported" "$orphan"

  hollow="$(slice hollow)"
  index "$hollow" "$PREFIX-codebase.md"
  : >"$hollow/$PREFIX-codebase.md"
  run 1 "an index naming an empty sidecar is unusable" "$hollow"

  run 1 "a --expect-sidecars mismatch is unusable" "$multi" --expect-sidecars 5
  run 1 "--expect-sidecars 0 against a real index is unusable" "$multi" --expect-sidecars 0

  run 2 "no slice path is a usage error" ""
  run 2 "a nonexistent slice path is ungradeable" "$WORK/does-not-exist"

  notdir="$WORK/a-file"
  printf 'x\n' >"$notdir"
  run 2 "a slice path that is a file is ungradeable" "$notdir"

  run 2 "an unknown flag is a usage error" "$good" --nope
  run 2 "a second positional path is a usage error" "$good" "$multi"
  run 2 "--expect-sidecars with no value is a usage error" "$good" --expect-sidecars
  run 2 "--expect-sidecars with a non-integer is a usage error" "$good" --expect-sidecars two
  run 2 "--expect-sidecars with a negative value is a usage error" "$good" --expect-sidecars -1

  deep="$(slice deep)"
  index "$deep/a/b" "$PREFIX-codebase.md"
  sidecar "$deep/a/b" "$PREFIX-codebase.md" 'a'
  run 1 "an index two levels below the slice is not reached" "$deep"

  old_baseline="$WORK/old-baseline"
  : >"$old_baseline"
  touch -t 200001010000 "$old_baseline"

  future_baseline="$WORK/future-baseline"
  : >"$future_baseline"
  touch -t 203001010000 "$future_baseline"

  run 0 "an index newer than the baseline is usable" "$good" --newer-than "$old_baseline"
  stdout_has 0 'freshness=newer' "a checked-and-fresh index reports freshness=newer" "$good" --newer-than "$old_baseline"

  run 1 "an index no newer than the baseline is unusable" "$good" --newer-than "$future_baseline"
  stdout_has 1 'freshness=stale' "a stale index reports freshness=stale" "$good" --newer-than "$future_baseline"

  stdout_has 0 'freshness=unchecked pointer=unchecked' "omitted checks report unchecked" "$good"

  run 2 "--newer-than naming a missing baseline is ungradeable" "$good" --newer-than "$WORK/no-such-baseline"
  run 2 "--newer-than with no value is a usage error" "$good" --newer-than

  run 0 "a payload pointer naming the graded index is usable" "$good" --expect-index "$good/$INDEX_NAME"
  stdout_has 0 'pointer=matches' "an agreeing pointer reports pointer=matches" "$good" --expect-index "$good/$INDEX_NAME"

  run 0 "a differently-spelled path to the same index still matches" "$good" --expect-index "$good/./$INDEX_NAME"

  run 1 "a payload pointer naming another file is unusable" "$good" --expect-index "$multi/$INDEX_NAME"
  stdout_has 1 'pointer=mismatch' "a disagreeing pointer reports pointer=mismatch" "$good" --expect-index "$multi/$INDEX_NAME"

  run 1 "a payload pointer into a directory that does not exist is unusable" "$good" --expect-index "$WORKROOT/nowhere/$INDEX_NAME"
  run 2 "--expect-index with no value is a usage error" "$good" --expect-index

  local byvalue byvalue_baseline
  byvalue="$(slice by-value)"
  byvalue_baseline="$byvalue/.dispatch-baseline"
  : >"$byvalue_baseline"
  touch -t 200001010000 "$byvalue_baseline"

  run 1 "a slice holding only the dispatch baseline is unusable" "$byvalue" \
    --newer-than "$byvalue_baseline"
  stdout_has 1 'index=<none> sidecars=0 missing=0' \
    "the by-value end state reports no index at all" "$byvalue" --newer-than "$byvalue_baseline"

  index "$byvalue" "# $PREFIX — recovered by value" \
    "| codebase | [$PREFIX-codebase.md]($PREFIX-codebase.md#codebase) |"
  sidecar "$byvalue" "$PREFIX-codebase.md" '---' 'section: codebase' '---'
  run 0 "the same slice is usable once the parent writes it from the payload" "$byvalue" \
    --newer-than "$byvalue_baseline" --expect-index "$byvalue/$INDEX_NAME" --expect-sidecars 1
  stdout_has 0 'sidecars=1 missing=0 freshness=newer pointer=matches status=usable' \
    "a parent-written slice passes every check a self-written one does" "$byvalue" \
    --newer-than "$byvalue_baseline" --expect-index "$byvalue/$INDEX_NAME" --expect-sidecars 1

  run 1 "a recovered slice no newer than the baseline is still stale" "$byvalue" \
    --newer-than "$future_baseline"

  run 0 "all three opt-in checks together pass on a good slice" "$good" \
    --newer-than "$old_baseline" --expect-index "$good/$INDEX_NAME" --expect-sidecars 1
  stdout_has 0 'freshness=newer pointer=matches status=usable' "a fully-checked pass reports every field" "$good" \
    --newer-than "$old_baseline" --expect-index "$good/$INDEX_NAME" --expect-sidecars 1

  local inprog inprog_crlf complete nostatus lookalike trailing skeleton byvalue_inprog

  inprog="$(slice in-progress)"
  index "$inprog" "# $PREFIX" 'Run status: in progress' "$PREFIX-codebase.md"
  sidecar "$inprog" "$PREFIX-codebase.md" 'a'
  run 1 "an index still marked Run status: in progress is unusable" "$inprog"
  stdout_has 1 'status=unusable' "an in-progress index reports status=unusable" "$inprog"
  stderr_has 1 'still marked Run status: in progress' \
    "an in-progress index names the marker reason on stderr" "$inprog"

  inprog_crlf="$(slice in-progress-crlf)"
  printf '# %s\r\nRun status: in progress\r\n%s-codebase.md\r\n' "$PREFIX" "$PREFIX" \
    >"$inprog_crlf/$INDEX_NAME"
  sidecar "$inprog_crlf" "$PREFIX-codebase.md" 'a'
  run 1 "an in-progress marker with CRLF line endings is unusable" "$inprog_crlf"

  local inprog_ws
  inprog_ws="$(slice in-progress-trailing-ws)"
  printf '# %s\nRun status: in progress \t\r\n%s-codebase.md\n' "$PREFIX" "$PREFIX" \
    >"$inprog_ws/$INDEX_NAME"
  sidecar "$inprog_ws" "$PREFIX-codebase.md" 'a'
  run 1 "an in-progress marker with trailing whitespace is unusable" "$inprog_ws"

  complete="$(slice complete)"
  index "$complete" "# $PREFIX" 'Run status: complete' "$PREFIX-codebase.md"
  sidecar "$complete" "$PREFIX-codebase.md" 'a'
  run 0 "an index marked Run status: complete is usable" "$complete"

  local quoted_later inprog_then_text
  quoted_later="$(slice complete-then-quoted)"
  index "$quoted_later" "# $PREFIX" 'Run status: complete' 'The agent writes:' \
    'Run status: in progress' "$PREFIX-codebase.md"
  sidecar "$quoted_later" "$PREFIX-codebase.md" 'a'
  run 0 "a quoted in-progress line after the complete marker does not trigger" "$quoted_later"

  inprog_then_text="$(slice in-progress-then-complete-text)"
  index "$inprog_then_text" "# $PREFIX" 'Run status: in progress' 'The final write sets:' \
    'Run status: complete' "$PREFIX-codebase.md"
  sidecar "$inprog_then_text" "$PREFIX-codebase.md" 'a'
  run 1 "an in-progress marker followed by later complete text is unusable" "$inprog_then_text"

  nostatus="$(slice no-status)"
  index "$nostatus" "# $PREFIX" "$PREFIX-codebase.md"
  sidecar "$nostatus" "$PREFIX-codebase.md" 'a'
  run 0 "an index with no status line is usable" "$nostatus"

  lookalike="$(slice lookalike)"
  index "$lookalike" "# $PREFIX" '**Run status: in progress**' "$PREFIX-codebase.md"
  sidecar "$lookalike" "$PREFIX-codebase.md" 'a'
  run 0 "a bolded look-alike of the marker does not trigger" "$lookalike"

  trailing="$(slice trailing)"
  index "$trailing" "# $PREFIX" 'Run status: in progress later' "$PREFIX-codebase.md"
  sidecar "$trailing" "$PREFIX-codebase.md" 'a'
  run 0 "a marker line with trailing words does not trigger" "$trailing"

  local until_done
  until_done="$(slice until-done)"
  index "$until_done" "# $PREFIX" 'Run status: in progress until done' "$PREFIX-codebase.md"
  sidecar "$until_done" "$PREFIX-codebase.md" 'a'
  run 0 "a slot line with words after the marker does not trigger" "$until_done"

  slotted() {
    local expected="$1" label="$2" dir
    dir="$(slice "$3")"
    # shellcheck disable=SC2059  # false-positive: each caller passes the format
    printf -- "$4" "$PREFIX" "$PREFIX" >"$dir/$INDEX_NAME"
    sidecar "$dir" "$PREFIX-codebase.md" 'a'
    run "$expected" "$label" "$dir"
    if [[ "$expected" -eq 1 ]]; then
      stderr_has 1 'still marked Run status: in progress' "$label, for the marker reason" "$dir"
    fi
  }

  slotted 0 "no marker, the in-progress line quoted in the restated task, is usable" \
    quoted-no-marker '# %s\n\nTask: the agent writes\nRun status: in progress\n%s-codebase.md\n'
  # shellcheck disable=SC2016
  slotted 0 "no marker, the in-progress line inside a fence, is usable" \
    fenced-no-marker '# %s\n\n```text\nRun status: in progress\n```\n%s-codebase.md\n'
  # shellcheck disable=SC2016
  slotted 0 "a hash line inside a backtick fence is not the title" \
    fenced-hash-backtick '```sh\n# %s\nRun status: in progress\n```\n%s-codebase.md\n'
  slotted 0 "a hash line inside a tilde fence is not the title" \
    fenced-hash-tilde '~~~sh\n# %s\nRun status: in progress\n~~~\n%s-codebase.md\n'
  slotted 0 "complete in the slot with a later in-progress quote is usable" \
    complete-slot-quoted '# %s\nRun status: complete\n\nRun status: in progress\n%s-codebase.md\n'

  slotted 1 "front matter, then the title, then the marker, is unusable" \
    frontmatter-marker '---\nabstract: one line\n---\n# %s\nRun status: in progress\n%s-codebase.md\n'
  slotted 1 "a BOM before the title, then the marker, is unusable" \
    bom-marker '\357\273\277# %s\nRun status: in progress\n%s-codebase.md\n'
  slotted 1 "a blank line between the title and the marker is unusable" \
    blank-then-marker '# %s\n\n   \nRun status: in progress\n%s-codebase.md\n'
  slotted 1 "a CRLF title and marker are unusable" \
    crlf-slot '# %s\r\n\r\nRun status: in progress\r\n%s-codebase.md\r\n'

  slotted 1 "the marker in other case is unusable" \
    drift-case '# %s\nrun status: IN PROGRESS\n%s-codebase.md\n'
  slotted 1 "the marker with doubled spaces is unusable" \
    drift-spaces '# %s\nRun  status:  in progress\n%s-codebase.md\n'
  slotted 1 "the marker with a tab after the colon is unusable" \
    drift-tab '# %s\nRun status:\tin progress\n%s-codebase.md\n'
  slotted 1 "the marker spelled in-progress is unusable" \
    drift-hyphen '# %s\nRun status: in-progress\n%s-codebase.md\n'
  slotted 1 "the marker spelled in_progress is unusable" \
    drift-underscore '# %s\nRun status: in_progress\n%s-codebase.md\n'

  # shellcheck disable=SC2016
  slotted 1 "a tilde line does not close a backtick fence" \
    fence-mixed-close '```\n~~~\n```\n# %s\nRun status: in progress\n%s-codebase.md\n'
  # shellcheck disable=SC2016
  slotted 1 "a shorter backtick line does not close a longer fence" \
    fence-short-close '````\n```\n# not a title\n````\n# %s\nRun status: in progress\n%s-codebase.md\n'

  slotted 1 "an unclosed front-matter opener is a rule, and the marker counts" \
    fm-unclosed '---\n# %s\nRun status: in progress\n%s-codebase.md\n'
  slotted 1 "an unclosed opener with a key line is a rule, and the marker counts" \
    fm-unclosed-title '---\ntitle: x\n# %s\nRun status: in progress\n%s-codebase.md\n'
  slotted 1 "front matter closed with dots, then the marker, is unusable" \
    fm-dots-close '---\ntitle: x\n...\n# %s\nRun status: in progress\n%s-codebase.md\n'
  slotted 0 "a rule-bounded block holding a non-YAML line is not front matter" \
    hr-false '---\n# %s\nRun status: complete\n%s-codebase.md\n\n---\n# Appendix\nRun status: in progress\n'
  slotted 0 "a hash line inside real front matter is a YAML comment, not the title" \
    fm-title-inside '---\n# %s\nRun status: in progress\n---\n# Title\nRun status: complete\n%s-codebase.md\n'
  slotted 1 "front matter with a comment line, then the title and the marker, is unusable" \
    fm-title-inside-ip '---\ntitle: x\n# not a title\n---\n# %s\nRun status: in progress\n%s-codebase.md\n'

  skeleton="$(slice skeleton)"
  index "$skeleton" "# $PREFIX" 'Run status: in progress'
  run 1 "a bare in-progress skeleton is unusable" "$skeleton"
  stderr_has 1 'still marked Run status: in progress' \
    "a bare skeleton reports the in-progress reason" "$skeleton"

  byvalue_inprog="$(slice by-value-in-progress)"
  index "$byvalue_inprog" "# $PREFIX: recovered by value" 'Run status: in progress' \
    "| codebase | [$PREFIX-codebase.md]($PREFIX-codebase.md#codebase) |"
  sidecar "$byvalue_inprog" "$PREFIX-codebase.md" '---' 'section: codebase' '---'
  run 1 "a by-value body still marked in progress is unusable" "$byvalue_inprog" \
    --newer-than "$old_baseline" --expect-index "$byvalue_inprog/$INDEX_NAME" --expect-sidecars 1
}

suite EXPLORE.md
suite RESEARCH.md
suite INTENT.md

INDEX_NAME="RESEARCH.md"
WORK="$WORKROOT/flag"
mkdir -p "$WORK"

flagged="$(slice flagged)"
index "$flagged" 'RESEARCH-tiers.md'
sidecar "$flagged" RESEARCH-tiers.md 'a'

run_raw 2 "a missing --index-name is a usage error" "$flagged"
run_raw 2 "--index-name with no value is a usage error" "$flagged" --index-name
run_raw 2 "--index-name without a .md suffix is rejected" "$flagged" --index-name RESEARCH
run_raw 2 "--index-name with a non-markdown suffix is rejected" "$flagged" --index-name RESEARCH.txt

run_raw 2 "--index-name with a dotted stem is rejected" "$flagged" --index-name RE.SEARCH.md
run_raw 2 "--index-name with a glob metacharacter is rejected" "$flagged" --index-name 'RE*.md'
run_raw 2 "--index-name with a path separator is rejected" "$flagged" --index-name 'sub/RESEARCH.md'

explore_only="$(slice explore-only)"
sidecar "$explore_only" EXPLORE.md 'EXPLORE-codebase.md'
sidecar "$explore_only" EXPLORE-codebase.md 'a'
run_raw 1 "a slice holding only EXPLORE.md is unusable under --index-name RESEARCH.md" \
  "$explore_only" --index-name RESEARCH.md
run_raw 0 "the same slice is usable under --index-name EXPLORE.md" \
  "$explore_only" --index-name EXPLORE.md

ledgered="$(slice ledgered)"
index "$ledgered" 'RESEARCH-tiers.md' \
  'Corpus coverage is tracked in research-checklist.md beside this index.'
sidecar "$ledgered" RESEARCH-tiers.md 'a'
sidecar "$ledgered" research-checklist.md '| # | Corpus item | Depth criterion | Done |'
stdout_raw 0 'sidecars=1 missing=0' "research-checklist.md is not counted as a sidecar" \
  "$ledgered" --index-name RESEARCH.md

pending="$(slice pending)"
index "$pending" '---' 'abstract: one line' 'verification: pending' '---' '' \
  '# RESEARCH — topic' 'RESEARCH-tiers.md'
sidecar "$pending" RESEARCH-tiers.md 'a'
stdout_raw 0 $'status=usable\nverification=pending' \
  "a pending index prints verification=pending on its own line" "$pending" --index-name RESEARCH.md

skipped="$(slice skipped)"
index "$skipped" '---' "verification: 'skipped (cost)'" '---' '# RESEARCH — topic' 'RESEARCH-tiers.md'
sidecar "$skipped" RESEARCH-tiers.md 'a'
stdout_raw 0 'verification=skipped (cost)' \
  "a quoted verification value prints unquoted" "$skipped" --index-name RESEARCH.md

stdout_raw 0 'verification=unrecorded' \
  "an index with no frontmatter prints verification=unrecorded" "$ledgered" --index-name RESEARCH.md

body_only="$(slice body-only)"
index "$body_only" '# RESEARCH — topic' 'verification: pass' 'RESEARCH-tiers.md'
sidecar "$body_only" RESEARCH-tiers.md 'a'
stdout_raw 0 'verification=unrecorded' \
  "a verification: line in the body is not the frontmatter value" "$body_only" --index-name RESEARCH.md

stale_pending="$(slice stale-pending)"
index "$stale_pending" '---' 'verification: pending' '---' '# RESEARCH — topic'
out="$(bash "$SUT" "$stale_pending" --index-name RESEARCH.md 2>/dev/null)"
if [[ "$out" != *verification=* ]]; then
  pass "an unusable verdict prints no verification= line"
else
  fail "an unusable verdict prints no verification= line: $out"
fi

mkdir -p "$WORK/partial/scripts" "$WORK/partial/lib"
cp "$SUT" "$WORK/partial/scripts/"
cp "$SCRIPT_DIR/../lib/opt-value.sh" "$WORK/partial/lib/"
out="$(bash "$WORK/partial/scripts/check-dispatch-artifact.sh" "$ledgered" --index-name RESEARCH.md 2>&1)"
rc=$?
if [[ $rc -eq 2 && "$out" == *"cannot read the run status of"* ]]; then
  pass "a copy without its awk program cannot grade"
else
  fail "a copy without its awk program cannot grade: exit $rc, $out"
fi

run_raw 0 "--help exits 0" --help
stdout_raw 0 'Deterministic acceptance gate' "--help prints the header" --help
stdout_raw 0 '--index-name' "--help documents the required index name" --help

if [[ "$fails" -gt 0 ]]; then
  printf '\n%d test(s) failed\n' "$fails" >&2
  exit 1
fi
printf '\nall tests passed\n'
