#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SCRIPT_DIR/measure-invocation.sh"

fails=0
pass() { printf 'ok   - %s\n' "$1"; }
fail() {
  printf 'FAIL - %s\n' "$1" >&2
  fails=$((fails + 1))
}

if ! command -v jq >/dev/null 2>&1; then
  printf 'FAIL - jq is required\n' >&2
  exit 1
fi

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
export MEASURE_INVOCATION_REPO_ROOT="$TMP"

run() { bash "$SUT" "$@"; }

make_skill() {
  local dir="$1" desc="$2"
  mkdir -p "$dir"
  printf '%s\n' "---
description: \"$desc\"
disable-model-invocation: false
---

# Fixture
" >"$dir/SKILL.md"
}

write_probes() {
  local skill_dir="$1"
  local competitor_dir="$2"
  mkdir -p "$TMP/probes"
  cat >"$TMP/probes/target.json" <<EOF
{
  "skill": "fixture:target",
  "plugin": "fixture",
  "skill_dir": "$skill_dir",
  "competitors": ["fixture:rival"],
  "competitor_dirs": {"fixture:rival": "$competitor_dir"},
  "queries": [
    {"id": "pos-train-01", "split": "train", "expect_trigger": true, "request": "lint my skill frontmatter"},
    {"id": "pos-train-02", "split": "train", "expect_trigger": true, "request": "check this skill"},
    {"id": "pos-train-03", "split": "train", "expect_trigger": true, "request": "is this SKILL.md valid"},
    {"id": "pos-train-04", "split": "train", "expect_trigger": true, "request": "validate skill quality"},
    {"id": "pos-train-05", "split": "train", "expect_trigger": true, "request": "check skill before publishing"},
    {"id": "pos-train-06", "split": "train", "expect_trigger": true, "request": "lint the skill contract"},
    {"id": "pos-val-01", "split": "validation", "expect_trigger": true, "request": "validate skill frontmatter"},
    {"id": "pos-val-02", "split": "validation", "expect_trigger": true, "request": "skill quality gate"},
    {"id": "pos-val-03", "split": "validation", "expect_trigger": true, "request": "check this skill please"},
    {"id": "pos-val-04", "split": "validation", "expect_trigger": true, "request": "is this SKILL.md valid today"},
    {"id": "neg-train-01", "split": "train", "expect_trigger": false, "request": "write a brand-new skill for CSV parsing"},
    {"id": "neg-train-02", "split": "train", "expect_trigger": false, "request": "how to write SKILL.md from the authoring playbook"},
    {"id": "neg-train-03", "split": "train", "expect_trigger": false, "request": "create a skill with progressive disclosure"},
    {"id": "neg-train-04", "split": "train", "expect_trigger": false, "request": "authoring best practices for a new skill"},
    {"id": "neg-train-05", "split": "train", "expect_trigger": false, "request": "structure a SKILL.md hub and spokes"},
    {"id": "neg-train-06", "split": "train", "expect_trigger": false, "request": "skill-authoring playbook for descriptions"},
    {"id": "neg-val-01", "split": "validation", "expect_trigger": false, "request": "write me a skill from scratch"},
    {"id": "neg-val-02", "split": "validation", "expect_trigger": false, "request": "create a skill using the authoring playbook"},
    {"id": "neg-val-03", "split": "validation", "expect_trigger": false, "request": "progressive disclosure in a new SKILL.md"},
    {"id": "neg-val-04", "split": "validation", "expect_trigger": false, "request": "authoring a skill body"}
  ]
}
EOF
}

make_skill "$TMP/skills/target" \
  "Skill-authoring QA. Use when: 'check this skill', 'lint my skill', 'is this SKILL.md valid', 'validate skill quality', 'check skill before publishing'."
make_skill "$TMP/skills/rival" \
  "Anthropic skill-authoring playbook. Use when: 'create a skill', 'how to write SKILL.md', 'skill best practices', 'authoring playbook', 'progressive disclosure'."
write_probes "skills/target" "skills/rival"

out="$(run --help 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -q 'listing-overlap is a FLOOR' <<<"$out" && ! grep -q 'set -uo pipefail' <<<"$out"; then
  pass "--help prints the header and stops before code"
else
  fail "--help should print the header (rc=$rc): $out"
fi

out="$(run 2>&1)"
rc=$?
if [[ $rc -eq 2 ]]; then
  pass "no args is usage error (exit 2)"
else
  fail "no args should exit 2 (rc=$rc): $out"
fi

out="$(run validate "$TMP/probes" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -q 'validate: PASS' <<<"$out"; then
  pass "validate accepts a 20-query both-split set"
else
  fail "validate should pass the fixture (rc=$rc): $out"
fi

