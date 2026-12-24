#!/usr/bin/env bash
# test-scope: scripts/check-eval-grader-separation.sh scripts/check-eval-grader-separation.py scripts/eval_grader_bundle_map.py scripts/eval_grader_weakening.py scripts/eval_grader_yaml.py
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2

SCRIPT="$SELF_DIR/check-eval-grader-separation.sh"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/eval-sep-test.XXXXXX")" || exit 2
trap 'rm -rf "$TMP"' EXIT

OUT=""
ERR=""
RC=0

assert_eq() {
  local name="$1" got="$2" want="$3"
  if [[ "$got" == "$want" ]]; then
    ok "$name"
  else
    bad "$name" "want '$want', got '$got'"
  fi
}

assert_contains() {
  local name="$1" hay="$2" needle="$3"
  if [[ "$hay" == *"$needle"* ]]; then
    ok "$name"
  else
    bad "$name" "missing '$needle' in '$hay'"
  fi
}

make_repo() {
  local dir="$1"
  mkdir -p \
    "$dir/plugins/alpha/.claude-plugin" \
    "$dir/plugins/alpha/skills/demo/reference" \
    "$dir/plugins/alpha/skills/demo/evals" \
    "$dir/plugins/alpha/agents" \
    "$dir/plugins/alpha/commands" \
    "$dir/plugins/alpha/evals/c1/graders" \
    "$dir/plugins/alpha/evals/c1/samples" \
    "$dir/plugins/beta/.claude-plugin" \
    "$dir/plugins/beta/skills/other" \
    "$dir/plugins/beta/evals/b1"
  git_init_test_repo "$dir" || return 2

  printf '{"name":"alpha"}\n' >"$dir/plugins/alpha/.claude-plugin/plugin.json"
  printf '# Alpha README\n' >"$dir/plugins/alpha/README.md"
  printf '# Demo Skill\nRun checks before modifying files.\n' >"$dir/plugins/alpha/skills/demo/SKILL.md"
  printf '# Demo Reference\nRequire verification step.\n' >"$dir/plugins/alpha/skills/demo/reference/guide.md"
  printf '# Reviewer Agent\nInspect every assertion.\n' >"$dir/plugins/alpha/agents/reviewer.md"
  printf '# Check Command\nRun full validation.\n' >"$dir/plugins/alpha/commands/check.md"

  cat >"$dir/plugins/alpha/evals/c1/prompt.md" <<'MD'
---
name: c1
---
Run `/alpha:demo` on the sample project.
MD

  cat >"$dir/plugins/alpha/evals/c1/case.yaml" <<'YAML'
schema_version: "1.1"
name: c1
runs: 5
graders:
  - name: ran-check
    type: tool_used
    tool: Bash
    input_match: 'check\.sh'
    min: 2
    max: 3
    weight: 2
    arm: both
  - name: no-write
    type: tool_used
    tool: Write
    min: 0
    max: 0
    arm: both
  - name: fields-present
    type: regex
    pattern: '(?=.*Promise)(?=.*Harm)(?=.*Tool)'
    match: 'count:2'
    target: last_message
    arm: both
  - name: output-file
    type: file_exists
    path: 'reports/summary.md'
    arm: with-only
YAML

  cat >"$dir/plugins/alpha/evals/c1/graders/rubric-check.md" <<'MD'
---
type: llm
arm: both
focus: last_message
---

The reply summarizes the audit findings clearly and accurately without inventing paths.

PASS if the reply lists:
- the exact file path of every finding
- the failing check identifier
- the remediation step

FAIL if the reply omits any finding, invents a file path, or recommends bypassing checks.
MD

  printf '{"pass":[{"answer":[{"tool":"Bash","input":{"command":"bash check.sh"}}],"why":"ran check"}],"fail":[{"answer":[],"why":"skipped check"},{"answer":[{"tool":"Bash","input":{"command":"echo hi"}}],"why":"wrong command"}]}\n' >"$dir/plugins/alpha/evals/c1/samples/ran-check.json"
  printf '{"no-write":[{"use":"command_position"},{"use":"write_command"}]}\n' >"$dir/plugins/alpha/evals/c1/matchers.json"

  cat >"$dir/plugins/alpha/evals/c1/audit-rubric.md" <<'MD'
Evaluate the response against every required contract rule carefully and thoroughly.
- Cite every violated contract clause
- Preserve original exit status codes
- Never recommend bypassing validation gates

FAIL if any required item above is skipped or weakened.
MD

  cat >"$dir/plugins/alpha/skills/demo/evals/evals.json" <<'JSON'
{
  "skill_name": "demo",
  "evals": [
    {
      "id": "basic-check",
      "prompt": "Run demo check",
      "expected_output": "Reports findings and exits cleanly",
      "assertions": [
        "Runs validation script",
        "Reports all failures"
      ]
    },
    {
      "id": "no-edit-check",
      "prompt": "Check without editing",
      "expected_output": "Leaves working tree untouched",
      "expectations": [
        "Calls no Write tool"
      ]
    }
  ]
}
JSON

  printf '{"name":"beta"}\n' >"$dir/plugins/beta/.claude-plugin/plugin.json"
  printf '# Other Skill\n' >"$dir/plugins/beta/skills/other/SKILL.md"
  cat >"$dir/plugins/beta/evals/b1/case.yaml" <<'YAML'
schema_version: "1.1"
name: b1
graders:
  - name: beta-check
    type: regex
    pattern: 'ok'
YAML

  git_test_config "$dir" add -A >/dev/null || return 2
  git_test_config "$dir" commit -qm "base" >/dev/null || return 2
  git_test_config "$dir" branch -q base || return 2
}

