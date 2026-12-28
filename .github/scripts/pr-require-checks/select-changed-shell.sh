#!/usr/bin/env bash
set -euo pipefail

list="${RUNNER_TEMP:?RUNNER_TEMP is required}/changed-shell-files.txt"
shard="${SHELL_SHARD:-}"
shard_idx=1
shard_total=1

if [[ -n "$shard" ]]; then
  if [[ "$shard" =~ ^([1-9][0-9]*)/([1-9][0-9]*)$ ]]; then
    shard_idx="${BASH_REMATCH[1]}"
    shard_total="${BASH_REMATCH[2]}"
    if ((shard_idx > shard_total)); then
      echo "::error::select-changed-shell.sh: invalid SHELL_SHARD '$shard' (index exceeds total)" >&2
      exit 2
    fi
  else
    echo "::error::select-changed-shell.sh: invalid SHELL_SHARD '$shard' (expected '<index>/<total>')" >&2
    exit 2
  fi
fi

list_whole_tree() {
  local dest="$1"
  # shellcheck source=scripts/lib/shell-portability-scope.sh
  . scripts/lib/shell-portability-scope.sh
  git ls-files -- '*.sh' '*.bash' >"$dest"
  while IFS= read -r path; do
    set +e
    shell_portability_scope::is_extensionless_script "$path"
    ext_rc=$?
    set -e
    if ((ext_rc == 0)); then
      printf '%s\n' "$path" >>"$dest"
    fi
  done < <(git ls-files -- ':(exclude,glob)**/*.*')
  LC_ALL=C sort -u "$dest" -o "$dest"
}

shard_by_lines() {
  local from="$1" idx="$2" total="$3" lines_list="$1.lines"
  tr '\n' '\0' <"$from" | xargs -0 grep -cH '' -- >"$lines_list" || :
  awk '
    FILENAME == ARGV[1] { at = match($0, /:[0-9]+$/); lines[substr($0, 1, at - 1)] = substr($0, at + 1); next }
    { print lines[$0] + 1 "\t" $0 }
  ' "$lines_list" "$from" |
    LC_ALL=C sort -t $'\t' -k1,1nr -k2,2 |
    awk -F '\t' -v idx="$idx" -v total="$total" '
      {
        lightest = 1
        for (s = 2; s <= total; s++) if (load[s] + 0 < load[lightest] + 0) lightest = s
        load[lightest] += $1
        if (lightest == idx) print $2
      }
    '
  rm -f "$lines_list"
}

scripts/select-shell-lint-files.sh "${DIFF_BASE:-}" >"$list" || : >"$list"

use_assembled=0
if [[ -f scripts/ensure-assembled-plugins.sh ]] &&
  bash scripts/ensure-assembled-plugins.sh --should-use; then
  use_assembled=1
fi

if ((use_assembled == 1 || shard_total > 1)) && [[ ! -s "$list" ]]; then
  list_whole_tree "$list"
fi

if ((use_assembled == 1)); then
  assembled_root="$(bash scripts/ensure-assembled-plugins.sh --print-root)"
  bash scripts/ensure-assembled-plugins.sh --all >/dev/null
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

if ((shard_total > 1)); then
  sharded="${list}.shard-${shard_idx}-of-${shard_total}"
  shard_by_lines "$list" "$shard_idx" "$shard_total" >"$sharded"
  mv "$sharded" "$list"
fi

[[ -s "$list" ]] || list=''
printf 'files-from=%s\n' "$list" >>"${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
