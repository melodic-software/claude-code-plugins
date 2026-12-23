#!/usr/bin/env bash
# test-scope: scripts/check-eval-grader-separation.sh scripts/check-eval-grader-separation.py scripts/eval_grader_weakening.py scripts/eval_grader_yaml.py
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

test_harness::report
