#!/usr/bin/env bash
set -euo pipefail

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
dirs=()
for dir in .github/workflows .github/actions .github/scripts prompts; do
  [[ -d "$dir" ]] && dirs+=("$dir")
done
if [[ "${#dirs[@]}" -eq 0 ]]; then
  printf 'check-no-bypass-mode: none of .github/workflows, .github/actions, .github/scripts or prompts exists\n' >&2
  exit 2
fi

rc=0
hits=$(grep -rnIE --exclude='*.test.*' --exclude='test_*' --exclude-dir=fixtures -- "$pattern" "${dirs[@]}") || rc=$?
if [[ "$rc" -gt 1 ]]; then
  printf 'check-no-bypass-mode: grep failed (exit %s)\n' "$rc" >&2
  exit 2
fi
if [[ -n "$hits" ]]; then
  while IFS= read -r hit; do
    rest=${hit#*:}
    printf '%s:%s: names bypass mode; lanes handle untrusted PR and issue text with push credentials, so run them in a lane permission mode (docs/contracts/loop-lane/README.md#permission-modes)\n' "${hit%%:*}" "${rest%%:*}" >&2
  done <<<"$hits"
  exit 1
fi
printf 'check-no-bypass-mode: no workflow, action, CI script or prompt names bypass mode\n'
