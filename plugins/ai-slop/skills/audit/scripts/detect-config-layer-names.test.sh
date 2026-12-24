#!/usr/bin/env bash
# test-scope: plugins/ai-slop/skills/audit/scripts/detect.sh plugins/ai-slop/skills/audit/scripts/lib/*
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DETECT="$SCRIPT_DIR/detect.sh"
TEST_TMPDIR="$(mktemp -d)" || {
  echo "mktemp failed" >&2
  exit 2
}
trap 'rm -rf "$TEST_TMPDIR"' EXIT
export HOME="$TEST_TMPDIR/home"

# shellcheck source=lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"

LAYREPO="$TEST_TMPDIR/yaml-layer-names-repo"
mkdir -p "$HOME" "$LAYREPO/docs/conventions"
git init -q "$LAYREPO" >/dev/null 2>&1
LAYTEAM="$LAYREPO/docs/conventions/ai-slop.yaml"
LAYLOCAL="$LAYREPO/docs/conventions/ai-slop.local.yaml"
printf '%s\n' 'vocab_add: ["zyx"]' 'em_dash_allowed_paths: ["a/**"]' 'thresholds:' '  ai_vocabulary: lots' >"$LAYTEAM"
printf '%s\n' 'vocab_remove: ["delve"]' 'rule_allowed_paths:' '  rule-em-dash: ["b/**"]' >"$LAYLOCAL"
out="$(CLAUDE_PROJECT_DIR="$LAYREPO" bash "$DETECT" --show-config 2>&1)"
assert_contains "yaml: vocab_add and vocab_remove each name their layer" "$out" " zyx [layer: add $LAYTEAM, remove $LAYLOCAL]"
assert_contains "yaml: em_dash_allowed_paths names its layer" "$out" "em_dash_allowed_paths=a/** [layer: $LAYTEAM]"
assert_contains "yaml: an em dash allowlist from both keys names both layers" "$out" "rule_allowed_paths[rule-em-dash]=b/** a/** [layer: $LAYLOCAL, $LAYTEAM]"
assert_contains "yaml: a threshold that is not a number shows the default the scan uses" "$out" "threshold_ai_vocabulary=3.0 (rule rule-ai-vocabulary) [layer: default]"
assert_contains "yaml: a list no layer sets names the default layer" "$out" "disabled_rules= [layer: default]"

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
[[ "$FAILED" -eq 0 ]]