mkdir -p "$TMP/thin/probes"
jq '.queries = .queries[0:3]' "$TMP/probes/target.json" >"$TMP/thin/probes/target.json"
out="$(run validate "$TMP/thin/probes" 2>&1)"
rc=$?
if [[ $rc -eq 1 ]] && grep -q 'FAIL:' <<<"$out"; then
  pass "validate FAILs a set under 8 queries"
else
  fail "thin set should FAIL (rc=$rc): $out"
fi

mkdir -p "$TMP/nosplit/probes"
jq '.queries[].split = "holdout"' "$TMP/probes/target.json" >"$TMP/nosplit/probes/target.json"
out="$(run validate "$TMP/nosplit/probes" 2>&1)"
rc=$?
if [[ $rc -eq 1 ]] && grep -q 'split must be train or validation' <<<"$out"; then
  pass "validate FAILs an unknown split"
else
  fail "unknown split should FAIL (rc=$rc): $out"
fi

mkdir -p "$TMP/strexpect/probes"
jq '.queries[0].expect_trigger = "true"' "$TMP/probes/target.json" >"$TMP/strexpect/probes/target.json"
out="$(run validate "$TMP/strexpect/probes" 2>&1)"
rc=$?
if [[ $rc -eq 1 ]] && grep -q 'expect_trigger must be a boolean' <<<"$out"; then
  pass "validate FAILs a string expect_trigger"
else
  fail "string expect_trigger should FAIL (rc=$rc): $out"
fi

out="$(run validate "$TMP/probes" 2>&1)"
if ! grep -q 'is not from plugin' <<<"$out"; then
  pass "validate prints no cross-plugin WARN for same-plugin competitors"
else
  fail "same-plugin competitors should get no cross-plugin WARN: $out"
fi

mkdir -p "$TMP/crossplugin/probes"
jq '.competitors += ["other:rival", "third:rival"]' "$TMP/probes/target.json" >"$TMP/crossplugin/probes/target.json"
out="$(run validate "$TMP/crossplugin/probes" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] &&
  grep -q "WARN: .*target.json (fixture:target): 2 competitor(s) not from plugin 'fixture': 'other:rival', 'third:rival'" <<<"$out" &&
  [[ "$(grep -c 'not from plugin' <<<"$out")" -eq 1 ]] &&
  grep -q 'INFO: 2 competitor(s) in 1 probe file(s) are not from the file.s plugin;.*--verbose' <<<"$out" &&
  grep -q 'validate: PASS (5 warning(s))' <<<"$out" &&
  ! grep -q 'INFO: fixture:target: ' <<<"$out" && ! grep -q 'FAIL:' <<<"$out"; then
  pass "validate WARNs once per file naming every cross-plugin competitor, counts each, and still passes"
else
  fail "cross-plugin competitors should give one WARN per file, the per-competitor count, and exit 0 (rc=$rc): $out"
fi
for args in "--verbose" "--verbose --copy-span 4" "--copy-span 4 --verbose"; do
  # shellcheck disable=SC2086 # word-split the option list on purpose
  out="$(run validate $args "$TMP/crossplugin/probes" 2>&1)"
  rc=$?
  if [[ $rc -eq 0 ]] &&
    grep -q "WARN: .*target.json (fixture:target): competitor 'other:rival' is not from plugin 'fixture'; a rewrite" <<<"$out" &&
    grep -q "WARN: .*competitor 'third:rival' is not from plugin 'fixture'" <<<"$out" &&
    grep -q 'INFO: fixture:target: listing ' <<<"$out" &&
    grep -q 'INFO: fixture:target: 20 queries (pos=10 neg=10 train=12 validation=8)' <<<"$out" &&
    grep -q 'validate: PASS (5 warning(s))' <<<"$out" && ! grep -q 'competitor(s) in' <<<"$out"; then
    pass "validate $args prints one WARN per competitor and the per-skill INFO lines"
  else
    fail "validate $args should print the per-competitor and per-skill lines (rc=$rc): $out"
  fi
done
out="$(run validate --quiet "$TMP/probes" 2>&1)"
rc=$?
if [[ $rc -eq 2 ]] && grep -q 'unknown validate option --quiet' <<<"$out"; then
  pass "validate rejects an unknown option"
else
  fail "validate --quiet should exit 2 (rc=$rc): $out"
fi

score_json="$(run score "$TMP/probes" 2>"$TMP/score.err")"
rc=$?
printf '%s\n' "$score_json" >"$TMP/score.json"
if [[ $rc -eq 0 ]] && jq -e '.method == "listing-overlap" and (.skills | length == 1)' "$TMP/score.json" >/dev/null; then
  pass "score emits a listing-overlap report"
else
  fail "score should emit a report (rc=$rc): $(cat "$TMP/score.err") $score_json"
fi

