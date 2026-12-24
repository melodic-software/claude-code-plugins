#!/usr/bin/env bash
# test-scope: plugins/docs-naming/skills/audit-file-names/scripts/fixtures/tree/*
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG CLAUDE_PLUGIN_OPTION_FILE_NAMES
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SCRIPT_DIR/emit-findings.sh"
INVENTORY="$SCRIPT_DIR/inventory.sh"
SWEEP="$SCRIPT_DIR/sweep.sh"
BUILD="$SCRIPT_DIR/fixtures/build-fixture.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=plugins/docs-naming/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"

scan() {
  mkdir -p "$2"
  bash "$INVENTORY" --root "$1" >"$2/inv.tsv"
  awk -F'\t' '$1=="OFFENDER" {print $2 "\t" $3}' "$2/inv.tsv" >"$2/pairs.tsv"
  bash "$SWEEP" --root "$1" --pairs "$2/pairs.tsv" >"$2/sweep.tsv"
}

emit() {
  local root="$1" scanned="$2"
  shift 2
  bash "$SUT" --root "$root" --inventory "$scanned/inv.tsv" --sweep "$scanned/sweep.tsv" "$@"
}

audit() {
  scan "$1" "$2"
  emit "$1" "$2" --out "$2/plan.md"
}

root="$(new_fixture)"
work="$TEST_TMPDIR/w1"
out="$(audit "$root" "$work")"
plan="$(cat "$work/plan.md")"

assert_contains "the run reports what it wrote" "$out" "3 finding(s)"
assert_eq "one summary line per finding" "3" "$(printf '%s\n' "$out" | grep -c '^finding FN-[0-9a-f]\{8\} ')"
sweep_sites="$(awk -F'\t' '$1=="SITES" {print $2}' "$work/sweep.tsv")"
finding_sum="$(printf '%s\n' "$out" | sed -n 's/^finding .*: \([0-9][0-9]*\) site(s) in .*/\1/p' | awk '{s += $1} END {print s + 0}')"
assert_eq "the per-finding site counts add up to the sweep's SITES" "$sweep_sites" "$finding_sum"
assert_contains "the total line carries the sweep's SITES" "$out" "total: $sweep_sites site(s);"
report_rows="$(awk -F'\t' '$1=="REF" && $7=="report"' "$work/sweep.tsv" | grep -c . || true)"
assert_eq "the fixture has report sites to count" "1" "$([[ "$report_rows" -gt 0 ]] && printf 1 || printf 0)"
assert_contains "the report-site total counts the report REF rows" "$out" "report sites: $report_rows"
assert_eq "one report line per report REF row" "$report_rows" "$(printf '%s\n' "$out" | grep -c '^report ' || true)"
bt=$'\x60'
assert_eq "each report line names its site, finding and old path" "report CHANGELOG.md:7 FN-b1ff5a8e ${bt}docs/Alpha-One.md${bt}
report CHANGELOG.md:7 FN-f073cabd ${bt}docs/BETA.md${bt}
report docs/adr/0001-historical.md:10 FN-f073cabd ${bt}docs/BETA.md${bt}" "$(printf '%s\n' "$out" | grep '^report ' | sort)"
assert_contains "a report line's id is its finding's plan id" "$plan" "### FN-f073cabd ${bt}docs/BETA.md${bt}"
id_line="$(grep -m1 '^finding ' <<<"$out" | awk '{print $2}')"
assert_eq "the summary is ranked like the plan" "$(grep -m1 '^### FN-' "$work/plan.md" | awk '{print $2}')" "$id_line"
first_by_tier="$(grep -m1 '^- \*\*By tier:\*\* ' "$work/plan.md" | sed 's/^- \*\*By tier:\*\* //')"
assert_contains "a summary line quotes the plan's tier breakdown" "$out" "by tier: $first_by_tier;"
assert_contains "the artifact declares its own type" "$plan" "type: docs-naming-file-name-findings"
assert_contains "the artifact is never the auto-apply findings type" "$plan" "schema: 1"
assert_eq "the type is not review-findings" "0" "$(printf '%s\n' "$plan" | grep -c 'type: review-findings' || true)"
assert_eq "one record per offender" "3" "$(printf '%s\n' "$plan" | grep -c '^### FN-')"
assert_contains "the branch is recorded" "$plan" "branch: "
assert_contains "the head is recorded for the evidence trail" "$plan" "head: "
assert_contains "the scanned count is carried over" "$plan" "files_scanned: 9"
assert_contains "a collision count is stated even when zero" "$plan" "collisions: 0"

assert_contains "each record opens pending" "$plan" "- **Status:** pending"
assert_contains "each record names its site total" "$plan" "- **References:**"
assert_contains "each record breaks the sites down by tier" "$plan" "- **By tier:**"
assert_contains "each record counts the sites needing a human" "$plan" "- **Needs a human:**"
assert_contains "a generated file touched by a rename is named" "$plan" "build/out.json"
assert_contains "every site is listed with its form, tier, and action" "$plan" "| file | line | form | tier | action | excerpt |"

id_a="$(grep -m1 '^### FN-.*Alpha-One' "$work/plan.md" | awk '{print $2}')"
assert_eq "an id is eight hex characters behind FN-" "1" "$(printf '%s' "$id_a" | grep -cE '^FN-[0-9a-f]{8}$')"

work2="$TEST_TMPDIR/w2"
audit "$root" "$work2" >/dev/null
id_a2="$(grep -m1 '^### FN-.*Alpha-One' "$work2/plan.md" | awk '{print $2}')"
assert_eq "the same file keeps the same id across runs" "$id_a" "$id_a2"

