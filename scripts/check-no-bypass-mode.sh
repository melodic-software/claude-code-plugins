#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

case "${1:-}" in
  '' | --check) ;;
  *)
    printf 'usage: %s [--check]\n' "${0##*/}" >&2
    exit 2
    ;;
esac

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 2
cd "$ROOT" || exit 2

pattern='dangerously-skip-permissions|bypassPermissions'
workflows=()
[[ -d .github/workflows ]] && workflows+=(.github/workflows)
dirs=()
for dir in .github/actions .github/scripts .github/prompts prompts; do
  [[ -d "$dir" ]] && dirs+=("$dir")
done
shopt -s nullglob
for file in .github/*.json scripts/ci-*.sh plugins/harness-ops/skills/lanes/scripts/lane-launcher.sh \
  plugins/source-control/scripts/worktree-review-lane.sh; do
  [[ -f "$file" ]] && dirs+=("$file")
done
shopt -u nullglob
if [[ "$((${#workflows[@]} + ${#dirs[@]}))" -eq 0 ]]; then
  printf 'check-no-bypass-mode: none of .github/workflows, .github/actions, .github/scripts, .github/prompts or prompts exists\n' >&2
  exit 2
fi

scan() {
  local rc=0 out
  out=$(grep -rnIE "$@") || rc=$?
  if [[ "$rc" -gt 1 ]]; then
    printf 'check-no-bypass-mode: grep failed (exit %s)\n' "$rc" >&2
    exit 2
  fi
  [[ -z "$out" ]] || printf '%s\n' "$out"
}
hits=""
((${#workflows[@]})) && hits+=$(scan -- "$pattern" "${workflows[@]}")
if ((${#dirs[@]})); then
  more=$(scan --exclude='*.test.*' --exclude='test_*' --exclude-dir=fixtures -- "$pattern" "${dirs[@]}")
  [[ -n "$more" ]] && hits+=${hits:+$'\n'}$more
fi
if [[ -n "$hits" ]]; then
  while IFS= read -r hit; do
    rest=${hit#*:}
    printf '%s:%s: names bypass mode; lanes handle untrusted PR and issue text with push credentials, so run them in a lane permission mode (lib/references/loop-lane/README.md#permission-modes)\n' "${hit%%:*}" "${rest%%:*}" >&2
  done <<<"$hits"
  exit 1
fi
printf 'check-no-bypass-mode: no workflow, action, CI script or prompt names bypass mode\n'
