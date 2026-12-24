#!/bin/sh
# GENERATED from lib/git-hooks/check-lib.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

lib="${lib:?}"
lib="${lib%/*}/standards-check-lib.sh"
# shellcheck source=lib/git-hooks/standards-check-lib.sh
. "$lib" || exit 1

checks_entry_label() {
  local base="${0##*/}" dir="${0%/*}" parent
  base="${base%.sh}"
  if [[ "$dir" != "$0" ]]; then
    parent="${dir##*/}"
    if [[ "$parent" == git-hooks ]]; then
      dir="${dir%/*}"
      parent="${dir##*/}"
    fi
    if [[ -n "$parent" && "$parent" != . && "$parent" != .. ]]; then
      printf '%s-%s' "$parent" "$base"
      return 0
    fi
  fi
  printf '%s' "${0##*/}"
}

checks_apply_skip() {
  local base="${0##*/}" label
  [[ -n "${SKIP_PLUGIN_GIT_HOOKS:-}" ]] || return 0
  base="${base%.sh}"
  case "$base" in
    pre-commit-content | pre-push-content) return 0 ;;
    *) ;;
  esac
  [[ " $* " != *" --resolve "* && "${CHECKS_NO_BYPASS:-0}" != 1 ]] || return 0
  label="$(checks_entry_label)"
  case ",${SKIP_PLUGIN_GIT_HOOKS// /}," in
    ,1, | ,all, | *",$label,"* | *",$base,"*)
      printf 'SKIPPED: %s (SKIP_PLUGIN_GIT_HOOKS=%s)\n' "$label" "$SKIP_PLUGIN_GIT_HOOKS" >&2
      exit 0
      ;;
    *) ;;
  esac
}
checks_apply_skip "$@"
