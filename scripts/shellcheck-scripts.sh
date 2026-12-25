#!/usr/bin/env bash
set -uo pipefail

if [[ $# -lt 2 ]]; then
  cat >&2 <<'USAGE'
Run ShellCheck on scripts of this checkout, with the bundled files that their plugins lack in it.

Usage: scripts/shellcheck-scripts.sh <rcfile> <script>...

Run it from the root of the checkout, with paths relative to that root.
Exit 0: no findings. 1: findings. 2: usage. 3: the bundled files could not be written. Else: the exit code of ShellCheck.
USAGE
  exit 2
fi
rcfile="$1"
shift

tools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
bundled="$(mktemp -d)" || exit 2
trap 'rm -rf "$bundled"' EXIT

plugin_scripts=()
for script; do
  if [[ "$script" == plugins/* ]]; then plugin_scripts+=("$script"); fi
done
if ((${#plugin_scripts[@]})) && ! node --stack-trace-limit=0 "$tools/plugin-bundles/shellcheck-sources.ts" "$bundled" "${plugin_scripts[@]}"; then
  echo "shellcheck-scripts: scripts/plugin-bundles/shellcheck-sources.ts failed, so no script was checked. Fix: correct the error above; if node is missing, install the version in .node-version. Not a fix: leaving out the scripts under plugins/." >&2
  exit 3
fi

check_script() {
  local script="$1" folder directive
  folder="$bundled/$(dirname -- "$script")"
  mkdir -p -- "$folder" || return 2
  local -a source_paths=(-P "$bundled" -P "$folder")
  while IFS= read -r directive; do
    source_paths+=(-P "$folder/${directive#source-path=SCRIPTDIR/}")
  done < <(grep '^[[:blank:]]*#[[:blank:]]*shellcheck[[:blank:]]' -- "$script" | grep -o 'source-path=SCRIPTDIR/[^[:blank:]]*')
  exec shellcheck --rcfile "$rcfile" "${source_paths[@]}" -- "$script"
}

results="$bundled/.shellcheck-results"
mkdir -- "$results" || exit 2
trap 'jobs -pr | xargs kill 2>/dev/null; wait; exit 130' INT
most_at_once="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)"
((most_at_once <= 4)) || most_at_once=4
running=0
scripts=("$@")
checks=()
for script; do
  if ((running == most_at_once)); then
    wait -n
    running=$((running - 1))
  fi
  check_script "$script" >"$results/${#checks[@]}.out" 2>"$results/${#checks[@]}.err" &
  checks+=("$!")
  running=$((running + 1))
done

rc=0
for number in "${!checks[@]}"; do
  wait "${checks[number]}"
  script_rc=$?
  cat -- "$results/$number.out"
  cat -- "$results/$number.err" >&2
  if ((script_rc)) && [[ ! -s "$results/$number.out" && ! -s "$results/$number.err" ]]; then
    echo "shellcheck-scripts: ${scripts[number]} was not checked, or its findings are lost: ShellCheck ended with exit code $script_rc and without output. Fix: free space in ${TMPDIR:-/tmp} if it is full, then run this command again. Not a fix: leaving out this script." >&2
  fi
  ((script_rc == 0 || rc == 1)) || rc=$script_rc
done
exit "$rc"
