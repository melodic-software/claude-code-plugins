#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/block-dangerous-git.sh plugins/guardrails/core/dangerous-git-rules.mjs plugins/guardrails/.claude-plugin/plugin.json
set -uo pipefail
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOP=$(git -C "$HOOK_DIR" rev-parse --show-toplevel)
TOP="${TOP//$'\r'/}"
mkdir -p "$TOP/.work"
TEST_TMPDIR="$(mktemp -d "$TOP/.work/bdg-reset-soft-test.XXXXXX")" || exit 2
SCRATCH_TMPDIR="$(mktemp -d "${TMPDIR:-/var/tmp}/bdg-reset-soft-scratch.XXXXXX")" || exit 2
trap 'rm -rf -- "${TEST_TMPDIR:?}" "${SCRATCH_TMPDIR:?}"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free

GUARD_UNDER_TEST="$HOOK_DIR/block-dangerous-git.sh"
REPO="$TEST_TMPDIR/repo"
SCRATCH_REPO="$SCRATCH_TMPDIR/scratch"
HOME_DIR="$TEST_TMPDIR/home"
mkdir -p "$HOME_DIR"
git init -q "$REPO" || bad "fixture: could not create repo"
git init -q "$SCRATCH_REPO" || bad "fixture: could not create scratch repo"

run_case() {
  local label="$1" cmd="$2" want="$3" cwd="${4:-$REPO}"
  shift $(($# < 4 ? $# : 4))
  expect_both "$label" "$want" --command "$cmd" --cwd "$cwd" --chdir "$cwd" -- HOME="$HOME_DIR" "$@"
}

run_case "git reset --soft HEAD~1 (allowed)" "git reset --soft HEAD~1" 0
run_case "git reset --soft HEAD (allowed)" "git reset --soft HEAD" 0
run_case "git reset --soft origin/main (allowed)" "git reset --soft origin/main" 0
run_case "git reset --so origin/main (abbreviated soft, allowed)" "git reset --so origin/main" 0
run_case "git reset --s origin/main (1-char abbreviated soft, allowed)" "git reset --s origin/main" 0
run_case "git reset --soft refs/remotes/origin/main (allowed)" "git reset --soft refs/remotes/origin/main" 0
run_case "git reset --soft remotes/origin/main (allowed)" "git reset --soft remotes/origin/main" 0
run_case "git reset --soft upstream/main (allowed)" "git reset --soft upstream/main" 0
run_case "git reset --soft @{u} (allowed)" "git reset --soft @{u}" 0
run_case "git reset --soft @{upstream} (allowed)" "git reset --soft @{upstream}" 0
run_case "git reset --soft origin/main~2 (allowed)" "git reset --soft origin/main~2" 0
run_case "git reset --soft -- origin/main (pathspec after --, allowed)" "git reset --soft -- origin/main" 0
run_case "git reset --soft origin/main with allow token (allowed)" "git reset --soft origin/main" 0 "$REPO" \
  "CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=reset-soft-remote"
run_case "temp scratch repo: git reset --soft origin/main (allowed)" "git reset --soft origin/main" 0 "$SCRATCH_REPO" \
  "TMPDIR=$SCRATCH_TMPDIR"

if ! echo new >"$REPO/new" || ! git -C "$REPO" add new; then bad "fixture: could not stage a file"; fi
run_case "git reset --hard origin/main with a staged file (blocked)" "git reset --hard origin/main" 2
run_case "git reset --soft origin/main, then --hard (blocked)" "git reset --soft origin/main && git reset --hard" 2

report
