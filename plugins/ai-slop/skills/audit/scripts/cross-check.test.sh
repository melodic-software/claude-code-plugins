#!/usr/bin/env bash
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CROSS="$SCRIPT_DIR/cross-check.sh"
DETECT="$SCRIPT_DIR/detect.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
export HOME="$TEST_TMPDIR/home"
export CLAUDE_PROJECT_DIR="$TEST_TMPDIR/noconfig"
mkdir -p "$HOME" "$CLAUDE_PROJECT_DIR"

# shellcheck source=lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"
EXPECTED_CASES=33

em_dash_rows() {
  local file="$1" line
  shift
  for line in "$@"; do
    printf 'Finding: rule=ai-slop/audit/rule-em-dash file=%s line=%d fired=zero-tolerance excerpt=x\n' "$file" "$line"
  done
}
cross_check_with_config() {
  local root="$TEST_TMPDIR/$1"
  shift
  mkdir -p "$root/docs/conventions"
  git init -q "$root" >/dev/null 2>&1
  printf '%s\n' "$@" >"$root/docs/conventions/ai-slop.yaml"
  out="$(CLAUDE_PROJECT_DIR="$root" bash "$CROSS" --targets "$T" --detector "$D" 2>&1)"
}
cross_check_dir() {
  local targets="$TEST_TMPDIR/$2-targets.tsv" detector="$TEST_TMPDIR/$2-detector.txt"
  bash "$DETECT" --list-targets "$1" >"$targets" 2>/dev/null
  bash "$DETECT" --paths-file "$targets" >"$detector" 2>/dev/null
  out="$(bash "$CROSS" --targets "$targets" --detector "$detector" 2>&1)"
}

EM=$'\xe2\x80\x94'
F="$TEST_TMPDIR/docs"
mkdir -p "$F"

printf '# Plain\n\nOne %s two %s three.\nClean line.\nAnother %s here.\n' "$EM" "$EM" "$EM" >"$F/plain.md"
printf -- '- item\n- ```sh\n  echo a %s b\n  ```\n\nText %s here.\n' "$EM" "$EM" >"$F/listfence.md"
{
  printf 'Code `a %s b` only.\n' "$EM"
  printf 'Line with %s dash <!-- ai-slop-ignore: quoted title -->\n' "$EM"
  printf '<!-- ai-slop-ignore-start -->\nBlock %s dash.\n<!-- ai-slop-ignore-end -->\n' "$EM"
  printf 'Counted %s dash.\n' "$EM"
  printf 'Mention `<!-- ai-slop-ignore -->` and %s dash.\n' "$EM"
} >"$F/markers.md"
printf 'Before %s the marker.\n<!-- ai-slop-ignore-file -->\nAfter %s it.\n' "$EM" "$EM" >"$F/filemark.md"
printf -- '- ```sh\n  echo a %s b\nDedented %s line.\n' "$EM" "$EM" >"$F/dedent.md"
{
  printf '    ```\nA %s one.\n\n' "$EM"
  printf '\t```\nA %s two.\n\n' "$EM"
  printf -- '-     ```\nA %s three.\n\n' "$EM"
  printf '1234567890. ```\nA %s four.\n' "$EM"
} >"$F/notfence.md"

T="$TEST_TMPDIR/targets.tsv"
printf '%s\t%s\n' plain.md "$F/plain.md" listfence.md "$F/listfence.md" markers.md "$F/markers.md" \
  filemark.md "$F/filemark.md" >"$T"

