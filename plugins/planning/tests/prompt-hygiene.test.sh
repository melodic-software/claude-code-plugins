#!/usr/bin/env bash
# test-scope: plugins/planning/skills/*/SKILL.md plugins/planning/skills/interview/context/*.md
# test-scope: plugins/planning/agents/plan-reviewer.md plugins/planning/reference/config.md
# test-scope: plugins/planning/reference/setup-apply.md plugins/planning/evals/plan-branch-check-*/**
# shellcheck disable=SC2016  # single quotes are deliberate throughout
set -uo pipefail

PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SETUP="$PLUGIN_DIR/skills/setup/SKILL.md"
PLAN="$PLUGIN_DIR/skills/plan/SKILL.md"
DA="$PLUGIN_DIR/skills/devils-advocate/SKILL.md"

# shellcheck source=../lib/test-ok-fail.sh
source "$PLUGIN_DIR/lib/test-ok-fail.sh"

check() {
  local label="$1"
  shift
  if "$@"; then ok "$label"; else fail "$label"; fi
}
absent() { ! grep -qE -- "$1" "${@:2}"; }

check 'setup does-not-do list names the convention-home root .gitignore line as the exception' \
  grep -qF 'Edit the consumer'"'"'s root `.gitignore`, except the one personal-override line' "$SETUP"
check 'setup no longer calls the standards-root ignore file the single setup-owned one' \
  absent 'single setup-owned ignore file' "$SETUP"

check 'plan branch check does not hardcode main or master' \
  absent '^\| `main` or `master` \|' "$PLAN"
check 'plan branch check does not stop on the default branch' \
  absent 'Cannot implement on the default branch' "$PLAN"
check 'plan gathers the repository default branch' \
  grep -qF 'git symbolic-ref --short refs/remotes/origin/HEAD' "$PLAN"
check 'plan branch check reads the consumer branch convention' \
  grep -qF 'consumer'"'"'s branch convention' "$PLAN"
check 'plan evals carry a feature/ convention branch case' \
  grep -qF 'no-feat-prefix' <(ls "$PLUGIN_DIR/evals/plan-branch-check-follows-feature-convention/graders")

# shellcheck disable=SC2046  # word-split file list is intended
check 'no Stumble: history note in a planning SKILL.md' \
  absent 'Stumble:' $(ls "$PLUGIN_DIR"/skills/*/SKILL.md)
check 'no owner-decision Q-id or date in wayfind SKILL.md or reference/config.md' \
  absent '[Oo]wner decision|\(Q[0-9]{3}\)|Q[0-9]{3} \(20' "$PLUGIN_DIR/skills/wayfind/SKILL.md" "$PLUGIN_DIR/reference/config.md"

check 'plan-reviewer does not instruct reasoning length' \
  absent '[Kk]eep reasoning' "$PLUGIN_DIR/agents/plan-reviewer.md"

pressure='(STOP|ONLY|NOT|NEVER|ALWAYS|MUST|REVISE|ANY|EVERY|ALL|AND|OR|ONE|OTHER|SKIPS|RESOLVES|HALTS?|STATED?|OUTCOME|RELEVANCE|IS|TREE|BLOCK|OPEN)'
hits="$(grep -nwE "$pressure" "$PLUGIN_DIR/skills/interview/SKILL.md" "$PLUGIN_DIR"/skills/interview/context/*.md)"
check 'interview all-caps words are only literal values' test -z "$hits"
[[ -z "$hits" ]] || printf '%s\n' "$hits" | cut -c1-160 >&2

check 'devils-advocate labels both example tables illustrative' \
  test "$(grep -c '^Illustrative rows' "$DA")" -eq 2
check 'devils-advocate example rows span more than hooks' \
  absent '`transcript_path`' "$DA"

echo "PASS=$PASS FAIL=$FAIL"
[[ "$FAIL" -eq 0 ]]
