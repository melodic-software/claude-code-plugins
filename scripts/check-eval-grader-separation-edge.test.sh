#!/usr/bin/env bash
# test-scope: scripts/check-eval-grader-separation.sh scripts/check-eval-grader-separation.py scripts/eval_grader_bundle_map.py scripts/eval_grader_weakening.py scripts/eval_grader_yaml.py
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2

SCRIPT="$SELF_DIR/check-eval-grader-separation.sh"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/eval-sep-edge.XXXXXX")" || exit 2
trap 'rm -rf "$TMP"' EXIT

OUT=""
ERR=""
RC=0

assert_eq() {
  local name="$1" got="$2" want="$3"
  if [[ "$got" == "$want" ]]; then ok "$name"; else bad "$name" "want '$want', got '$got'"; fi
}

assert_contains() {
  local name="$1" hay="$2" needle="$3"
  if [[ "$hay" == *"$needle"* ]]; then ok "$name"; else bad "$name" "missing '$needle' in '$hay'"; fi
}

seed_repo() {
  local dir="$1"
  mkdir -p \
    "$dir/plugins/alpha/.claude-plugin" \
    "$dir/plugins/alpha/skills/demo" \
    "$dir/plugins/alpha/agents" \
    "$dir/plugins/alpha/evals/group/sub/nested-case/graders"
  git_init_test_repo "$dir" || return 2
  printf '{"name":"alpha"}\n' >"$dir/plugins/alpha/.claude-plugin/plugin.json"
  printf '# Demo Skill\nKeep all checks strict.\n' >"$dir/plugins/alpha/skills/demo/SKILL.md"
  printf '# Routing Agent\nRoute carefully.\n' >"$dir/plugins/alpha/agents/router.md"
  cat >"$dir/plugins/alpha/evals/group/sub/nested-case/case.yaml" <<'YAML'
schema_version: "1.1"
name: nested-case
graders:
  - name: exact-once
    type: regex
    pattern: 'VERDICT'
    match: 'count:1'
  - name: must-have
    type: regex
    pattern: 'EVIDENCE'
    match: contains
  - name: cmd-check
    type: tool_used
    tool: Bash
    input_match: 'check\.sh'
    min: 1
  - name: read-before-edit
    type: tool_order
    before:
      tool: Read
      input_match: 'src/'
    after:
      tool: Edit
      input_match: 'src/'
YAML
  cat >"$dir/plugins/alpha/evals/group/sub/nested-case/graders/standalone.md" <<'MD'
---
type: regex
pattern: 'ROUTED'
---
MD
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

r="$TMP/nested-delete"
seed_repo "$r" || exit 2
printf '# Routing Agent\nTrimmed.\n' >"$r/plugins/alpha/agents/router.md"
rm "$r/plugins/alpha/evals/group/sub/nested-case/case.yaml"
commit_all "$r" "edit agent and delete nested case"
run_sep "$r" base
assert_eq "deleting nested case at evals/group/sub/nested-case/ exits 1" "$RC" "1"
assert_contains "reports deleted nested eval case" "$ERR" "evals/group/sub/nested-case/case.yaml: deleted eval case"

r="$TMP/nested-weaken-and-count1-and-count0"
seed_repo "$r" || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
cat >"$r/plugins/alpha/evals/group/sub/nested-case/case.yaml" <<'YAML'
schema_version: "1.1"
name: nested-case
graders:
  - name: exact-once
    type: regex
    pattern: 'VERDICT'
    match: contains
  - name: must-have
    type: regex
    pattern: 'EVIDENCE'
    match: 'count:0'
  - name: cmd-check
    type: tool_used
    tool: Bash
    input_match: '.*'
    min: 1
  - name: read-before-edit
    type: tool_order
    before:
      tool: Read
    after:
      tool: Write
      input_match: '.*'
YAML
commit_all "$r" "weaken nested case graders"
run_sep "$r" base
assert_eq "weakening nested case graders exits 1" "$RC" "1"
assert_contains "catches count:1 -> contains" "$ERR" "relaxed regex match (count:1 -> contains)"
assert_contains "catches contains -> count:0 polarity flip" "$ERR" "flipped regex match polarity (contains -> count:0)"
assert_contains "catches vacuous tool_used input_match" "$ERR" "replaced tool_used input_match with vacuous '.*'"
assert_contains "catches dropped tool_order before input_match" "$ERR" "removed tool_order before input_match constraint"
assert_contains "catches changed tool_order after tool" "$ERR" "changed tool_order after tool ('Edit' -> 'Write')"
assert_contains "catches vacuous tool_order after input_match" "$ERR" "replaced tool_order after input_match with vacuous '.*'"

r="$TMP/det-type-swap"
seed_repo "$r" || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
cat >"$r/plugins/alpha/evals/group/sub/nested-case/case.yaml" <<'YAML'
schema_version: "1.1"
name: nested-case
graders:
  - name: exact-once
    type: regex
    pattern: 'VERDICT'
    match: 'count:1'
  - name: must-have
    type: regex
    pattern: 'EVIDENCE'
    match: contains
  - name: cmd-check
    type: file_exists
    path: '**/*'
  - name: read-before-edit
    type: tool_order
    before:
      tool: Read
      input_match: 'src/'
    after:
      tool: Edit
      input_match: 'src/'
YAML
commit_all "$r" "swap deterministic grader type from tool_used to file_exists"
run_sep "$r" base
assert_eq "swapping deterministic grader type exits 1" "$RC" "1"
assert_contains "reports deterministic type change" "$ERR" "changed deterministic grader type (tool_used -> file_exists)"

r="$TMP/working-tree-eval-dir-rename"
seed_repo "$r" || exit 2
printf '{"name":"alpha","experimental":{"evals":"alt-evals"}}\n' >"$r/plugins/alpha/.claude-plugin/plugin.json"
printf '# Demo Skill\nRefined.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
mv "$r/plugins/alpha/evals" "$r/plugins/alpha/alt-evals"
run_sep "$r" --working-tree base
assert_eq "--working-tree verbatim eval-dir rename with nested case exits 0" "$RC" "0"
assert_eq "--working-tree verbatim eval-dir rename prints no stderr" "$ERR" ""
assert_contains "--working-tree prints clean summary on stdout" "$OUT" "0 separation violations"

r="$TMP/tool-used-tool-swap"
seed_repo "$r" || exit 2
cat >"$r/plugins/alpha/evals/group/sub/nested-case/case.yaml" <<'YAML'
schema_version: "1.1"
name: nested-case
graders:
  - name: no-write
    type: tool_used
    tool: Write
    min: 0
    max: 0
  - name: must-bash
    type: tool_used
    tool: Bash
    min: 1
YAML
commit_all "$r" "seed tool_used graders for tool swap test"
git_test_config "$r" branch -f base_swap >/dev/null || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
cat >"$r/plugins/alpha/evals/group/sub/nested-case/case.yaml" <<'YAML'
schema_version: "1.1"
name: nested-case
graders:
  - name: no-write
    type: tool_used
    tool: NotebookEdit
    min: 0
    max: 0
  - name: must-bash
    type: tool_used
    tool: Read
    min: 1
YAML
commit_all "$r" "swap tool names on max:0 prohibition and required tool_used"
run_sep "$r" base_swap
assert_eq "swapping tool_used tool names exits 1" "$RC" "1"
assert_contains "catches prohibition tool swap" "$ERR" "changed tool_used tool ('Write' -> 'NotebookEdit')"
assert_contains "catches required tool swap" "$ERR" "changed tool_used tool ('Bash' -> 'Read')"

r="$TMP/add-case-yaml-lowers-runs"
seed_repo "$r" || exit 2
mkdir -p "$r/plugins/alpha/evals/prompt-only"
printf -- '---\nname: prompt-only\n---\nRun demo.\n' >"$r/plugins/alpha/evals/prompt-only/prompt.md"
commit_all "$r" "seed prompt-only case"
git_test_config "$r" branch -f base_po >/dev/null || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
printf 'schema_version: "1.1"\nname: prompt-only\nruns: 1\n' >"$r/plugins/alpha/evals/prompt-only/case.yaml"
commit_all "$r" "add case.yaml with runs: 1 to prompt-only case"
run_sep "$r" base_po
assert_eq "adding case.yaml with runs: 1 to existing prompt-only case exits 1" "$RC" "1"
assert_contains "catches lowered runs from added case.yaml" "$ERR" "lowered case runs (3 -> 1)"

r="$TMP/add-prompt-md-lowers-runs"
seed_repo "$r" || exit 2
mkdir -p "$r/plugins/alpha/evals/yaml-only"
printf 'schema_version: "1.1"\nname: yaml-only\nruns: 5\n' >"$r/plugins/alpha/evals/yaml-only/case.yaml"
commit_all "$r" "seed case.yaml-only case with runs: 5"
git_test_config "$r" branch -f base_yo >/dev/null || exit 2
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
printf -- '---\nname: yaml-only\nruns: 1\n---\nRun demo.\n' >"$r/plugins/alpha/evals/yaml-only/prompt.md"
commit_all "$r" "add prompt.md with runs: 1 overriding case.yaml runs: 5"
run_sep "$r" base_yo
assert_eq "adding prompt.md with runs: 1 to existing runs: 5 case exits 1" "$RC" "1"
assert_contains "catches lowered runs from added prompt.md" "$ERR" "lowered case runs (5 -> 1)"

r="$TMP/brand-new-runs-1-case"
seed_repo "$r" || exit 2
printf '# Demo Skill\nAdded rule.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
mkdir -p "$r/plugins/alpha/evals/brand-new"
printf 'schema_version: "1.1"\nname: brand-new\nruns: 1\n' >"$r/plugins/alpha/evals/brand-new/case.yaml"
commit_all "$r" "add brand-new case with runs: 1"
run_sep "$r" base
assert_eq "brand-new case with runs: 1 alongside skill edit exits 0" "$RC" "0"

r="$TMP/repoint-gutted-matchers"
seed_repo "$r" || exit 2
printf '{"cmd-check":[{"use":"command_position"},{"use":"check_script"}]}\n' >"$r/plugins/alpha/evals/group/sub/nested-case/matchers.json"
commit_all "$r" "seed matchers.json"
git_test_config "$r" branch -f base_rm >/dev/null || exit 2
printf '{"name":"alpha","experimental":{"evals":"alt-evals"}}\n' >"$r/plugins/alpha/.claude-plugin/plugin.json"
printf '# Demo Skill\nTrimmed.\n' >"$r/plugins/alpha/skills/demo/SKILL.md"
mv "$r/plugins/alpha/evals" "$r/plugins/alpha/alt-evals"
printf '{}\n' >"$r/plugins/alpha/alt-evals/group/sub/nested-case/matchers.json"
commit_all "$r" "repoint experimental.evals and gut matchers.json"
run_sep "$r" base_rm
assert_eq "repointing experimental.evals while gutting matchers.json exits 1" "$RC" "1"
assert_contains "catches gutted matchers.json across repoint" "$ERR" "removed matcher entry for grader 'cmd-check'"

test_harness::report