out="$(bash "$CROSS" --targets "$T" 2>&1)"
rc=$?
assert_exit "count: exit 0" 0 "$rc"
assert_contains "count: two em-dash lines, one of them holding two dashes" "$out" "CrossCheck: file=plain.md em_dash_lines=2"
assert_contains "count: a fence opened after a list marker is code" "$out" "CrossCheck: file=listfence.md em_dash_lines=1"
assert_contains "count: inline code and ignore markers are not counted" "$out" "CrossCheck: file=markers.md em_dash_lines=2"
assert_contains "count: a file marker skips the whole file" "$out" "CrossCheck: file=filemark.md em_dash_lines=0"
assert_not_contains "count: no total without detector output" "$out" "CrossCheck total:"
printf '%s\t%s\n' dedent.md "$F/dedent.md" >"$TEST_TMPDIR/dedent.tsv"
out="$(bash "$CROSS" --targets "$TEST_TMPDIR/dedent.tsv" 2>&1)"
assert_contains "count: a dedented line closes a list-item fence" "$out" "CrossCheck: file=dedent.md em_dash_lines=1"
mkdir "$TEST_TMPDIR/assign"
cp "$F/plain.md" "$TEST_TMPDIR/assign/name=x.md"
printf 'name=x.md\n' >"$TEST_TMPDIR/assign.tsv"
out="$(cd "$TEST_TMPDIR/assign" && bash "$CROSS" --targets "$TEST_TMPDIR/assign.tsv" 2>&1 </dev/null)"
assert_contains "count: a relative name holding = is read as a file" "$out" "CrossCheck: file=name=x.md em_dash_lines=2"
printf '%s\t%s\n' notfence.md "$F/notfence.md" >"$TEST_TMPDIR/notfence.tsv"
out="$(bash "$CROSS" --targets "$TEST_TMPDIR/notfence.tsv" 2>&1)"
assert_contains "count: openers the detector rejects stay prose" "$out" "CrossCheck: file=notfence.md em_dash_lines=4"

bash "$CROSS" >/dev/null 2>&1
rc=$?
assert_exit "usage: no --targets exits 2" 2 "$rc"

D="$TEST_TMPDIR/detector.txt"
{
  em_dash_rows plain.md 3 5
  em_dash_rows listfence.md 6
  em_dash_rows markers.md 6 7
  printf 'Declined: file=filemark.md cause=file-marker\n'
} >"$D"
out="$(bash "$CROSS" --targets "$T" --detector "$D" 2>&1)"
assert_not_contains "agree: matching counts print no Disagree row" "$out" "Disagree:"
assert_contains "agree: a declined file is skipped" "$out" "CrossCheck: file=filemark.md skipped=declined"
assert_contains "agree: total counts compared files only" "$out" "CrossCheck total: files=3 disagreements=0"

em_dash_rows plain.md 4 >>"$D"
out="$(bash "$CROSS" --targets "$T" --detector "$D" 2>&1)"
assert_contains "disagree: a wrong detector count names the extra line" "$out" \
  "Disagree: file=plain.md detector=3 cross_check=2 detector_only=4 cross_check_only=-"
assert_contains "disagree: the total counts it" "$out" "CrossCheck total: files=3 disagreements=1"

D2="$TEST_TMPDIR/detector-lines.txt"
em_dash_rows plain.md 3 4 >"$D2"
printf 'plain.md\t%s\n' "$F/plain.md" >"$TEST_TMPDIR/plain.tsv"
out="$(bash "$CROSS" --targets "$TEST_TMPDIR/plain.tsv" --detector "$D2" 2>&1)"
rc=$?
assert_exit "disagree: a line-set mismatch still exits 0" 0 "$rc"
assert_contains "disagree: equal counts over different lines name both sides" "$out" \
  "Disagree: file=plain.md detector=2 cross_check=2 detector_only=4 cross_check_only=5"

D3="$TEST_TMPDIR/detector-excerpt.txt"
{
  printf 'Finding: rule=ai-slop/audit/rule-em-dash file=plain.md line=3 fired=zero-tolerance excerpt=a line=9 fired=b\n'
  em_dash_rows plain.md 5
} >"$D3"
out="$(bash "$CROSS" --targets "$TEST_TMPDIR/plain.tsv" --detector "$D3" 2>&1)"
assert_contains "disagree: an excerpt holding line= does not move the parsed line" "$out" \
  "CrossCheck total: files=1 disagreements=0"