train_tr="$(jq -r '.skills[0].splits.train.trigger_rate' "$TMP/score.json")"
val_tr="$(jq -r '.skills[0].splits.validation.trigger_rate' "$TMP/score.json")"
train_ft="$(jq -r '.skills[0].splits.train.false_trigger_rate' "$TMP/score.json")"
val_ft="$(jq -r '.skills[0].splits.validation.false_trigger_rate' "$TMP/score.json")"
awk -v t="$train_tr" -v v="$val_tr" 'BEGIN { exit !((t+0) >= 0.5 && (v+0) >= 0.5) }'
tr_ok=$?
awk -v t="$train_ft" -v v="$val_ft" 'BEGIN { exit !((t+0) <= 0.5 && (v+0) <= 0.5) }'
ft_ok=$?
if [[ $tr_ok -eq 0 && $ft_ok -eq 0 ]]; then
  pass "score reports train and validation trigger_rate >= 0.5 and false_trigger_rate <= 0.5 (train=$train_tr/$train_ft val=$val_tr/$val_ft)"
else
  fail "rates off the fixture floor (train=$train_tr/$train_ft val=$val_tr/$val_ft) stderr=$(cat "$TMP/score.err")"
fi

n_train="$(jq '.skills[0].splits.train.n' "$TMP/score.json")"
n_val="$(jq '.skills[0].splits.validation.n' "$TMP/score.json")"
if [[ "$n_train" == "12" && "$n_val" == "8" ]]; then
  pass "score keeps the 12/8 train/validation split"
else
  fail "expected 12/8 split, got $n_train/$n_val"
fi

cmp_json="$(run compare "$TMP/score.json" "$TMP/score.json")"
delta="$(jq -r '.skills[0].validation.trigger_rate_delta' <<<"$cmp_json")"
if awk -v d="$delta" 'BEGIN { exit !(d+0 == 0) }'; then
  pass "compare against self is a zero validation delta"
else
  fail "self-compare delta should be 0, got $delta ($cmp_json)"
fi

