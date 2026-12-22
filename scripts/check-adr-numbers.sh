#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
cd "$SCRIPT_DIR/.." || exit 2

case "${1:-}" in
  '' | --check) ;;
  *)
    printf 'usage: %s [--check]\n' "${0##*/}" >&2
    exit 2
    ;;
esac

BASELINE="${ADR_NUMBERS_BASELINE:-scripts/adr-numbers-baseline.txt}"
# shellcheck source=lib/read-list.sh
. "$SCRIPT_DIR/lib/read-list.sh" || exit 2
baseline=()
# shellcheck disable=SC2310  # the non-zero return IS the handled case
read_list::into baseline "$BASELINE" --comments inline || exit 2
for entry in ${baseline+"${baseline[@]}"}; do
  if [[ ! "$entry" =~ ^[0-9]{4}-[^/]+$ ]]; then
    printf 'check-adr-numbers: %s: %s is not an ADR basename (NNNN-<slug>)\n' "$BASELINE" "$entry" >&2
    exit 2
  fi
done

records=()
if [[ -d docs/adr ]]; then
  for path in docs/adr/[0-9][0-9][0-9][0-9]-*; do
    [[ -f "$path" ]] && records+=("${path##*/}")
  done
fi

in_baseline() {
  local one
  for one in ${baseline+"${baseline[@]}"}; do
    [[ "$one" == "$1" ]] && return 0
  done
  return 1
}

dup_numbers=""
if ((${#records[@]} > 0)); then
  dup_numbers="$(for r in "${records[@]}"; do printf '%s\n' "${r:0:4}"; done | sort | uniq -d)"
fi

offenders=()
for number in $dup_numbers; do
  files=()
  exempt=1
  for r in "${records[@]}"; do
    [[ "${r:0:4}" == "$number" ]] || continue
    files+=("docs/adr/$r")
    # shellcheck disable=SC2310  # in_baseline only compares strings; nothing inside it can fail
    in_baseline "$r" || exempt=""
  done
  if [[ -z "$exempt" ]]; then
    printf -v joined '%s, ' "${files[@]}"
    offenders+=("$number: ${joined%, }")
  fi
done

for entry in ${baseline+"${baseline[@]}"}; do
  if [[ ! -f "docs/adr/$entry" ]]; then
    offenders+=("${entry:0:4}: $BASELINE lists docs/adr/$entry, which does not exist; remove the entry")
  elif ! grep -qxF "${entry:0:4}" <<<"$dup_numbers"; then
    offenders+=("${entry:0:4}: $BASELINE lists docs/adr/$entry, whose number no longer collides; remove the entry")
  fi
done

history_note="no record takes a retired number"
if [[ "$(git rev-parse --is-shallow-repository 2>/dev/null)" == false ]] && git rev-parse -q --verify HEAD >/dev/null 2>&1; then
  history="$(git -c core.quotepath=off log --first-parent -m --reverse --find-renames --name-status --format=tformat:commit -- docs/adr)" || exit 2
  reused="$(
    awk -F '\t' '
      function record(path) { return path ~ /^docs\/adr\/[0-9][0-9][0-9][0-9]-[^\/]+$/ }
      function number(path) { return substr(path, 10, 4) }
      function flush(  i, n) {
        for (i = 1; i <= removals; i++) { retired[number(removed[i])] = removed[i]; gone[removed[i]] = 1; delete live[removed[i]] }
        for (i = 1; i <= additions; i++) {
          n = number(added[i])
          live[added[i]] = 1
          if ((n in retired) && !(added[i] in gone)) reuse[added[i]] = retired[n]
        }
        removals = additions = 0
      }
      FILENAME == ARGV[1] { if ($0 != "") present[$0] = 1; next }
      $1 == "commit" { flush(); next }
      $1 == "A" && record($2) { added[++additions] = $2 }
      $1 == "D" && record($2) { removed[++removals] = $2 }
      $1 ~ /^R/ {
        if (record($2) && record($3) && number($2) == number($3)) {
          if ($2 in reuse) reuse[$3] = reuse[$2]
          delete live[$2]
          live[$3] = 1
          next
        }
        if (record($2)) removed[++removals] = $2
        if (record($3)) added[++additions] = $3
      }
      END {
        flush()
        for (path in present) {
          n = number(path)
          if (!(path in live) && !(path in gone) && (n in retired)) reuse[path] = retired[n]
          if (path in reuse) printf "%s: %s takes the number of the deleted %s\n", n, path, reuse[path]
        }
      }
    ' <(printf 'docs/adr/%s\n' ${records+"${records[@]}"}) <(printf '%s\n' "$history")
  )" || exit 2
  [[ -z "$reused" ]] || mapfile -t -O "${#offenders[@]}" offenders <<<"$reused"
else
  history_note="reused numbers not checked: git history is shallow or missing"
fi

if ((${#offenders[@]} == 0)); then
  printf 'check-adr-numbers: every ADR number under docs/adr/ is unique or a baselined pair; %s.\n' "$history_note"
  exit 0
fi

printf '%s\n' "${offenders[@]}" | sort -u >&2
[[ "$history_note" != *"not checked"* ]] || printf 'check-adr-numbers: %s.\n' "$history_note" >&2
printf 'check-adr-numbers: %d offender(s); give the new record the highest number ever used plus one, or remove a stale scripts/adr-numbers-baseline.txt entry.\n' \
  "${#offenders[@]}" >&2
exit 1