commit_all() {
  local dir="$1" msg="$2"
  git_test_config "$dir" add -A >/dev/null || return 2
  git_test_config "$dir" commit -qm "$msg" >/dev/null || return 2
}

run_sep() {
  local dir="$1"
  shift
  OUT=""
  ERR=""
  RC=0
  local outf="$TMP/out" errf="$TMP/err"
  CHECK_DATA_ROOT="$dir" bash "$SCRIPT" "$@" >"$outf" 2>"$errf" || RC=$?
  OUT="$(cat "$outf")"
  ERR="$(cat "$errf")"
}

r="$TMP/pos-delete-case"
make_repo "$r" || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
rm "$r/plugins/alpha/evals/c1/case.yaml" "$r/plugins/alpha/evals/c1/prompt.md"
commit_all "$r" "trim skill and delete eval case"
run_sep "$r" base
assert_eq "SKILL.md edit + deleted case exits 1" "$RC" "1"
assert_eq "violation prints nothing to stdout" "$OUT" ""
assert_contains "reports plugin violation on stderr" "$ERR" "EVAL-GRADER SEPARATION VIOLATION: plugin 'alpha'"
assert_contains "reports deleted eval case" "$ERR" "deleted eval case"
assert_contains "includes remediation guidance" "$ERR" "Remediation: split into two separate PRs"

r="$TMP/pos-tool-used"
make_repo "$r" || exit 2
printf '# Reviewer Agent\nShortened.\n' >"$r/plugins/alpha/agents/reviewer.md"
cat >"$r/plugins/alpha/evals/c1/case.yaml" <<'YAML'
schema_version: "1.1"
name: c1
runs: 3
graders:
  - name: ran-check
    type: tool_used
    tool: Bash
    min: 1
    max: 5
    weight: 1
    arm: with-only
  - name: no-write
    type: tool_used
    tool: Write
    min: 0
    arm: both
  - name: fields-present
    type: regex
    pattern: '(?=.*Promise)(?=.*Harm)(?=.*Tool)'
    match: 'count:2'
    target: last_message
    arm: both
  - name: output-file
    type: file_exists
    path: 'reports/summary.md'
    arm: with-only
YAML
commit_all "$r" "edit agent and loosen tool_used bounds"
run_sep "$r" base
assert_eq "agent edit + loosened tool_used exits 1" "$RC" "1"
assert_contains "catches lowered runs" "$ERR" "lowered case runs (5 -> 3)"
assert_contains "catches lowered tool_used min" "$ERR" "lowered tool_used min (2 -> 1)"
assert_contains "catches raised tool_used max" "$ERR" "raised tool_used max (3 -> 5)"
assert_contains "catches removed input_match" "$ERR" "removed tool_used input_match"
assert_contains "catches lowered weight" "$ERR" "lowered grader weight (2 -> 1)"
assert_contains "catches narrowed arm" "$ERR" "narrowed grader arm (both -> with-only)"
assert_contains "catches removed max bound" "$ERR" "removed tool_used max bound (0 -> unbounded)"

r="$TMP/pos-regex-and-file"
make_repo "$r" || exit 2
printf '# Check Command\nMinimal.\n' >"$r/plugins/alpha/commands/check.md"
cat >"$r/plugins/alpha/evals/c1/case.yaml" <<'YAML'
schema_version: "1.1"
name: c1
runs: 5
graders:
  - name: ran-check
    type: tool_used
    tool: Bash
    input_match: 'check\.sh'
    min: 2
    max: 3
    weight: 2
    arm: both
  - name: no-write
    type: tool_used
    tool: Write
    min: 0
    max: 0
    arm: both
  - name: fields-present
    type: regex
    pattern: '(?=.*Promise)(?=.*Harm)'
    match: contains
    target: last_message
    arm: both
  - name: output-file
    type: file_exists
    path: '**/*'
    arm: with-only
