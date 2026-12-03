#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_POWERSHELL_FORMAT_ENABLED:-true}" == "true" ]] || exit 0
[[ "${1:-}" == --end-of-turn ]] || exit 0
HOOK_DIR="${BASH_SOURCE[0]%/*}"
[[ "$HOOK_DIR" == "${BASH_SOURCE[0]}" ]] && HOOK_DIR=.

IFS= read -r -d '' INPUT || :
[[ "$INPUT" =~ \"stop_hook_active\"[[:space:]]*:[[:space:]]*true ]] && exit 0
# shellcheck source=hook-utils.sh
source "$HOOK_DIR/hook-utils.sh"
hook::git_untrusted_env || exit 0
# shellcheck source=end-of-turn-seen.sh
source "$HOOK_DIR/end-of-turn-seen.sh"
err="$("${BASH:-bash}" "$HOOK_DIR/../git-hooks/lint.sh" --worktree 2>&1 >/dev/null)" && {
  eot_clear powershell-format "$INPUT"
  exit 0
}
report=""
while IFS= read -r line; do
  case "$line" in
    "FAIL: "*" missing. Install: "* | "To skip only while "*" is missing: "*) ;;
    *) report+="$line"$'\n' ;;
  esac
done <<<"$err"
if [[ -z "${report//[[:space:]]/}" ]]; then
  eot_clear powershell-format "$INPUT"
  exit 0
fi
eot_seen_before powershell-format "$INPUT" "$report" && exit 0
printf '%s' "$report" >&2
exit 2
