#!/usr/bin/env bash
set -euo pipefail

list="${RUNNER_TEMP:?RUNNER_TEMP is required}/changed-shell-files.txt"
scripts/select-shell-lint-files.sh "${DIFF_BASE:-}" >"$list" || : >"$list"
if [[ -f scripts/ensure-assembled-plugins.sh ]] &&
  bash scripts/ensure-assembled-plugins.sh --should-use; then
  assembled_root="$(bash scripts/ensure-assembled-plugins.sh --print-root)"
  bash scripts/ensure-assembled-plugins.sh --all >/dev/null
  if [[ ! -s "$list" ]]; then
    # shellcheck source=scripts/lib/shell-portability-scope.sh
    . scripts/lib/shell-portability-scope.sh
    git ls-files -- '*.sh' '*.bash' >"$list"
    while IFS= read -r path; do
      set +e
      shell_portability_scope::is_extensionless_script "$path"
      ext_rc=$?
      set -e
      if ((ext_rc == 0)); then
        printf '%s\n' "$path" >>"$list"
      fi
    done < <(git ls-files -- ':(exclude,glob)**/*.*')
  fi
  if [[ -n "${GITHUB_ENV:-}" ]]; then
    printf 'SHELLCHECK_OPTS=%s\n' "${SHELLCHECK_OPTS:+$SHELLCHECK_OPTS }-P $assembled_root" >>"$GITHUB_ENV"
  fi
  mapped="${list}.assembled"
  : >"$mapped"
  while IFS= read -r f; do
    if [[ "$f" == plugins/* && -f "$assembled_root/$f" ]]; then
      printf '%s/%s\n' "$assembled_root" "$f" >>"$mapped"
    else
      printf '%s\n' "$f" >>"$mapped"
    fi
  done <"$list"
  mv "$mapped" "$list"
fi
[[ -s "$list" ]] || list=''
printf 'files-from=%s\n' "$list" >>"${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