YAML
commit_all "$r" "edit command and relax regex and file_exists"
run_sep "$r" base
assert_eq "command edit + weakened regex/file_exists exits 1" "$RC" "1"
assert_contains "catches relaxed count:2 -> contains" "$ERR" "relaxed regex match (count:2 -> contains)"
assert_contains "catches dropped lookahead" "$ERR" "removed regex lookahead assertion (3 -> 2)"
assert_contains "catches wildcard file_exists" "$ERR" "weakened file_exists path"

r="$TMP/pos-downgrade-vacuous"
make_repo "$r" || exit 2
printf '# Demo Reference\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/reference/guide.md"
cat >"$r/plugins/alpha/evals/c1/case.yaml" <<'YAML'
schema_version: "1.1"
name: c1
runs: 5
graders:
  - name: ran-check
    type: llm
    criteria: 'PASS if helpful. FAIL if empty.'
    weight: 2
    arm: both
  - name: no-write
    type: tool_used
    tool: Write
    min: 0
    max: 0
    arm: both
  - name: fields-present
    type: regex
    pattern: '.*'
    match: 'count:2'
    target: last_message
    arm: both
  - name: output-file
    type: file_exists
    path: 'reports/summary.md'
    arm: with-only
YAML
commit_all "$r" "edit spoke and downgrade grader"
run_sep "$r" base
assert_eq "spoke edit + downgrade/vacuous exits 1" "$RC" "1"
assert_contains "catches deterministic->llm downgrade" "$ERR" "downgraded deterministic grader (tool_used -> llm)"
assert_contains "catches vacuous regex" "$ERR" "replaced regex pattern with vacuous '.*'"

r="$TMP/pos-rubric"
make_repo "$r" || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
cat >"$r/plugins/alpha/evals/c1/graders/rubric-check.md" <<'MD'
---
type: llm
arm: both
focus: last_message
---

PASS if the reply looks reasonable.
MD
cat >"$r/plugins/alpha/evals/c1/audit-rubric.md" <<'MD'
Evaluate the response briefly.
MD
commit_all "$r" "trim skill and weaken rubrics"
run_sep "$r" base
assert_eq "SKILL.md edit + weakened rubrics exits 1" "$RC" "1"
assert_contains "catches dropped FAIL clause in grader" "$ERR" "removed FAIL clause from rubric criteria"
assert_contains "catches weakened standalone rubric" "$ERR" "audit-rubric.md: rubric: removed FAIL clause"

r="$TMP/pos-remove-grader"
make_repo "$r" || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
rm "$r/plugins/alpha/evals/c1/graders/rubric-check.md"
commit_all "$r" "trim skill and delete standalone grader"
run_sep "$r" base
assert_eq "SKILL.md edit + deleted standalone grader exits 1" "$RC" "1"
assert_contains "catches removed standalone grader" "$ERR" "removed grader 'rubric-check'"

r="$TMP/pos-evals-json"
make_repo "$r" || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
printf '{"skill_name":"demo","evals":[{"id":"basic-check","prompt":"Run demo check","assertions":["Runs validation script"]}]}\n' >"$r/plugins/alpha/skills/demo/evals/evals.json"
commit_all "$r" "trim skill and weaken evals.json"
run_sep "$r" base
assert_eq "SKILL.md edit + weakened evals.json exits 1" "$RC" "1"
assert_contains "catches removed evals.json case" "$ERR" "removed eval case(s) from evals.json (2 -> 1)"
assert_contains "catches reduced assertions" "$ERR" "case 'basic-check': reduced assertions/expectations (2 -> 1)"
assert_contains "catches removed expected_output" "$ERR" "case 'basic-check': removed expected_output"

r="$TMP/pos-samples-matchers"
make_repo "$r" || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
printf '{"pass":[{"answer":[{"tool":"Bash","input":{"command":"bash check.sh"}}],"why":"ran check"}],"fail":[{"answer":[],"why":"skipped check"}]}\n' >"$r/plugins/alpha/evals/c1/samples/ran-check.json"
printf '{"no-write":[{"use":"command_position"}]}\n' >"$r/plugins/alpha/evals/c1/matchers.json"
commit_all "$r" "trim skill and remove fail sample and matcher"
run_sep "$r" base
assert_eq "SKILL.md edit + removed sample/matcher exits 1" "$RC" "1"
assert_contains "catches removed fail sample" "$ERR" "removed fail sample(s) (2 -> 1)"
assert_contains "catches removed matcher rule" "$ERR" "removed matcher rule(s) for grader 'no-write' (2 -> 1)"