jq '
  .skills[0].splits.validation.trigger_rate = ((.skills[0].splits.validation.trigger_rate // 0) + 0.25)
  | .skills[0].splits.validation.false_trigger_rate = ((.skills[0].splits.validation.false_trigger_rate // 0) * 0.5)
' "$TMP/score.json" >"$TMP/treatment.json"
cmp_json="$(run compare "$TMP/score.json" "$TMP/treatment.json")"
tdelta="$(jq -r '.skills[0].validation.trigger_rate_delta' <<<"$cmp_json")"
if awk -v d="$tdelta" 'BEGIN { exit !(d+0 > 0) }'; then
  pass "compare reports a positive validation trigger_rate delta after a rewrite-shaped bump"
else
  fail "expected positive delta, got $tdelta ($cmp_json)"
fi

printf 'not json\n' >"$TMP/malformed.json"
if run compare "$TMP/score.json" "$TMP/malformed.json" >/dev/null 2>&1; then
  fail "compare on a malformed report should exit non-zero"
else
  pass "compare on a malformed report exits non-zero"
fi

emit_dir="$TMP/eval-out"
run emit-plugin-eval "$TMP/probes" "$emit_dir" >/dev/null
n_cases="$(find "$emit_dir" -mindepth 1 -maxdepth 1 -type d | wc -l)"
if [[ "$n_cases" -eq 20 ]] && [[ -f "$emit_dir/fixture-target-pos-train-01/prompt.md" ]] &&
  [[ -f "$emit_dir/fixture-target-pos-train-01/graders/skill-fired.md" ]] &&
  [[ -f "$emit_dir/fixture-target-neg-train-01/graders/skill-quiet.md" ]]; then
  pass "emit-plugin-eval writes 20 cases with fire and quiet graders"
else
  fail "emit-plugin-eval layout wrong (n=$n_cases)"
fi

if grep -qxF 'allowed_tools: [Skill, Read, Glob, Grep]' "$emit_dir/fixture-target-pos-train-01/prompt.md"; then
  pass "emit-plugin-eval allows read-only tools beside Skill"
else
  fail "emit-plugin-eval prompt.md lacks the four-tool allowed_tools line"
fi

if grep -qF -- '--disallow-tools Read Glob Grep Agent' "$emit_dir/README.md"; then
  pass "emit-plugin-eval README runs the cases without the search tools or subagents"
else
  fail "emit-plugin-eval README run line lacks --disallow-tools Read Glob Grep Agent"
fi

if run emit-plugin-eval "$TMP/probes" "$emit_dir" >/dev/null 2>&1; then
  fail "emit-plugin-eval into a non-empty dir should refuse"
else
  pass "emit-plugin-eval refuses a non-empty out dir"
fi

if [[ -f "$emit_dir/fixture-target-pos-train-01/prompt.md" ]] && ! grep -rq '^plugins:' "$emit_dir"; then
  pass "emit-plugin-eval writes no plugins: line without cross-plugin competitors"
else
  fail "emit-plugin-eval wrote a plugins: line for same-plugin competitors only"
fi

write_cross_probe() {
  mkdir -p "$TMP/$1"
  printf '%s\n' "{\"skill\": \"fixture:target\", \"plugin\": \"fixture\", \"skill_dir\": \"skills/target\",
  \"competitors\": $2,
  \"queries\": [{\"id\": \"pos-train-01\", \"split\": \"train\", \"expect_trigger\": true, \"request\": \"check this skill\"}]}" >"$TMP/$1/target.json"
}
mkdir -p "$TMP/plugins/fixture" "$TMP/plugins/alpha" "$TMP/plugins/beta"
write_cross_probe probes-cross '["beta:x", "alpha:y", "alpha:z", "fixture:rival"]'
run emit-plugin-eval "$TMP/probes-cross" "$TMP/plugins/fixture/probe-evals" >/dev/null 2>&1
_up3="$(printf '%0.s../' {1..3})"
if grep -qxF "plugins: [\"../..\", \"${_up3}alpha\", \"${_up3}beta\"]" "$TMP/plugins/fixture/probe-evals/fixture-target-pos-train-01/prompt.md"; then
  pass "emit-plugin-eval lists the target and each rival plugin under plugins:"
else
  fail "emit-plugin-eval plugins: line wrong: $(grep '^plugins:' "$TMP/plugins/fixture/probe-evals/fixture-target-pos-train-01/prompt.md")"
fi
run emit-plugin-eval "$TMP/probes-cross" "$TMP/plugins/fixture/a/b" >/dev/null 2>&1
_up4="$(printf '%0.s../' {1..4})"
if grep -qxF "plugins: [\"${_up3%/}\", \"${_up4}alpha\", \"${_up4}beta\"]" "$TMP/plugins/fixture/a/b/fixture-target-pos-train-01/prompt.md"; then
  pass "emit-plugin-eval computes plugins: paths from where the cases land"
else
  fail "emit-plugin-eval plugins: paths ignore the out dir depth: $(grep '^plugins:' "$TMP/plugins/fixture/a/b/fixture-target-pos-train-01/prompt.md")"
fi

write_cross_probe probes-missing '["alpha:y", "gamma:q"]'
out="$(run emit-plugin-eval "$TMP/probes-missing" "$TMP/plugins/fixture/missing-evals" 2>&1)"
rc=$?
if [[ $rc -eq 2 ]] && grep -qF 'needs plugin gamma' <<<"$out" && [[ ! -e "$TMP/plugins/fixture/missing-evals" ]]; then
  pass "emit-plugin-eval refuses a competitor plugin with no directory, before writing"
else
  fail "emit-plugin-eval should exit 2 for a missing competitor plugin and write nothing (rc=$rc): $out"
fi

outside="$(mktemp -d)" || exit 2
out="$(run emit-plugin-eval "$TMP/probes-cross" "$outside/evals" 2>&1)"
rc=$?
if [[ $rc -eq 2 ]] && grep -qF 'must sit inside' <<<"$out" && [[ ! -e "$outside/evals" ]]; then
  pass "emit-plugin-eval refuses an out dir outside the repo root when a probe has rivals"
else
  fail "emit-plugin-eval should exit 2 for an out dir outside the repo root (rc=$rc): $out"
fi
mkdir -p "$outside/kept"
out="$(run emit-plugin-eval "$TMP/probes-cross" "$outside/kept" 2>&1)"
if [[ -d "$outside/kept" ]]; then
  pass "emit-plugin-eval leaves an empty out dir it did not create"
else
  fail "emit-plugin-eval removed an out dir it did not create"
fi
rm -rf "${outside:?}"

jq '.skills = []' "$TMP/score.json" >"$TMP/empty.json"
if run compare "$TMP/score.json" "$TMP/empty.json" >/dev/null 2>&1; then
  fail "compare over mismatched skill sets should exit non-zero"
else
  pass "compare refuses mismatched skill sets"
fi

mkdir -p "$TMP/badrival/probes"
jq '.competitor_dirs = {}' "$TMP/probes/target.json" >"$TMP/badrival/probes/target.json"
out="$(run score "$TMP/badrival/probes" 2>&1)"
rc=$?
if [[ $rc -ne 0 ]] && grep -q "competitor 'fixture:rival' has no competitor_dirs entry and 'plugins/fixture/skills/rival' does not resolve" <<<"$out"; then
  pass "score refuses a competitor whose derived directory does not exist"
else
  fail "score with an unloadable competitor should exit non-zero and name the derived path (rc=$rc): $out"
fi

make_skill "$TMP/plugins/fixture/skills/rival" \
  "Anthropic skill-authoring playbook. Use when: 'create a skill', 'how to write SKILL.md', 'skill best practices', 'authoring playbook', 'progressive disclosure'."
mkdir -p "$TMP/derived/probes"
jq 'del(.competitor_dirs)' "$TMP/probes/target.json" >"$TMP/derived/probes/target.json"
derived_json="$(run score "$TMP/derived/probes" 2>"$TMP/derived.err")"
rc=$?
if [[ $rc -eq 0 ]] &&
  [[ "$(jq -S 'del(.generated_at)' <<<"$derived_json")" == "$(jq -S 'del(.generated_at)' "$TMP/score.json")" ]]; then
  pass "score derives a competitor's directory from its plugin:skill id"
else
  fail "score should resolve fixture:rival from plugins/fixture/skills/rival (rc=$rc): $(cat "$TMP/derived.err") $derived_json"
fi
rm -rf "$TMP/plugins"

mkdir -p "$TMP/bareid/probes"
jq 'del(.competitor_dirs) | .competitors = ["rival"]' "$TMP/probes/target.json" >"$TMP/bareid/probes/target.json"
out="$(run score "$TMP/bareid/probes" 2>&1)"
rc=$?
if [[ $rc -eq 1 ]] && grep -q "competitor 'rival' is not a plugin:skill id and has no competitor_dirs entry" <<<"$out"; then
  pass "score refuses a competitor with no plugin:skill id and no competitor_dirs entry"
else
  fail "a bare competitor id with no entry should exit 1 (rc=$rc): $out"
fi

mkdir -p "$TMP/gone/probes"
jq '.skill_dir = "skills/absent" | .competitor_dirs = {} | .competitors = []' "$TMP/probes/target.json" >"$TMP/gone/probes/target.json"
out="$(run score "$TMP/gone/probes" 2>&1)"
rc=$?
if [[ $rc -eq 2 ]] && grep -q 'none of the 1 probe file(s)' <<<"$out" && grep -q 'MEASURE_INVOCATION_REPO_ROOT' <<<"$out"; then
  pass "score exits 2 with guidance when every skill_dir is unresolved"
else
  fail "all-unresolved score should exit 2 with the message (rc=$rc): $out"
fi

out="$(run validate "$TMP/gone/probes" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -q "WARN:.*skill_dir 'skills/absent' does not resolve" <<<"$out" &&
  grep -q 'INFO: 1 of 1 probe file(s) have a skill_dir that does not resolve' <<<"$out"; then
  pass "validate keeps the WARN, exits 0, and reports the unresolved count"
else
  fail "validate over unresolved skill_dir should exit 0 with WARN and INFO (rc=$rc): $out"
fi

mkdir -p "$TMP/mixed/probes"
cp "$TMP/gone/probes/target.json" "$TMP/mixed/probes/a-gone.json"
sed 's/"fixture:target"/"fixture:target2"/' "$TMP/probes/target.json" >"$TMP/mixed/probes/b-here.json"
out="$(run score "$TMP/mixed/probes" 2>&1)"
rc=$?
if [[ $rc -eq 1 ]] && grep -q "cannot resolve skill_dir 'skills/absent'" <<<"$out"; then
  pass "score keeps the per-skill error and exit 1 when only some skill_dirs resolve"
else
  fail "partial-unresolved score should exit 1 (rc=$rc): $out"
fi

out="$(run compare "$TMP/score.json" "$TMP/malformed.json" 2>&1)"
rc=$?
if [[ $rc -eq 2 ]]; then
  pass "compare on a malformed report exits 2"
else
  fail "compare on a malformed report should exit 2 (rc=$rc): $out"
fi
run compare "$TMP/score.json" "$TMP/empty.json" >/dev/null 2>&1
rc=$?
if [[ $rc -eq 2 ]]; then
  pass "compare over mismatched skill sets exits 2"
else
  fail "compare over mismatched skill sets should exit 2 (rc=$rc)"
fi

run emit-plugin-eval "$TMP/probes" /dev/null/x >/dev/null 2>&1
rc=$?
if [[ $rc -eq 2 ]]; then
  pass "emit-plugin-eval exits 2 when the out dir cannot be created"
else
  fail "emit-plugin-eval into an uncreatable dir should exit 2 (rc=$rc)"
fi

out="$(run score --method 2>&1)"
rc=$?
if [[ $rc -eq 2 ]] && grep -q -- '--method needs a value' <<<"$out"; then
  pass "score --method without a value says so"
else
  fail "score --method without a value should be named (rc=$rc): $out"
fi

mkdir -p "$TMP/empty-probes" "$TMP/tmpfix"
TMPDIR="$TMP/tmpfix" run score "$TMP/empty-probes" >/dev/null 2>&1
if [[ -z "$(ls -A "$TMP/tmpfix")" ]]; then
  pass "score removes its temp dir on an early exit"
else
  fail "score left a temp dir behind: $(ls "$TMP/tmpfix")"
fi

mkdir -p "$TMP/it's"
out="$(TMPDIR="$TMP/it's" run score "$TMP/empty-probes" 2>&1)"
if [[ -z "$(ls -A "$TMP/it's")" ]] && ! grep -q 'unexpected EOF' <<<"$out"; then
  pass "score cleans up when TMPDIR contains a quote"
else
  fail "score mishandled a quote in TMPDIR: $out"
fi

if grep -qx 'runs: 3' "$emit_dir/fixture-target-pos-train-01/prompt.md"; then
  pass "emit-plugin-eval defaults to runs: 3"
else
  fail "emit-plugin-eval should default to runs: 3: $(head -5 "$emit_dir/fixture-target-pos-train-01/prompt.md")"
fi
run emit-plugin-eval --runs 5 "$TMP/probes" "$TMP/eval-out-5" >/dev/null 2>&1
if grep -qx 'runs: 5' "$TMP/eval-out-5/fixture-target-pos-train-01/prompt.md" 2>/dev/null; then
  pass "emit-plugin-eval --runs 5 writes runs: 5"
else
  fail "emit-plugin-eval --runs 5 should write runs: 5"
fi
out="$(run emit-plugin-eval --runs 0 "$TMP/probes" "$TMP/eval-out-0" 2>&1)"
rc=$?
if [[ $rc -eq 2 ]] && grep -q -- '--runs needs a positive integer' <<<"$out"; then
  pass "emit-plugin-eval --runs 0 is a usage error"
else
  fail "emit-plugin-eval --runs 0 should exit 2 (rc=$rc): $out"
fi

cfg="$TMP/cfg-repo"
mkdir -p "$cfg/docs/conventions"
cp -R "$TMP/probes" "$TMP/skills" "$cfg/"
GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git init -q "$cfg"
emit_runs() {
  local name="$1"
  shift
  MEASURE_INVOCATION_REPO_ROOT="$cfg" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
    run emit-plugin-eval "$@" "$cfg/probes" "$TMP/$name" >/dev/null 2>"$TMP/$name.err"
  grep -x 'runs: [0-9]*' "$TMP/$name/fixture-target-pos-train-01/prompt.md" 2>/dev/null
}
printf 'plugin_eval_runs: 7\n' >"$cfg/docs/conventions/skill-quality.yaml"
got="$(emit_runs runs-team)"
if [[ "$got" == 'runs: 7' ]] && grep -q 'INFO: runs per case: 7 (docs/conventions/skill-quality.yaml)' "$TMP/runs-team.err"; then
  pass "emit-plugin-eval reads plugin_eval_runs from the team file"
else
  fail "team plugin_eval_runs 7 should write runs: 7 (got '$got'): $(cat "$TMP/runs-team.err")"
fi
printf 'plugin_eval_runs: 9\n' >"$cfg/docs/conventions/skill-quality.local.yaml"
got="$(emit_runs runs-local)"
if [[ "$got" == 'runs: 9' ]]; then
  pass "plugin_eval_runs in skill-quality.local.yaml beats the team file"
else
  fail ".local plugin_eval_runs 9 should win (got '$got')"
fi
got="$(emit_runs runs-flag --runs 2)"
if [[ "$got" == 'runs: 2' ]] && grep -q 'INFO: runs per case: 2 (--runs)' "$TMP/runs-flag.err"; then
  pass "--runs beats the plugin_eval_runs setting"
else
  fail "--runs 2 should beat the setting (got '$got')"
fi
printf 'plugin_eval_runs: zero\n' >"$cfg/docs/conventions/skill-quality.local.yaml"
got="$(emit_runs runs-bad)"
if [[ "$got" == 'runs: 3' ]] && grep -q "WARN: docs/conventions/skill-quality.local.yaml: plugin_eval_runs is 'zero'" "$TMP/runs-bad.err"; then
  pass "an invalid plugin_eval_runs layer warns and falls back to 3"
else
  fail "invalid .local plugin_eval_runs should warn and write runs: 3 (got '$got'): $(cat "$TMP/runs-bad.err")"
fi

cmp_out="$(run compare "$TMP/score.json" "$TMP/score.json" 2>"$TMP/cmp.err")"
if jq -e '.skills[0].validation.trigger_rate_within_noise == true
    and (.skills[0].validation.trigger_rate_delta_interval | length == 2)' <<<"$cmp_out" >/dev/null &&
  grep -q 'fixture:target validation trigger_rate delta .* within noise' "$TMP/cmp.err"; then
  pass "compare against self reports an interval and within noise"
else
  fail "self-compare should report an interval and within noise: $cmp_out $(cat "$TMP/cmp.err")"
fi
paired_report() {
  jq --argjson n "$2" --arg prefix "$3" --argjson hits "$4" \
    '.skills[0].cases |= (map(select(.split != "validation"))
      + [range(0; $n) | {id: ($prefix + tostring), split: "validation", expect_trigger: true,
          predicted: (. < $hits), correct: (. < $hits)}])' "$TMP/score.json" >"$1"
}
paired_report "$TMP/pair-base.json" 100 p 0
paired_report "$TMP/pair-treat.json" 100 p 10
cmp_out="$(run compare "$TMP/pair-base.json" "$TMP/pair-treat.json" 2>"$TMP/cmp.err")"
if jq -e '.skills[0].validation.trigger_rate_within_noise == false
    and .skills[0].validation.trigger_rate_delta_interval[0] > 0' <<<"$cmp_out" >/dev/null &&
  ! grep -q 'validation trigger_rate delta .* within noise' "$TMP/cmp.err"; then
  pass "compare does not call 10 of 100 probes flipping miss to hit within noise"
else
  fail "10 of 100 positive probes flipping miss to hit should clear noise: $cmp_out $(cat "$TMP/cmp.err")"
fi
paired_report "$TMP/other-treat.json" 100 q 10
cmp_out="$(run compare "$TMP/pair-base.json" "$TMP/other-treat.json" 2>/dev/null)"
if jq -e '.skills[0].validation.trigger_rate_delta_interval == null
    and .skills[0].validation.trigger_rate_within_noise == null' <<<"$cmp_out" >/dev/null; then
  pass "compare reports no interval when the probe ids differ between reports"
else
  fail "differing probe ids should give a null interval: $cmp_out"
fi
paired_report "$TMP/tiny-base.json" 4 p 0
paired_report "$TMP/tiny-treat.json" 4 p 3
paired_report "$TMP/one-base.json" 1 p 0
paired_report "$TMP/one-treat.json" 1 p 1
cmp_tiny="$(run compare "$TMP/tiny-base.json" "$TMP/tiny-treat.json" 2>/dev/null)"
cmp_one="$(run compare "$TMP/one-base.json" "$TMP/one-treat.json" 2>/dev/null)"
if jq -e '.skills[0].validation.trigger_rate_delta_interval[1] == 1' <<<"$cmp_tiny" >/dev/null &&
  jq -e '.skills[0].validation.trigger_rate_delta_interval == null' <<<"$cmp_one" >/dev/null; then
  pass "compare clamps the interval to 1 and reports no interval for a single probe"
else
  fail "interval should clamp at 1 and be null for one probe: $cmp_tiny $cmp_one"
fi

mkdir -p "$TMP/leak/probes"
jq '.queries[0].request = "before I ship, check skill before publishing for me"
    | .queries[10].request = "Skill-authoring QA. Use when you want it"' \
  "$TMP/probes/target.json" >"$TMP/leak/probes/target.json"
jq '.queries |= map(if .expect_trigger and .id != "pos-train-01" then .request = "does my new helper look ready" else . end)' \
  "$TMP/leak/probes/target.json" >"$TMP/leak/probes/t.json" && mv "$TMP/leak/probes/t.json" "$TMP/leak/probes/target.json"
out="$(run validate "$TMP/leak/probes" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -q "WARN:.*pos-train-01.*copies \"check skill before publishing\"" <<<"$out" &&
  [[ "$(grep -c 'copies "' <<<"$out")" -eq 1 ]]; then
  pass "validate warns once on a should-trigger probe copying 4 listing words"
else
  fail "validate should warn on the leaky positive only (rc=$rc): $out"
fi
out="$(run validate --copy-span 5 "$TMP/leak/probes" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && ! grep -q 'copies "' <<<"$out"; then
  pass "validate --copy-span 5 silences a 4-word copy"
else
  fail "--copy-span 5 should silence a 4-word copy (rc=$rc): $out"
fi
out="$(run validate --copy-span x "$TMP/leak/probes" 2>&1)"
rc=$?
if [[ $rc -eq 2 ]] && grep -q -- '--copy-span needs a positive integer' <<<"$out"; then
  pass "validate --copy-span x is a usage error"
else
  fail "validate --copy-span x should exit 2 (rc=$rc): $out"
fi

mkdir -p "$TMP/dmi/skills/dmi-rival" "$TMP/dmi/probes"
printf '%s\n' '---
description: "Skill-authoring QA. Use when: '\''check this skill'\'', '\''lint my skill'\'', '\''is this SKILL.md valid'\'', '\''validate skill quality'\'', '\''check skill before publishing'\''."
disable-model-invocation: true
---

# User-only setup fixture
' >"$TMP/dmi/skills/dmi-rival/SKILL.md"
jq '.competitors += ["fixture:dmi-rival"] | .competitor_dirs["fixture:dmi-rival"] = "dmi/skills/dmi-rival"' \
  "$TMP/probes/target.json" >"$TMP/dmi/probes/target.json"
out="$(run validate "$TMP/dmi/probes" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] &&
  grep -q "WARN: 1 competitor(s) in 1 probe file(s) set disable-model-invocation: true" <<<"$out" &&
  ! grep -q "fixture:dmi-rival" <<<"$out"; then
  pass "validate collapses disable-model-invocation: true competitor warnings into one summary line by default"
else
  fail "validate should collapse dmi:true competitor warnings by default (rc=$rc): $out"
fi
out_v="$(run validate --verbose "$TMP/dmi/probes" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -q "WARN:.*fixture:dmi-rival.*disable-model-invocation: true" <<<"$out_v"; then
  pass "validate --verbose names each disable-model-invocation: true competitor"
else
  fail "validate --verbose should name each dmi:true competitor (rc=$rc): $out_v"
fi
dmi_score="$(run score "$TMP/dmi/probes" 2>"$TMP/dmi-score.err")"
rc=$?
dmi_tr="$(jq -r '.skills[0].splits.train.trigger_rate' <<<"$dmi_score")"
dmi_winners="$(jq -r '.skills[0].cases[].winner' <<<"$dmi_score")"
if [[ $rc -eq 0 ]] &&
  grep -q "INFO: fixture:target: skipping competitor 'fixture:dmi-rival' (disable-model-invocation: true" "$TMP/dmi-score.err" &&
  ! grep -q 'fixture:dmi-rival' <<<"$dmi_winners" &&
  awk -v t="$dmi_tr" 'BEGIN { exit !(t+0 == 1) }'; then
  pass "score skips disable-model-invocation: true competitors so user-only skills never beat model-invoked targets"
else
  fail "score should skip dmi:true competitor (rc=$rc train_tr=$dmi_tr) err=$(cat "$TMP/dmi-score.err")"
fi

sed -i.bak 's/^disable-model-invocation: true$/disable-model-invocation: "true"/' "$TMP/dmi/skills/dmi-rival/SKILL.md"
run score "$TMP/dmi/probes" >/dev/null 2>"$TMP/dmi-quoted.err"
rc=$?
if [[ $rc -eq 0 ]] && grep -q "skipping competitor 'fixture:dmi-rival'" "$TMP/dmi-quoted.err"; then
  pass "score skips a competitor whose disable-model-invocation is a quoted true"
else
  fail "score should skip a quoted-true competitor (rc=$rc): $(cat "$TMP/dmi-quoted.err")"
fi

mkdir -p "$TMP/plugins/derived-dmi/skills/setup" "$TMP/dmi-only/probes" "$TMP/dmi-emit-out"
printf '%s\n' '---
description: "Skill-authoring QA setup. Use when: '\''check this skill'\''."
disable-model-invocation: true
---

# Derived dmi:true rival
' >"$TMP/plugins/derived-dmi/skills/setup/SKILL.md"
jq '.competitors = ["derived-dmi:setup"] | del(.competitor_dirs)' \
  "$TMP/probes/target.json" >"$TMP/dmi-only/probes/target.json"
dmi_only_score="$(run score "$TMP/dmi-only/probes" 2>"$TMP/dmi-only.err")"
rc=$?
if [[ $rc -eq 0 ]] &&
  grep -q "INFO: fixture:target: skipping competitor 'derived-dmi:setup' (disable-model-invocation: true" "$TMP/dmi-only.err" &&
  jq -e '.skills[0].splits.train.trigger_rate == 1' <<<"$dmi_only_score" >/dev/null; then
  pass "score handles derived-path dmi:true competitors and empty remaining rival sets cleanly"
else
  fail "score should handle all-dmi derived competitor cleanly (rc=$rc) err=$(cat "$TMP/dmi-only.err")"
fi
run emit-plugin-eval "$TMP/dmi-only/probes" "$TMP/dmi-emit-out" >/dev/null 2>&1
rc=$?
if [[ $rc -eq 0 ]] && ! grep -q '^plugins:' "$TMP/dmi-emit-out/fixture-target-pos-train-01/prompt.md"; then
  pass "emit-plugin-eval omits plugins: for cross-plugin competitors whose SKILL.md sets disable-model-invocation: true"
else
  fail "emit-plugin-eval should skip dmi:true cross-plugin rival (rc=$rc)"
fi

mkdir -p "$TMP/trav/probes"
jq '.competitors = ["a:../../skills/rival"] | del(.competitor_dirs)' \
  "$TMP/probes/target.json" >"$TMP/trav/probes/target.json"
out="$(run score "$TMP/trav/probes" 2>&1)"
rc=$?
if [[ $rc -eq 1 ]] && grep -q "is not a plugin:skill id and has no competitor_dirs entry" <<<"$out"; then
  pass "score rejects path-traversal competitor ids rather than deriving plugins/.../.."
else
  fail "score should reject traversal competitor id (rc=$rc): $out"
fi

if [[ $fails -gt 0 ]]; then
  printf 'measure-invocation.test.sh: %s failed\n' "$fails" >&2
  exit 1
fi
printf 'measure-invocation.test.sh: all passed\n'
exit 0
