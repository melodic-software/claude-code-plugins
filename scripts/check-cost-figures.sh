#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
cd "${CHECK_DATA_ROOT:-$SCRIPT_DIR/..}" || exit 2

case "${1:-}" in
  '' | --check) ;;
  *)
    printf 'usage: %s [--check]\n' "${0##*/}" >&2
    exit 2
    ;;
esac

BASELINE="${COST_FIGURES_BASELINE:-scripts/cost-figures-baseline.txt}"
EXEMPT="${COST_FIGURES_EXEMPT:-scripts/cost-figures-exempt.txt}"
COPIES=scripts/shared-copies.txt
FIX='FIX: delete the figure and link the page that owns it, https://code.claude.com/docs/en/costs#track-your-costs for usage or https://platform.claude.com/docs/en/about-claude/pricing for rates (a skill'"'"'s own measured run cost sits in a section labeled list-price estimate with its date, Claude Code version and recheck trigger)'
# shellcheck source=lib/read-list.sh
. "$SCRIPT_DIR/lib/read-list.sh" || exit 2
# shellcheck source=lib/plugin-bundle-manifests.sh
. "$SCRIPT_DIR/lib/plugin-bundle-manifests.sh" || exit 2
baseline=() exempt=()
# shellcheck disable=SC2310  # false-positive: the non-zero return IS the handled case
read_list::into baseline "$BASELINE" --comments inline || exit 2
# shellcheck disable=SC2310 # false-positive: the return value is the answer, so set -e must not act on it
read_list::into exempt "$EXEMPT" --comments inline || exit 2

ENTRY_RE='^([^ ]+\.md) ([1-9][0-9]*)$'
declare -A listed=() exempted=()
for entry in ${baseline+"${baseline[@]}"}; do
  if [[ ! "$entry" =~ $ENTRY_RE ]]; then
    printf 'check-cost-figures: %s: "%s" is not "<markdown path> <count>"\n' "$BASELINE" "$entry" >&2
    exit 2
  fi
  listed["${BASH_REMATCH[1]}"]="${BASH_REMATCH[2]}"
done
for entry in ${exempt+"${exempt[@]}"}; do
  if [[ ! "$entry" =~ ^[^\ ]+\.md$ ]]; then
    printf 'check-cost-figures: %s: "%s" is not "<markdown path>  # reason"\n' "$EXEMPT" "$entry" >&2
    exit 2
  fi
  exempted["$entry"]=1
done

declare -A canonical=()
while IFS= read -r manifest_file; do
  [[ -n "$manifest_file" && -f "$manifest_file" ]] || continue
  while read -r src copy _; do
    [[ -n "$src" && "$src" != \#* && -n "${copy:-}" ]] || continue
    canonical["$copy"]="$src"
  done <"$manifest_file" || exit 2
done < <(
  plugin_bundle_manifests::list .
  printf '%s\n' "$COPIES"
)

shopt -s nullglob
roots=(plugins/*/skills plugins/*/agents plugins/*/reference doc[s] prompt[s] lib/reference[s])
shopt -u nullglob

declare -A seen=()
files=()
if ((${#roots[@]} > 0)); then
  while IFS= read -r -d '' f; do
    f="${f#./}"
    f="${canonical[$f]:-$f}"
    [[ -z "${seen[$f]:-}" && -f "$f" ]] || continue
    seen["$f"]=1
    files+=("$f")
  done < <(find "${roots[@]}" -name fixtures -prune -o -type f -name '*.md' -print0) || exit 2
fi
for copy in "${!canonical[@]}"; do
  case "$copy" in
    */fixtures/*) continue ;;
    plugins/*/skills/*.md | plugins/*/agents/*.md | plugins/*/reference/*.md) ;;
    *) continue ;;
  esac
  src="${canonical[$copy]}"
  [[ -z "${seen[$src]:-}" && -f "$src" ]] || continue
  seen["$src"]=1
  files+=("$src")
done

found=""
if ((${#files[@]} > 0)); then
  found="$(LC_ALL=C awk -f "$SCRIPT_DIR/lib/cost-figures-scan.awk" "${files[@]}")" || {
    printf 'check-cost-figures: the paragraph scan failed\n' >&2
    exit 2
  }
fi

declare -A hits=() lines=()
while IFS=$'\t' read -r f n; do
  [[ -n "$f" ]] || continue
  hits["$f"]=$((${hits["$f"]:-0} + 1))
  lines["$f"]+="$f:$n: $FIX. The paragraph states a price, rate, cost or percentage saving."$'\n'
done <<<"$found"

offenders=()
for f in "${!hits[@]}"; do
  [[ -z "${exempted[$f]:-}" ]] || continue
  n="${hits[$f]}"
  if [[ -z "${listed[$f]:-}" ]] || ((n > listed[$f])); then
    while IFS= read -r line; do
      [[ -z "$line" ]] || offenders+=("$line")
    done <<<"${lines[$f]}"
    [[ -z "${listed[$f]:-}" ]] ||
      offenders+=("$f: FIX: link the costs or pricing page instead of the new figure; $BASELINE allows ${listed[$f]} and the file has $n")
  elif ((n < listed[$f])); then
    offenders+=("$f: FIX: lower its count in $BASELINE to $n; the file has $n paragraph(s) with a cost figure, the baseline lists ${listed[$f]}")
  fi
done
for f in "${!listed[@]}"; do
  [[ -z "${hits[$f]:-}" ]] || continue
  if [[ -f "$f" ]]; then
    offenders+=("$f: FIX: delete its line from $BASELINE; the file states no cost figure now")
  else
    offenders+=("$f: FIX: delete its line from $BASELINE; the file does not exist")
  fi
done
for f in "${!exempted[@]}"; do
  [[ -z "${hits[$f]:-}" ]] || continue
  offenders+=("$f: FIX: delete its line from $EXEMPT; the file holds no figure to exempt")
done

if ((${#offenders[@]} == 0)); then
  printf 'check-cost-figures: no cost figure in %d skill, agent, reference, doc and prompt file(s), outside %d baselined and %d exempt file(s).\n' \
    "${#files[@]}" "${#listed[@]}" "${#exempted[@]}"
  exit 0
fi

printf '%s\n' "${offenders[@]}" | LC_ALL=C sort -u >&2
printf 'check-cost-figures: %d finding(s).\n' \
  "${#offenders[@]}" >&2
exit 1