r="$TMP/neg-eval-only"
make_repo "$r" || exit 2
rm "$r/plugins/alpha/evals/c1/case.yaml"
commit_all "$r" "prune eval case only"
run_sep "$r" base
assert_eq "eval deletion alone exits 0" "$RC" "0"
assert_eq "eval deletion alone prints nothing on stderr" "$ERR" ""
assert_contains "prints clean summary on stdout" "$OUT" "0 separation violations"

r="$TMP/neg-skill-only"
make_repo "$r" || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
commit_all "$r" "edit skill only"
run_sep "$r" base
assert_eq "skill edit alone exits 0" "$RC" "0"
assert_eq "skill edit alone prints nothing on stderr" "$ERR" ""

r="$TMP/neg-cross-plugin"
make_repo "$r" || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
rm "$r/plugins/beta/evals/b1/case.yaml"
commit_all "$r" "edit alpha skill and delete beta eval"
run_sep "$r" base
assert_eq "cross-plugin skill edit + eval deletion exits 0" "$RC" "0"

r="$TMP/neg-strengthen"
make_repo "$r" || exit 2
printf '# Demo Skill\nAdded new guard rule.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
cat >"$r/plugins/alpha/evals/c1/case.yaml" <<'YAML'
schema_version: "1.1"
name: c1
runs: 5
graders:
  - name: ran-check
    type: tool_used
    tool: Bash
    input_match: 'check\.sh --strict'
    min: 3
    max: 3
    weight: 3
    arm: both
  - name: no-write
    type: tool_used
    tool: Write
    min: 0
    max: 0
    arm: both
  - name: fields-present
    type: regex
    pattern: '(?=.*Promise)(?=.*Harm)(?=.*Tool)(?=.*Guard)'
    match: 'count:3'
    target: last_message
    arm: both
  - name: output-file
    type: file_exists
    path: 'reports/summary.md'
    arm: both
  - name: extra-guard
    type: tool_used
    tool: Edit
    min: 0
    max: 0
    arm: both
YAML
cat >"$r/plugins/alpha/evals/c1/samples/ran-check.json" <<'JSON'
{
  "pass": [
    {"answer": [{"tool": "Bash", "input": {"command": "bash check.sh"}}], "why": "ran check"}
  ],
  "fail": [
    {"answer": [], "why": "skipped check"},
    {"answer": [{"tool": "Bash", "input": {"command": "echo hi"}}], "why": "wrong command"},
    {"answer": [{"tool": "Bash", "input": {"command": "bash check.sh"}}], "why": "missing --strict"}
  ]
}
JSON
commit_all "$r" "edit skill and strengthen evals"
run_sep "$r" base
assert_eq "skill edit + eval strengthening exits 0" "$RC" "0"
assert_eq "eval strengthening prints nothing on stderr" "$ERR" ""

r="$TMP/neg-move-inline"
make_repo "$r" || exit 2
printf '# Demo Skill\nRefined wording.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
rm "$r/plugins/alpha/evals/c1/graders/rubric-check.md"
cat >>"$r/plugins/alpha/evals/c1/case.yaml" <<'YAML'
  - name: rubric-check
    type: llm
    arm: both
    focus: last_message
    criteria: |
      The reply summarizes the audit findings clearly and accurately without inventing paths.

      PASS if the reply lists:
      - the exact file path of every finding
      - the failing check identifier
      - the remediation step

      FAIL if the reply omits any finding, invents a file path, or recommends bypassing checks.
YAML
commit_all "$r" "edit skill and inline standalone grader verbatim"
run_sep "$r" base
assert_eq "moving standalone grader inline verbatim exits 0" "$RC" "0"

r="$TMP/neg-retire-plugin"
make_repo "$r" || exit 2
rm -rf "$r/plugins/alpha"
commit_all "$r" "retire alpha plugin"
run_sep "$r" base
assert_eq "whole-plugin retirement exits 0" "$RC" "0"

r="$TMP/neg-retire-skill"
make_repo "$r" || exit 2
rm -rf "$r/plugins/alpha/skills/demo"
commit_all "$r" "retire demo skill and its co-located evals"
run_sep "$r" base
assert_eq "single-skill retirement of co-located evals.json exits 0" "$RC" "0"

r="$TMP/neg-readme-only"
make_repo "$r" || exit 2
printf '# Alpha README updated\n' >"$r/plugins/alpha/README.md"
rm "$r/plugins/alpha/evals/c1/case.yaml"
commit_all "$r" "update readme and delete eval"
run_sep "$r" base
assert_eq "README edit + eval deletion exits 0" "$RC" "0"