sed -i.bak "/^### $id_a /,/^- \*\*Collision/ s/^- \*\*Status:\*\* pending/- **Status:** declined/" "$work/plan.md"
rm -f "$work/plan.md.bak"
audit "$root" "$work" >/dev/null
assert_eq "a declined decision survives a re-audit" "1" "$(grep -c '^- \*\*Status:\*\* declined' "$work/plan.md")"
assert_eq "the other records are still pending" "2" "$(grep -c '^- \*\*Status:\*\* pending' "$work/plan.md")"

emit "$root" "$work" --out "$work/plan.md" --replace >/dev/null
assert_eq "--replace drops the carried decisions" "0" "$(grep -c '^- \*\*Status:\*\* declined' "$work/plan.md" || true)"

sed -i.bak 's/^branch: .*/branch: some-other-branch/' "$work/plan.md"
rm -f "$work/plan.md.bak"
assert_exits "an artifact from another branch is refused" 2 emit "$root" "$work" --out "$work/plan.md"

root="$(new_fixture)"
work="$TEST_TMPDIR/w-empty"
audit "$root" "$work" >/dev/null
mkdir "$work/empty"
printf 'SCANNED\t0\tdocs\n' >"$work/empty/inv.tsv"
: >"$work/empty/sweep.tsv"
before="$(cksum <"$work/plan.md")"
err="$(emit "$root" "$work/empty" --out "$work/plan.md" 2>&1 >/dev/null)"
rc=$?
assert_eq "scanned 0 over a plan with findings exits 3" "3" "$rc"
assert_contains "the refusal names the findings it would drop" "$err" "holds 3 finding(s)"
assert_contains "and the way out" "$err" "--replace"
assert_eq "the existing plan is untouched" "$before" "$(cksum <"$work/plan.md")"
emit "$root" "$work/empty" --out "$work/plan.md" --replace >/dev/null
assert_contains "--replace writes the empty plan" "$(cat "$work/plan.md")" "findings: 0"
emit "$root" "$work/empty" --out "$work/plan.md" >/dev/null
assert_eq "scanned 0 over a plan with findings: 0 still writes (exit 0)" "0" "$?"
emit "$root" "$work/empty" --out "$work/fresh.md" >/dev/null
assert_contains "scanned 0 with no existing plan writes findings: 0" "$(cat "$work/fresh.md")" "findings: 0"
assert_contains "and records files_scanned: 0" "$(cat "$work/fresh.md")" "files_scanned: 0"

root="$(new_fixture collision)"
work="$TEST_TMPDIR/w3"
scan "$root" "$work"
err="$(emit "$root" "$work" --out "$work/plan.md" 2>&1 >/dev/null)"
rc=$?
assert_eq "a collision exits 1" "1" "$rc"
assert_contains "the colliding pair is named on stderr" "$err" "docs/beta.md"
assert_contains "the reason is stated, not just the refusal" "$err" "case-insensitive checkout"
assert_eq "nothing is written when a collision stands" "0" "$([[ -e "$work/plan.md" ]] && printf 1 || printf 0)"

printf 'this is not inventory output\n' >"$TEST_TMPDIR/garbage.tsv"
assert_exits "an input with no records exits 3" 3 bash "$SUT" --root "$root" --inventory "$TEST_TMPDIR/garbage.tsv" --sweep "$TEST_TMPDIR/garbage.tsv" --out "$TEST_TMPDIR/never.md"
assert_eq "and writes nothing" "0" "$([[ -e "$TEST_TMPDIR/never.md" ]] && printf 1 || printf 0)"

root="$(new_fixture)"
work="$TEST_TMPDIR/w4"
audit "$root" "$work" >/dev/null
assert_eq "the audited tree is byte-identical afterwards" "" "$(git -C "$root" status --porcelain)"

git -C "$root" checkout -q --detach >/dev/null 2>&1
emit "$root" "$work" --out "$work/detached-plan.md" >/dev/null
assert_contains "a detached head slugs by its short sha" "$(cat "$work/detached-plan.md")" "branch: detached-"
assert_exits "and a branch change is refused rather than silently rewritten" 2 emit "$root" "$work" --out "$work/plan.md"

assert_exits "--help exits 0" 0 bash "$SUT" --help
home_root="$(new_fixture)"
branch="$(git -C "$home_root" branch --show-current)"
home_out="$(emit "$home_root" "$work")"
assert_contains "without --out the emitter names the home it composed" "$home_out" \
  "home: $home_root/.work/docs-hygiene/$branch/file-names.md (memory root .work, branch $branch)"
assert_eq "and writes the plan there" "1" "$([[ -f "$home_root/.work/docs-hygiene/$branch/file-names.md" ]] && printf 1 || printf 0)"
emit "$home_root" "$work" --memory-root "$TEST_TMPDIR/mem" >/dev/null
assert_eq "an absolute --memory-root is used as given" "1" "$([[ -f "$TEST_TMPDIR/mem/docs-hygiene/$branch/file-names.md" ]] && printf 1 || printf 0)"
git -C "$home_root" switch -q -c feat/a+b
slash_out="$(emit "$home_root" "$work")"
assert_contains "a branch slugs every character outside [A-Za-z0-9._-] to -" "$slash_out" "/docs-hygiene/feat-a-b/file-names.md"
assert_exits "an empty --memory-root exits 2" 2 emit "$home_root" "$work" --memory-root ""
assert_exits "an unreadable inventory exits 2" 2 bash "$SUT" --inventory "$TEST_TMPDIR/absent.tsv" --sweep "$work/sweep.tsv" --out "$TEST_TMPDIR/x.md"

printf '\nPASS=%d FAIL=%d\n' "$((CASES - FAILED))" "$FAILED"
[[ "$FAILED" -eq 0 ]] || exit 1
