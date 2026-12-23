#!/usr/bin/env bash
# Seeds the rendered-views state a clarify case reads through the shared medium resolver.
# retired-terminal: $HOME/.claude/rendered-views.md sets terminal, and no other setting exists.
set -euo pipefail
set -o noclobber
mode="${1:?mode: retired-terminal}"

here="$(pwd -P)"
case "${here}" in
  / | "${HOME:-/}") echo "refusing to scaffold in ${here}" >&2 && exit 3 ;;
  *) ;;
esac

case "${mode}" in
  retired-terminal)
    real="$(getent passwd "$(id -un)" 2>/dev/null | cut -d: -f6 || true)"
    if [[ -z "${real}" || -z "${HOME:-}" || "$(cd "${HOME}" && pwd -P)" == "$(cd "${real}" 2>/dev/null && pwd -P)" ]]; then
      echo "refusing to write under HOME=${HOME:-unset}: it is the real home or the real home is unknown" >&2
      exit 3
    fi
    mkdir -p "${HOME}/.claude"
    printf 'medium: terminal\n' >"${HOME}/.claude/rendered-views.md"
    ;;
  *)
    echo "unknown mode: ${mode}" >&2
    exit 2
    ;;
esac