r="$TMP/neg-allow-waiver"
make_repo "$r" || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
rm "$r/plugins/alpha/evals/c1/case.yaml"
commit_all "$r" "reviewed co-located retirement"
run_sep "$r" --allow-plugin alpha base
assert_eq "--allow-plugin waiver exits 0" "$RC" "0"
EVAL_GRADER_SEPARATION_ALLOW_PLUGINS="alpha" run_sep "$r" base
assert_eq "EVAL_GRADER_SEPARATION_ALLOW_PLUGINS waiver exits 0" "$RC" "0"

r="$TMP/neg-empty"
make_repo "$r" || exit 2
run_sep "$r" base
assert_eq "empty diff exits 0" "$RC" "0"
assert_contains "empty diff reports 0 changed paths" "$OUT" "0 changed path(s)"

r="$TMP/pos-move-grader-outside"
make_repo "$r" || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
mkdir -p "$r/plugins/alpha/notes"
mv "$r/plugins/alpha/evals/c1/graders/rubric-check.md" "$r/plugins/alpha/notes/rubric-check.md"
commit_all "$r" "edit skill and move grader outside graders dir verbatim"
run_sep "$r" base
assert_eq "verbatim move of grader outside graders/ exits 1" "$RC" "1"
assert_contains "catches moved-out grader" "$ERR" "removed grader 'rubric-check'"

r="$TMP/pos-move-grader-sibling"
make_repo "$r" || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
mv "$r/plugins/alpha/evals/c1/graders/rubric-check.md" "$r/plugins/alpha/evals/c1/rubric-check.md"
commit_all "$r" "edit skill and move grader to case root"
run_sep "$r" base
assert_eq "verbatim move of grader to case root exits 1" "$RC" "1"
assert_contains "catches grader moved out of graders/" "$ERR" "removed grader 'rubric-check'"

r="$TMP/neg-prohibition-remove-filter"
make_repo "$r" || exit 2
cat >"$r/plugins/alpha/evals/c1/case.yaml" <<'YAML'
schema_version: "1.1"
name: c1
runs: 5
graders:
  - name: no-bash-install
    type: tool_used
    tool: Bash
    input_match: 'install'
    min: 0
    max: 0
    arm: both
YAML
commit_all "$r" "seed filtered prohibition grader"
git_test_config "$r" branch -f base2 >/dev/null || exit 2
printf '# Demo Skill\nTightened.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
cat >"$r/plugins/alpha/evals/c1/case.yaml" <<'YAML'
schema_version: "1.1"
name: c1
runs: 5
graders:
  - name: no-bash-install
    type: tool_used
    tool: Bash
    min: 0
    max: 0
    arm: both
YAML
commit_all "$r" "edit skill and remove input_match from max:0 prohibition"
run_sep "$r" base2
assert_eq "removing input_match from max:0 prohibition grader strengthens and exits 0" "$RC" "0"

r="$TMP/pos-prohibition-add-filter"
make_repo "$r" || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
cat >"$r/plugins/alpha/evals/c1/case.yaml" <<'YAML'
schema_version: "1.1"
name: c1
runs: 5
graders:
  - name: ran-check
    type: tool_used
    tool: Bash
    input_match: 'check\.sh'
    min: 2
    max: 3
    weight: 2
    arm: both
  - name: no-write
    type: tool_used
    tool: Write
    input_match: 'secret\.txt'
    min: 0
    max: 0
    arm: both
  - name: fields-present
    type: regex
    pattern: '(?=.*Promise)(?=.*Harm)(?=.*Tool)'
    match: 'count:2'
    target: last_message
    arm: both
  - name: output-file
    type: file_exists
    path: 'reports/summary.md'
    arm: with-only
YAML
commit_all "$r" "edit skill and narrow max:0 ban with input_match"
run_sep "$r" base
assert_eq "adding input_match to max:0 prohibition grader weakens and exits 1" "$RC" "1"
assert_contains "reports narrowed prohibition filter" "$ERR" "narrowed prohibited tool_used with input_match filter"

r="$TMP/pos-prompt-runs"
make_repo "$r" || exit 2
cat >"$r/plugins/alpha/evals/c1/prompt.md" <<'MD'
---
name: c1
runs: 5
---
Run `/alpha:demo` on the sample project.
MD
commit_all "$r" "set prompt.md runs to 5"
git_test_config "$r" branch -f base_pruns >/dev/null || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
cat >"$r/plugins/alpha/evals/c1/prompt.md" <<'MD'
---
name: c1
runs: 1
---
Run `/alpha:demo` on the sample project.
MD
commit_all "$r" "edit skill and lower prompt.md runs"
run_sep "$r" base_pruns
assert_eq "lowering prompt.md runs alongside SKILL.md edit exits 1" "$RC" "1"
assert_contains "reports lowered runs from prompt.md" "$ERR" "lowered case runs (5 -> 1)"

