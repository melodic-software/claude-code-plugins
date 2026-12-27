#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=scripts/lib/shell-portability-scope.sh
. scripts/lib/shell-portability-scope.sh

threshold="${SHELL_SHARD_THRESHOLD:-400}"
if selected="$(scripts/select-shell-lint-files.sh "${DIFF_BASE:-}" 2>/dev/null)"; then
  if [[ -z "$selected" ]]; then
    partitions='["1/4","2/4","3/4","4/4"]'
  else
    count=0
    while IFS= read -r path; do
      [[ -n "$path" ]] || continue
      case "$path" in
        *.sh | *.bash)
          count=$((count + 1))
          ;;
        *)
          base="${path##*/}"
          if [[ "$base" != *.* ]]; then
            set +e
            shell_portability_scope::is_extensionless_script "$path"
            ext_rc=$?
            set -e
            if ((ext_rc == 0)); then
              count=$((count + 1))
            fi
          fi
          ;;
      esac
    done <<<"$selected"
    if ((count >= threshold)); then
      partitions='["1/4","2/4","3/4","4/4"]'
    else
      partitions='["1/1"]'
    fi
  fi
else
  partitions='["1/4","2/4","3/4","4/4"]'
fi

printf 'partitions=%s\n' "$partitions" >>"${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
