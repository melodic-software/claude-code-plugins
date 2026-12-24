#!/usr/bin/env bash
# Exit 0 clean, 1 findings, 2 environment or usage; findings on stderr.

set -euo pipefail

if ! command -v awk >/dev/null 2>&1; then
  echo "check-pipefail-grep-q: awk is required but not installed" >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
files=()
baseline=()
if (($# == 0)); then
  cd "$SCRIPT_DIR/.." || exit 2
  if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "check-pipefail-grep-q: the default scan lists files with git, and $PWD is not a git work tree" >&2
    exit 2
  fi
  while IFS= read -r -d '' f; do
    [[ -f "$f" ]] && files+=("$f")
  done < <(git ls-files -z --cached --others --exclude-standard -- '*.sh' | LC_ALL=C sort -z)
  if ((${#files[@]} == 0)); then
    echo "check-pipefail-grep-q: no shell files found in the work tree" >&2
    exit 2
  fi
  BASELINE="${PIPEFAIL_GREP_Q_BASELINE:-scripts/pipefail-grep-q-baseline.txt}"
  if [[ -e "$BASELINE" ]]; then
    # shellcheck source=lib/read-list.sh
    . "$SCRIPT_DIR/lib/read-list.sh" || exit 2
    # shellcheck disable=SC2310  # false-positive: the non-zero return IS the handled case
    read_list::into baseline "$BASELINE" --comments inline || exit 2
  fi
else
  for f in "$@"; do
    if [[ ! -f "$f" || ! -r "$f" ]]; then
      echo "check-pipefail-grep-q: not a readable file: $f" >&2
      exit 2
    fi
    files+=("$f")
  done
fi

for i in "${!files[@]}"; do
  [[ "${files[i]}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] && files[i]="./${files[i]}"
done

cpus="$(getconf _NPROCESSORS_ONLN 2>/dev/null || nproc 2>/dev/null || echo 1)"
[[ "$cpus" =~ ^[1-9][0-9]*$ ]] || cpus=1
per=$(((${#files[@]} + cpus - 1) / cpus))
out_dir="$(mktemp -d)" || exit 2
trap 'rm -rf "$out_dir"' EXIT
pids=()
for ((b = 0; b * per < ${#files[@]}; b++)); do
  LC_ALL=C awk -f "$SCRIPT_DIR/lib/pipefail-grep-q-lexer.awk" "${files[@]:b*per:per}" >"$out_dir/$b" &
  pids+=("$!")
done
scan_failed=0
for pid in "${pids[@]}"; do
  wait "$pid" || scan_failed=1
done
findings=""
for ((b = 0; b < ${#pids[@]}; b++)); do
  findings+="$(<"$out_dir/$b")"$'\n'
done
findings="$(grep -v '^$' <<<"$findings")" || true
if ((scan_failed)); then
  echo "check-pipefail-grep-q: awk failed while scanning" >&2
  exit 2
fi

stale=0
if ((${#baseline[@]} > 0)); then
  declare -A listed=()
  for f in "${baseline[@]}"; do listed["$f"]=1; done
  kept=""
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    f="${line#PIPED EARLY-EXIT GREP: }"
    f="${f%%:[0-9]*: *}"
    f="${f#./}"
    if [[ -n "${listed[$f]:-}" ]]; then
      read_list::mark_used "$f"
    else
      kept+="$line"$'\n'
    fi
  done <<<"$findings"
  findings="${kept%$'\n'}"
  # shellcheck disable=SC2310  # false-positive: the non-zero return IS the handled case
  read_list::report_stale baseline "$BASELINE" "has no piped early-exit grep left, or is gone; delete its line" || stale=1
fi

if [[ -z "$findings" ]] && ((stale == 0)); then
  echo "No piped early-exit grep in ${#files[@]} shell file(s); ${#baseline[@]} baselined file(s) still to fix."
  exit 0
fi

if [[ -n "$findings" ]]; then
  printf '%s\n' "$findings" >&2
  count="$(grep -c '' <<<"$findings")"
  echo "$count piped early-exit grep(s) found; rewrite each as grep ... <<<\"\$v\" or grep ... < <(producer)." >&2
fi
exit 1