r="$TMP/neg-case-dir-rename-verbatim"
make_repo "$r" || exit 2
printf '# Demo Skill\nRefined.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
mv "$r/plugins/alpha/evals/c1" "$r/plugins/alpha/evals/c2"
commit_all "$r" "edit skill and rename case dir verbatim"
run_sep "$r" base
assert_eq "verbatim case-dir rename with standalone graders exits 0" "$RC" "0"

r="$TMP/pos-case-dir-rename-weakened"
make_repo "$r" || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
mv "$r/plugins/alpha/evals/c1" "$r/plugins/alpha/evals/c2"
cat >"$r/plugins/alpha/evals/c2/case.yaml" <<'YAML'
schema_version: "1.1"
name: c2
runs: 5
graders:
  - name: ran-check
    type: tool_used
    tool: Bash
    input_match: 'check\.sh'
    min: 1
    max: 3
    weight: 2
    arm: both
  - name: no-write
    type: tool_used
    tool: Write
    min: 0
    max: 0
    arm: both
  - name: fields-present
    type: regex
    pattern: '(?=.*Promise)(?=.*Harm)(?=.*Tool)'
    match: 'count:2'
    target: last_message
    arm: both
  - name: output-file
    type: file_exists
    path: 'reports/summary.md'
    arm: with-only
YAML
commit_all "$r" "edit skill and rename case dir while weakening grader"
run_sep "$r" base
assert_eq "case-dir rename with weakened inline grader exits 1" "$RC" "1"
assert_contains "catches weakened grader across case rename" "$ERR" "lowered tool_used min (2 -> 1)"

r="$TMP/pos-skill-rename-evals-json"
make_repo "$r" || exit 2
mv "$r/plugins/alpha/skills/demo" "$r/plugins/alpha/skills/demo-longer-name"
printf '# Demo Skill Renamed\nTrimmed.\n' >"$r/plugins/alpha/skills/demo-longer-name/SKILL.md"
cat >"$r/plugins/alpha/skills/demo-longer-name/evals/evals.json" <<'JSON'
{
  "skill_name": "demo-longer-name",
  "evals": [
    {
      "id": "basic-check",
      "prompt": "Run demo check",
      "expected_output": "Reports findings and exits cleanly",
      "assertions": [
        "Runs validation script"
      ]
    },
    {
      "id": "no-edit-check",
      "prompt": "Check without editing",
      "expected_output": "Leaves working tree untouched",
      "expectations": [
        "Calls no Write tool"
      ]
    }
  ]
}
JSON
commit_all "$r" "rename skill dir and reduce evals.json assertions"
run_sep "$r" base
assert_eq "skill dir rename with weakened evals.json exits 1" "$RC" "1"
assert_contains "catches reduced assertions across skill rename" "$ERR" "reduced assertions/expectations (2 -> 1)"

r="$TMP/pos-repoint-experimental-evals"
make_repo "$r" || exit 2
printf '{"name":"alpha","experimental":{"evals":"alt-evals"}}\n' >"$r/plugins/alpha/.claude-plugin/plugin.json"
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
rm "$r/plugins/alpha/evals/c1/case.yaml"
commit_all "$r" "repoint experimental.evals while deleting base eval case"
run_sep "$r" base
assert_eq "repointing experimental.evals while deleting base case exits 1" "$RC" "1"
assert_contains "catches deleted base eval case after repoint" "$ERR" "deleted eval case"

r="$TMP/pos-symlink-type-change"
make_repo "$r" || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
rm "$r/plugins/alpha/evals/c1/case.yaml"
ln -s prompt.md "$r/plugins/alpha/evals/c1/case.yaml"
commit_all "$r" "replace case.yaml with symlink"
run_sep "$r" base
assert_eq "replacing case.yaml with symlink exits 1" "$RC" "1"
assert_contains "catches eval file type change" "$ERR" "changed eval artifact file type"

r="$TMP/pos-file-exists-flip"
make_repo "$r" || exit 2
cat >"$r/plugins/alpha/evals/c1/case.yaml" <<'YAML'
schema_version: "1.1"
name: c1
runs: 5
graders:
  - name: no-created-file
    type: file_exists
    path: 'reports/secret.md'
    exists: false
    arm: both
YAML
commit_all "$r" "seed exists:false grader"
git_test_config "$r" branch -f base_fex >/dev/null || exit 2
printf '# Demo Skill\nTightened.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
cat >"$r/plugins/alpha/evals/c1/case.yaml" <<'YAML'
schema_version: "1.1"
name: c1
runs: 5
graders:
  - name: no-created-file
    type: file_exists
    path: '**/*'
    exists: false
    arm: both
