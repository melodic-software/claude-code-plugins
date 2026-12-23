#!/usr/bin/env bash
set -euo pipefail

logs="$(mktemp -d)"
trap 'rm -rf "$logs"' EXIT
max_workers="$(nproc)"
mapfile -t dirs < <(find plugins -mindepth 2 -maxdepth 2 -name probes -type d | sort)

validate_dir() {
  local index="$1" dir_rc=0
  bash plugins/skill-quality/scripts/measure-invocation.sh validate "${dirs[index]}" \
    >"$logs/$index.out" 2>"$logs/$index.err" || dir_rc=$?
  echo "$dir_rc" >"$logs/$index.rc"
}

active=0
for index in "${!dirs[@]}"; do
  if ((active >= max_workers)); then
    wait -n
    active=$((active - 1))
  fi
  validate_dir "$index" &
  active=$((active + 1))
done
wait

status=0
for index in "${!dirs[@]}"; do
  echo "::group::${dirs[index]}"
  cat "$logs/$index.out"
  cat "$logs/$index.err" >&2
  [[ "$(<"$logs/$index.rc")" = 0 ]] || status=1
  echo "::endgroup::"
done
exit "$status"
