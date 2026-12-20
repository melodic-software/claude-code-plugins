#!/bin/sh
# Run with sh, never bash by name: on Windows that can be System32's WSL launcher.
# shellcheck shell=sh
event=$1 job=$2 script=$3
shift 3
should_skip() {
  [ "${CHECKS_NO_BYPASS:-0}" != 1 ] || return 1
  _sk="${SKIP_PLUGIN_GIT_HOOKS:-}"
  [ -n "$_sk" ] || return 1
  case "$_sk" in
    1 | all) return 0 ;;
    *) ;;
  esac
  _sk_rest="$_sk,"
  while [ -n "$_sk_rest" ]; do
    _sk_tok=${_sk_rest%%,*}
    _sk_rest=${_sk_rest#*,}
    while [ "${_sk_tok# }" != "$_sk_tok" ]; do _sk_tok=${_sk_tok# }; done
    while [ "${_sk_tok% }" != "$_sk_tok" ]; do _sk_tok=${_sk_tok% }; done
    if [ -n "$_sk_tok" ] && { [ "$_sk_tok" = "$1" ] || { [ -n "${2:-}" ] && [ "$_sk_tok" = "$2" ]; }; }; then
      return 0
    fi
  done
  return 1
}
unskippable=0
group=
case "$job" in
  guardrails-remote-pre-commit-content | guardrails-remote-pre-push-content) unskippable=1 ;;
  bash-format-remote-format | bash-format-remote-lint) group=bash-format-remote ;;
  javascript-format-remote-format | javascript-format-remote-lint) group=javascript-format-remote ;;
  python-format-remote-format | python-format-remote-lint) group=python-format-remote ;;
  *) ;;
esac
if [ "$unskippable" -eq 0 ] && should_skip "$job" "${job#*-remote-}"; then
  printf 'SKIPPED: %s (SKIP_PLUGIN_GIT_HOOKS=%s)\n' "$job" "$SKIP_PLUGIN_GIT_HOOKS" >&2
  exit 0
fi
if [ "$unskippable" -eq 1 ]; then
  CHECKS_NO_BYPASS=1 sh "$script" "$@" && exit 0
  exit $?
fi
sh "$script" "$@" && exit 0
rc=$?
if [ -n "$group" ]; then
  set -- "    - name: $group" "      group:" "        jobs:" "          - name: $job" "            skip: true"
else
  set -- "    - name: $job" "      skip: true"
fi
printf '%s\n' \
  "$job failed (exit $rc): fix what it reports above." \
  "Only if the job itself is broken, skip it in this clone with an untracked lefthook-local.yml (list it in .git/info/exclude):" \
  "$event:" \
  "  jobs:" \
  "$@" \
  "Run lefthook install once the fix is on main, then delete the skip:" \
  "https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/check-placement/adopting-git-hooks.md#when-a-remote-job-breaks" >&2
exit "$rc"