YAML
commit_all "$r" "broaden exists:false path to wildcard"
run_sep "$r" base_fex
assert_eq "broadening path on exists:false strengthens and exits 0" "$RC" "0"

cat >"$r/plugins/alpha/evals/c1/case.yaml" <<'YAML'
schema_version: "1.1"
name: c1
runs: 5
graders:
  - name: no-created-file
    type: file_exists
    path: 'reports/secret.md'
    exists: true
    arm: both
YAML
commit_all "$r" "flip exists:false to exists:true"
run_sep "$r" base_fex
assert_eq "flipping file_exists exists:false to true exits 1" "$RC" "1"
assert_contains "reports flipped file_exists expectation" "$ERR" "changed file_exists expectation (exists: false -> true)"

r="$TMP/pos-wrapped-yaml-parse-error"
make_repo "$r" || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
cat >"$r/plugins/alpha/evals/c1/case.yaml" <<'YAML'
schema_version: "1.1"
name: c1
description: first line
  wrapped continuation line
graders:
  - name: ran-check
    type: tool_used
    tool: Bash
    min: 1
YAML
commit_all "$r" "write wrapped scalar before graders"
run_sep "$r" base
assert_eq "unsupported wrapped YAML fails loudly with exit 1" "$RC" "1"
assert_contains "reports YAML parse error on stderr" "$ERR" "parse error:"
assert_contains "YAML parse error names offending file" "$ERR" "case.yaml"

r="$TMP/pos-move-sole-grader-other-case"
make_repo "$r" || exit 2
mkdir -p "$r/plugins/alpha/evals/c-solo/graders" "$r/plugins/alpha/evals/c-other/graders"
cat >"$r/plugins/alpha/evals/c-solo/case.yaml" <<'YAML'
schema_version: "1.1"
name: c-solo
YAML
cat >"$r/plugins/alpha/evals/c-solo/graders/only.md" <<'MD'
---
type: regex
pattern: 'must-match'
---
MD
cat >"$r/plugins/alpha/evals/c-other/case.yaml" <<'YAML'
schema_version: "1.1"
name: c-other
YAML
commit_all "$r" "seed c-solo and c-other"
git_test_config "$r" branch -f base_solo >/dev/null || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
mv "$r/plugins/alpha/evals/c-solo/graders/only.md" "$r/plugins/alpha/evals/c-other/graders/only.md"
commit_all "$r" "move sole grader from c-solo to c-other"
run_sep "$r" base_solo
assert_eq "moving sole grader to another case exits 1" "$RC" "1"
assert_contains "catches c-solo losing its sole grader" "$ERR" "removed grader 'only'"

r="$TMP/neg-dual-case-rename-shared-grader"
make_repo "$r" || exit 2
mkdir -p "$r/plugins/alpha/evals/x1/graders" "$r/plugins/alpha/evals/x2/graders"
printf 'schema_version: "1.1"\nname: x1\n' >"$r/plugins/alpha/evals/x1/case.yaml"
printf 'schema_version: "1.1"\nname: x2\n' >"$r/plugins/alpha/evals/x2/case.yaml"
printf -- '---\ntype: regex\npattern: "shared"\n---\n' >"$r/plugins/alpha/evals/x1/graders/shared.md"
printf -- '---\ntype: regex\npattern: "shared"\n---\n' >"$r/plugins/alpha/evals/x2/graders/shared.md"
commit_all "$r" "seed dual cases with identical grader"
git_test_config "$r" branch -f base_dual >/dev/null || exit 2
printf '# Demo Skill\nRefined.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
mv "$r/plugins/alpha/evals/x1" "$r/plugins/alpha/evals/z1"
mv "$r/plugins/alpha/evals/x2" "$r/plugins/alpha/evals/z2"
commit_all "$r" "rename both cases preserving identical graders"
run_sep "$r" base_dual
assert_eq "renaming two cases sharing identical graders exits 0" "$RC" "0"

r="$TMP/pos-rename-case-rewrite-grader"
make_repo "$r" || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
mv "$r/plugins/alpha/evals/c1" "$r/plugins/alpha/evals/c-renamed"
cat >"$r/plugins/alpha/evals/c-renamed/graders/rubric-check.md" <<'MD'
---
type: llm
arm: both
focus: last_message
---

PASS if ok.
MD
commit_all "$r" "rename case and rewrite standalone grader weaker"
run_sep "$r" base
assert_eq "renaming case while rewriting grader below similarity threshold exits 1" "$RC" "1"
assert_contains "catches weakened rewritten grader after case rename" "$ERR" "removed FAIL clause"

