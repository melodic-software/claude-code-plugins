#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_SESSION_END_RELEASE_CLAIMS_ENABLED:-true}" == "true" ]] || exit 0
HOOK_DIR="${BASH_SOURCE[0]%/*}"
[[ "$HOOK_DIR" == "${BASH_SOURCE[0]}" ]] && HOOK_DIR=.
SCRIPTS="$HOOK_DIR/../scripts"

# shellcheck source=hook-utils.sh
source "$HOOK_DIR/hook-utils.sh"
# shellcheck source=../scripts/lib/worktree-facts.sh
source "$SCRIPTS/lib/worktree-facts.sh"
hook::buffer_stdin_to INPUT || exit 0
hook::require jq "SessionEnd" "source-control" "$INPUT"

SESSION=$(printf '%s' "$INPUT" | jq -r '.session_id // empty' 2>/dev/null)
SESSION="${SESSION//$'\r'/}"
HOOK_CWD=$(printf '%s' "$INPUT" | jq -r '.cwd // empty' 2>/dev/null)
HOOK_CWD="${HOOK_CWD//$'\r'/}"
[[ "$SESSION" =~ ^[A-Za-z0-9._:-]{1,128}$ ]] || exit 0

is_absolute() { [[ "$1" == /* || "$1" =~ ^[A-Za-z]:/ ]]; }

declare -A COMMONS=()
if [[ -n "$HOOK_CWD" ]] && common=$(git -C "$HOOK_CWD" rev-parse --path-format=absolute --git-common-dir 2>/dev/null); then
  COMMONS["$common"]=1
fi
ROOTS=()
while IFS= read -r root; do
  ROOTS+=("${root%$'\r'}")
done < <(bash "$SCRIPTS/worktree-root-resolve.sh" --all 2>/dev/null)
option_root="${CLAUDE_PLUGIN_OPTION_WORKTREE_ROOT:-}"
# shellcheck disable=SC2016  # the unexpanded placeholder is matched literally
[[ "$option_root" == *'${user_config'* ]] && option_root=""
# shellcheck disable=SC2088  # a literal leading tilde in the option value is what is matched
[[ "$option_root" == "~/"* && -n "${HOME:-}" ]] && option_root="$HOME/${option_root#\~/}"
[[ -n "$option_root" ]] && ROOTS+=("$option_root")
data_root="${CLAUDE_PLUGIN_DATA:-}"
# shellcheck disable=SC2016
[[ "$data_root" == *'${CLAUDE_PLUGIN_DATA'* ]] && data_root=""
[[ -n "$data_root" ]] && ROOTS+=("$data_root/worktrees")

for root in ${ROOTS[@]+"${ROOTS[@]}"}; do
  for gitfile in "$root"/*/.git; do
    [[ -f "$gitfile" ]] || continue
    IFS= read -r line <"$gitfile" || continue
    admin="${line#gitdir: }"
    admin="${admin%$'\r'}"
    common="${admin%/worktrees/*}"
    [[ "$common" != "$admin" ]] && is_absolute "$common" && COMMONS["$common"]=1
  done
done

for common in "${!COMMONS[@]}"; do
  for locked in "$common"/worktrees/*/locked; do
    [[ -f "$locked" ]] || continue
    reason="$(<"$locked")"
    worktree_reason_is_ours "$reason" "$SESSION" || continue
    IFS= read -r wt <"${locked%/locked}/gitdir" || continue
    wt="${wt%$'\r'}"
    wt="${wt%/.git}"
    bash "$SCRIPTS/worktree-claim.sh" release "$wt" --repo-dir "$common" --session-id "$SESSION" >/dev/null 2>&1 ||
      printf 'source-control: could not release session %s claim on %s\n' "$SESSION" "$wt" >&2
  done
done

exit 0
