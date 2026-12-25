#!/usr/bin/env bash

# test-scope: plugins/guardrails/hooks/hooks.json plugins/guardrails/.claude-plugin/plugin.json
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GUARD_UNDER_TEST="$HOOK_DIR/block-pr-poller.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
unset CLAUDE_PLUGIN_OPTION_BLOCK_PR_POLLER_ENABLED

bg() {
  jq -cn --arg c "$1" '{tool_name:"Bash",tool_input:{command:$c,run_in_background:true}}'
}
deny_watch_in() {
  local reason="$1" label="$2" command="$3" source via
  local -a input
  for source in "Bash background" Bash Monitor; do
    input=(--tool "$source" --command "$command")
    [[ "$source" != "Bash background" ]] || input=(--payload "$(bg "$command")")
    for via in direct dispatched; do
      guard_invoke --via "$via" "${input[@]}"
      assert_exit "$label ($source, $via)" 2 "$GUARD_RC"
      assert_contains "$label ($source, $via): reason" "$GUARD_ERR" "$reason"
    done
  done
}
deny_checks_watch() { deny_watch_in 'BLOCKED: this `gh pr checks --watch` can read the checks more often than every 10 seconds' "$@"; }
deny_run_watch() { deny_watch_in 'BLOCKED: `gh run watch` reads the run every 3 seconds unless `-i` (`--interval`) says otherwise' "$@"; }
allow_watch() {
  expect_both "$1 (background Bash)" 0 --payload "$(bg "$2")"
  expect_both "$1 (Monitor)" 0 --tool Monitor --command "$2"
  expect_both "$1 (foreground Bash)" 0 --command "$2"
}

deny_checks_watch "gh pr checks --watch=true" 'gh pr checks 7 --watch=true -i 5'
deny_checks_watch "gh pr checks --watch after a push" 'git push && gh pr checks --watch --fail-fast -i5'
deny_checks_watch "gh pr checks --watch by path with an env prefix" 'GH_PAGER= /usr/bin/gh pr checks --watch -i=5'
deny_checks_watch "gh pr checks --watch where a later -i lowers it" 'gh pr checks 7 --watch -i 120 -i 5'
deny_checks_watch "gh pr checks --watch with -R before the subcommand" 'gh -R o/r pr checks 7 --watch -i 5'
deny_checks_watch "gh pr checks --watch with -R between pr and checks" 'gh pr -R o/r checks 7 --watch -i 5'
deny_checks_watch "gh pr checks --watch with --repo= before the subcommand" 'gh --repo=o/r pr checks 7 --watch -i 5'
allow_watch "gh pr checks --watch with a long interval" 'gh pr checks 7 -R o/r --watch -i 300'
allow_watch "gh pr checks --watch=false" 'gh pr checks 7 --watch=false -i 5'
allow_watch "gh pr checks without --watch" 'gh pr checks 7 --json name,bucket'
allow_watch "gh pr checks --watch inside a commit message" 'git commit -m "docs: never run gh pr checks --watch -i 5"'
allow_watch "gh pr checks --watch printed by echo" 'echo gh pr checks --watch -i 5'
allow_watch "gh pr checks --help" 'gh pr checks --watch -i 5 --help'

deny_run_watch "gh run watch at the default interval" 'gh run watch 123 --exit-status'
deny_run_watch "gh run watch with no run id" 'gh run watch'
deny_run_watch "gh run watch --interval= below the floor" 'gh run watch 123 --interval=19'
deny_run_watch "gh run watch -i from a variable" 'gh run watch 123 -i "$N"'
deny_run_watch "gh run watch where a later -i lowers it" 'gh run watch 123 -i 120 -i 5'
deny_run_watch "gh run watch with -R before the subcommand" 'gh -R o/r run watch 123'
deny_run_watch "gh run watch with --repo between run and watch" 'gh run --repo o/r watch 123 -i 10'
deny_run_watch "gh run watch with -Ro/r before the subcommand" 'gh -Ro/r run watch 123'
deny_run_watch "gh run watch with --help after --" 'gh run watch 123 -- --help'
allow_watch "gh run watch --interval 120" 'gh run watch 123 --interval 120 --compact'
allow_watch "gh run watch --interval=20" 'gh run watch 123 --interval=20'
allow_watch "gh run watch -i20" 'gh run watch 123 -i20 -R o/r'
allow_watch "gh run watch -i=600" 'gh run watch 123 -i=600'
allow_watch "gh run watch with -R before the subcommand and -i 20" 'gh -R o/r run watch 123 -i 20'
allow_watch "gh run watch named in a quoted search" 'git grep -n "gh run watch" -- docs'
allow_watch "gh run watch --help" 'gh run watch --help'
allow_watch "gh run watch -h" 'gh run watch -h'

expect_both "gh run watch from the PowerShell tool" 0 --tool PowerShell --command 'gh run watch 7'
expect_both "kill switch off: gh run watch allowed" 0 --payload "$(bg 'gh run watch 7')" \
  -- CLAUDE_PLUGIN_OPTION_BLOCK_PR_POLLER_ENABLED=false

for matcher in 'Bash|PowerShell' 'Monitor'; do
  row=$(jq -r --arg m "$matcher" '.hooks.PreToolUse[] | select(.matcher == $m) | .hooks[] | ([.command // ""] + (.args // [])) | map(tostring) | join(" ")' "$HOOK_DIR/hooks.json")
  assert_contains "hooks.json runs the guard on the $matcher row" "$row" " block-pr-poller.sh"
done
assert_eq "the Bash|PowerShell row blocks when the hook fails" "block" \
  "$(jq -r '.hooks.PreToolUse[] | select(.matcher == "Bash|PowerShell") | .hooks[].onFailure' "$HOOK_DIR/hooks.json")"
assert_eq "plugin.json declares the kill switch, default on" "true" \
  "$(jq -r '.userConfig.block_pr_poller_enabled.default' "$HOOK_DIR/../.claude-plugin/plugin.json")"

report