D4="$TEST_TMPDIR/detector-dup.txt"
em_dash_rows plain.md 3 3 5 >"$D4"
out="$(bash "$CROSS" --targets "$TEST_TMPDIR/plain.tsv" --detector "$D4" 2>&1)"
assert_contains "disagree: a line reported twice differs by count only" "$out" \
  "Disagree: file=plain.md detector=3 cross_check=2 detector_only=- cross_check_only=-"

D5="$TEST_TMPDIR/detector-filemark.txt"
em_dash_rows filemark.md 1 >"$D5"
printf 'filemark.md\t%s\n' "$F/filemark.md" >"$TEST_TMPDIR/filemark.tsv"
out="$(bash "$CROSS" --targets "$TEST_TMPDIR/filemark.tsv" --detector "$D5" 2>&1)"
assert_contains "disagree: a file marker resets the line set" "$out" \
  "Disagree: file=filemark.md detector=1 cross_check=0 detector_only=1 cross_check_only=-"

cross_check_with_config allowcfg 'rule_allowed_paths:' '  rule-em-dash: ["plain.*"]'
assert_contains "allowed: a rule_allowed_paths file is skipped" "$out" "CrossCheck: file=plain.md skipped=rule-allowed"
assert_not_contains "allowed: and never compared" "$out" "Disagree: file=plain.md"

cross_check_with_config globcfg 'rule_allowed_paths:' '  rule-em-dash: ["**/docs/**", "**/plain.md"]'
assert_contains "allowed: a relative glob is not tried on the absolute path" "$out" "CrossCheck: file=listfence.md em_dash_lines="
printf 'plain.md\n' >"$TEST_TMPDIR/keyonly.tsv"
out="$(cd "$F" && CLAUDE_PROJECT_DIR="$TEST_TMPDIR/globcfg" bash "$CROSS" --targets "$TEST_TMPDIR/keyonly.tsv" 2>&1)"
assert_contains "allowed: a **/ glob covers a root-level file" "$out" "CrossCheck: file=plain.md skipped=rule-allowed"

cross_check_with_config disabledcfg 'disabled_rules: ["rule-em-dash"]'
assert_contains "disabled: the comparison is skipped" "$out" "CrossCheck: comparison skipped: rule-em-dash disabled"
assert_not_contains "disabled: no file rows" "$out" "CrossCheck: file="

cross_check_dir "$F" real
assert_contains "real detector: zero disagreements over the fixtures" "$out" "CrossCheck total: files=5 disagreements=0"

G="$TEST_TMPDIR/gen"
mkdir -p "$G"
{
  printf 'Mention `<!-- BEGIN GENERATED: x -->` and %s dash.\n' "$EM"
  printf '<!-- BEGIN GENERATED: x. Run scripts/x.py -->\nInside %s it.\n<!-- END GENERATED: x -->\n' "$EM"
  printf 'After %s it.\n' "$EM"
} >"$G/generated.md"
cross_check_dir "$G" gen
assert_contains "generated: the region's lines are not counted" "$out" "generated.md em_dash_lines=2"
assert_contains "generated: the detector agrees" "$out" "CrossCheck total: files=1 disagreements=0"

FM="$TEST_TMPDIR/fm"
mkdir -p "$FM"
{
  printf '%s\n' '---'
  printf 'pattern: "...%s..."\n' "$EM"
  printf '%s\n' '---'
  printf 'Prose %s dash.\n' "$EM"
} >"$FM/frontmatter.md"
cross_check_dir "$FM" fm
assert_contains "frontmatter: em dashes in YAML frontmatter are not counted" "$out" "frontmatter.md em_dash_lines=1"
assert_contains "frontmatter: the detector agrees" "$out" "CrossCheck total: files=1 disagreements=0"

mkdir -p "$TEST_TMPDIR/partial"
ln -s "$CROSS" "$SCRIPT_DIR/lib" "$TEST_TMPDIR/partial/"
out="$(bash "$TEST_TMPDIR/partial/cross-check.sh" --help 2>&1)"
assert_exit "a copy without its awk programs refuses to run" 2 "$?"
assert_contains "the refusal names the missing program" "$out" "cannot read $TEST_TMPDIR/partial/em-dash-lines.awk"

finish_cases "$EXPECTED_CASES"