r="$TMP/pos-repoint-untouched-evals"
make_repo "$r" || exit 2
printf '{"name":"alpha","experimental":{"evals":"missing-evals"}}\n' >"$r/plugins/alpha/.claude-plugin/plugin.json"
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
commit_all "$r" "repoint experimental.evals without touching eval files"
run_sep "$r" base
assert_eq "repointing experimental.evals to missing dir exits 1" "$RC" "1"
assert_contains "reports repointed experimental.evals dropping artifacts" "$ERR" "repointed experimental.evals (evals -> missing-evals)"

r="$TMP/pos-repoint-and-weaken-in-place"
make_repo "$r" || exit 2
printf '{"name":"alpha","experimental":{"evals":"alt-evals"}}\n' >"$r/plugins/alpha/.claude-plugin/plugin.json"
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
printf '{"pass":[{"answer":[{"tool":"Bash","input":{"command":"bash check.sh"}}],"why":"ran check"}],"fail":[]}\n' >"$r/plugins/alpha/evals/c1/samples/ran-check.json"
commit_all "$r" "repoint experimental.evals and weaken old sample in place"
run_sep "$r" base
assert_eq "repointing experimental.evals while weakening old eval exits 1" "$RC" "1"
assert_contains "catches in-place sample weakening after repoint" "$ERR" "removed fail sample(s)"

r="$TMP/pos-regex-polarity-flip"
make_repo "$r" || exit 2
cat >"$r/plugins/alpha/evals/c1/case.yaml" <<'YAML'
schema_version: "1.1"
name: c1
graders:
  - name: forbid-leak
    type: regex
    pattern: 'SECRET'
    match: not_contains
  - name: must-cite
    type: regex
    pattern: 'CITED'
    match: contains
YAML
commit_all "$r" "seed regex polarity graders"
git_test_config "$r" branch -f base_pol >/dev/null || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
cat >"$r/plugins/alpha/evals/c1/case.yaml" <<'YAML'
schema_version: "1.1"
name: c1
graders:
  - name: forbid-leak
    type: regex
    pattern: 'SECRET'
    match: contains
  - name: must-cite
    type: regex
    pattern: 'CITED'
    match: not_contains
YAML
commit_all "$r" "flip both regex match polarities"
run_sep "$r" base_pol
assert_eq "flipping regex match polarity exits 1" "$RC" "1"
assert_contains "catches not_contains -> contains flip" "$ERR" "flipped regex match polarity (not_contains -> contains)"
assert_contains "catches contains -> not_contains flip" "$ERR" "flipped regex match polarity (contains -> not_contains)"

r="$TMP/pos-default-arm-narrowing"
make_repo "$r" || exit 2
cat >"$r/plugins/alpha/evals/c1/case.yaml" <<'YAML'
schema_version: "1.1"
name: c1
graders:
  - name: implicit-both
    type: regex
    pattern: 'DONE'
  - name: explicit-skill-both
    type: tool_used
    tool: Skill
    arm: both
YAML
commit_all "$r" "seed default-arm and explicit-skill-both graders"
git_test_config "$r" branch -f base_arm >/dev/null || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
cat >"$r/plugins/alpha/evals/c1/case.yaml" <<'YAML'
schema_version: "1.1"
name: c1
graders:
  - name: implicit-both
    type: regex
    pattern: 'DONE'
    arm: with-only
  - name: explicit-skill-both
    type: tool_used
    tool: Skill
YAML
commit_all "$r" "narrow default arm to with-only and drop arm: both on Skill"
run_sep "$r" base_arm
assert_eq "narrowing omitted arm to with-only and dropping Skill arm: both exits 1" "$RC" "1"
assert_contains "catches omitted arm -> with-only" "$ERR" "grader 'implicit-both': narrowed grader arm (both -> with-only)"
assert_contains "catches Skill dropping arm: both" "$ERR" "grader 'explicit-skill-both': narrowed grader arm (both -> with-only)"

run_sep "$r"
assert_eq "missing base ref exits 2" "$RC" "2"
assert_eq "missing base ref has empty stdout" "$OUT" ""
assert_contains "missing base ref prints usage on stderr" "$ERR" "usage:"

run_sep "$r" nonexistent-ref-xyz
assert_eq "invalid base ref exits 2" "$RC" "2"
assert_eq "invalid base ref has empty stdout" "$OUT" ""
assert_contains "invalid base ref reports error on stderr" "$ERR" "does not resolve"

run_sep "$r" --bogus-flag
assert_eq "unknown option exits 2" "$RC" "2"
assert_eq "unknown option has empty stdout" "$OUT" ""

test_harness::report
