#!/usr/bin/env bash
# Exit: 0 on success; 2 on usage errors.
set -u
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/opt-value.sh
source "$SCRIPT_DIR/lib/opt-value.sh"
ME="cross-check.sh"

for program in em-dash-lines.awk detector-lines.awk; do
  [[ -r "$SCRIPT_DIR/$program" ]] && continue
  echo "$ME: cannot read $SCRIPT_DIR/$program; reinstall the ai-slop plugin" >&2
  exit 2
done

usage() {
  cat <<'EOF'
cross-check.sh: count em-dash lines per file independently of detect.sh.

Usage:
  cross-check.sh --targets <list-targets file> [--detector <detector output file>]

Exit: 0 on success, 2 on usage errors.
EOF
}

TARGETS_FILE=""
DETECTOR=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --targets)
      require_opt_value "$ME" "$@"
      TARGETS_FILE="$2"
      shift 2
      ;;
    --detector)
      require_opt_value "$ME" "$@"
      DETECTOR="$2"
      shift 2
      ;;
    --help | -h)
      usage
      exit 0
      ;;
    *)
      echo "$ME: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done
[[ -n "$TARGETS_FILE" ]] || {
  usage >&2
  exit 2
}
[[ -r "$TARGETS_FILE" ]] || {
  echo "$ME: cannot read --targets: $TARGETS_FILE" >&2
  exit 2
}
[[ -z "$DETECTOR" || -r "$DETECTOR" ]] || {
  echo "$ME: cannot read --detector: $DETECTOR" >&2
  exit 2
}

config="$(bash "$SCRIPT_DIR/detect.sh" --show-config 2>/dev/null | tr -d '\r')"
disabled="$(sed -n 's/^Effective: disabled_rules=//p' <<<"$config")"
if [[ " $disabled " == *" rule-em-dash "* ]]; then
  echo "CrossCheck: comparison skipped: rule-em-dash disabled"
  exit 0
fi
allowed=()
read -r -a allowed <<<"$(sed -n 's/^Effective: rule_allowed_paths\[rule-em-dash\]=//p' <<<"$config")"

is_allowed() {
  local g
  for g in ${allowed[@]+"${allowed[@]}"}; do
    # shellcheck disable=SC2053 # false-positive: the right side is a glob pattern
    [[ $1 == $g || ($g == /* && $2 == $g) || ($g == '**/'* && $1 == ${g#'**/'}) ]] && return 0
  done
  return 1
}

keys=()
paths=()
while IFS=$'\t' read -r key path; do
  key="${key%$'\r'}"
  path="${path%$'\r'}"
  [[ -n "$key" ]] || continue
  keys+=("$key")
  paths+=("${path:-$key}")
done <"$TARGETS_FILE"

declare -A skip=() count=() xlines=()
scan=()
for i in "${!keys[@]}"; do
  if is_allowed "${keys[$i]}" "${paths[$i]}"; then
    skip[$i]=rule-allowed
    continue
  fi
  [[ "${paths[$i]}" == /* || "${paths[$i]}" == [A-Za-z]:[/\\]* ]] || paths[i]="./${paths[$i]}"
  if [[ -r "${paths[$i]}" ]]; then
    scan+=("${paths[$i]}")
  else
    skip[$i]=unreadable
  fi
done
if [[ "${#scan[@]}" -gt 0 ]]; then
  while IFS=$'\t' read -r p c l; do
    count[$p]="$c"
    xlines[$p]="$l"
  done < <(awk -f "$SCRIPT_DIR/em-dash-lines.awk" -- "${scan[@]}")
fi

declare -A det=() dlines=() declined=()
if [[ -n "$DETECTOR" ]]; then
  while IFS=$'\t' read -r kind l k; do
    if [[ "$kind" == D ]]; then
      declined[$k]=1
    else
      det[$k]="$kind"
      dlines[$k]="$l"
    fi
  done < <(tr -d '\r' <"$DETECTOR" | awk -f "$SCRIPT_DIR/detector-lines.awk")
fi

only_lines() {
  awk -v a="$1" -v b="$2" 'BEGIN {
    na = split(a, A, ","); nb = split(b, B, ",")
    for (i = 1; i <= na; i++) inA[A[i]] = 1
    for (i = 1; i <= nb; i++) inB[B[i]] = 1
    for (i = 1; i <= na; i++) if (A[i] != "-" && !(A[i] in inB)) oa = oa "," A[i]
    for (i = 1; i <= nb; i++) if (B[i] != "-" && !(B[i] in inA)) ob = ob "," B[i]
    printf "detector_only=%s cross_check_only=%s\n", (oa == "" ? "-" : substr(oa, 2)), (ob == "" ? "-" : substr(ob, 2))
  }'
}

files=0
disagree=0
for i in "${!keys[@]}"; do
  key="${keys[$i]}"
  if [[ -n "${skip[$i]:-}" ]]; then
    echo "CrossCheck: file=$key skipped=${skip[$i]}"
    continue
  fi
  if [[ -n "${declined[$key]:-}" ]]; then
    echo "CrossCheck: file=$key skipped=declined"
    continue
  fi
  n="${count[${paths[$i]}]:-0}"
  xl="${xlines[${paths[$i]}]:--}"
  dl="${dlines[$key]:--}"
  files=$((files + 1))
  echo "CrossCheck: file=$key em_dash_lines=$n"
  if [[ -n "$DETECTOR" ]] && [[ "${det[$key]:-0}" -ne "$n" || "$dl" != "$xl" ]]; then
    echo "Disagree: file=$key detector=${det[$key]:-0} cross_check=$n $(only_lines "$dl" "$xl")"
    disagree=$((disagree + 1))
  fi
done
if [[ -n "$DETECTOR" ]]; then
  echo "CrossCheck total: files=$files disagreements=$disagree"
fi
exit 0
