#!/usr/bin/env bash
set -euo pipefail

case "${1:-}" in
  '' | --check) ;;
  *)
    printf 'usage: %s [--check]\n' "${0##*/}" >&2
    exit 2
    ;;
esac

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
cd "$SCRIPT_DIR/.." || exit 2
# shellcheck source=lib/read-list.sh
. "$SCRIPT_DIR/lib/read-list.sh" || exit 2
# shellcheck source=lib/plugin-bundle-manifests.sh
. "$SCRIPT_DIR/lib/plugin-bundle-manifests.sh" || exit 2

if ! command -v git >/dev/null 2>&1; then
  printf 'check-gh-seam-coverage: git is required\n' >&2
  exit 2
fi

BASELINE=scripts/gh-seam-coverage-baseline.txt
baseline=()
if [[ -e "$BASELINE" ]]; then
  # shellcheck disable=SC2310  # false-positive: the non-zero return IS the handled case
  read_list::into baseline "$BASELINE" --comments inline || exit 2
fi
declare -A listed=()
for f in ${baseline[@]+"${baseline[@]}"}; do listed["$f"]=1; done

ASSIGNMENT_VALUE='("[^"]*"|'"'[^']*'"'|[^[:space:]"'"'"']*)'
GH_AT_COMMAND_POSITION='(^|[;&|({]|\$\(|(^|[=;&|(])[[:space:]]*`|(^|[^[:alnum:]_])(then|do|else|elif|exec|if|while|until|time|command|xargs|env|!)[[:space:]])[[:space:]]*([A-Za-z_][A-Za-z0-9_]*='"$ASSIGNMENT_VALUE"'[[:space:]]+)*(timeout([[:space:]]+(-[^[:space:]]+|[0-9.]+[smhd]?))+[[:space:]]+)?gh[[:space:]]+[a-z]'

files=()
mapfile -d '' -t files < <(git ls-files -z --cached --others --exclude-standard -- 'plugins/*.sh')
if ((${#files[@]} == 0)); then
  printf 'check-gh-seam-coverage: no plugin shell file found under %s/plugins\n' "$PWD" >&2
  exit 2
fi

production=()
for f in "${files[@]}"; do
  case "$f" in
    *.test.sh | */evals/* | */fixtures/*) ;;
    *) production+=("$f") ;;
  esac
done
candidates=()
((${#production[@]} == 0)) ||
  mapfile -d '' -t candidates < <(printf '%s\0' "${production[@]}" | xargs -0 grep -lsE --null -- "$GH_AT_COMMAND_POSITION")
findings=()
for f in ${candidates[@]+"${candidates[@]}"}; do
  grep -q '^# GENERATED from ' < <(head -3 -- "$f") && continue
  code=$(grep -v '^[[:space:]]*#' -- "$f") || true
  grep -Eq -- "$GH_AT_COMMAND_POSITION" <<<"$code" || continue
  grep -q 'lib/gh\.sh' <<<"$code" && continue
  grep -q '/gh\.sh' <<<"$code" && grep -qs 'lib/gh\.sh' "${f%/*}/gh.sh" && continue
  if [[ -n "${listed[$f]:-}" ]]; then
    read_list::mark_used "$f"
  else
    findings+=("$f")
  fi
done

unread=()
unmetered=()
for f in "${files[@]}"; do
  [[ "$f" == */gh.sh && -f "$f" && ! -f "${f%/*}/gh-reads.sh" ]] &&
    grep -q '^# GENERATED from lib/gh\.sh ' "$f" && unmetered+=("${f%/*}/gh-reads.sh")
  [[ "$f" == */gh-reads.sh && -f "$f" ]] || continue
  for h in yaml-subset.awk resolve-convention-home.sh; do
    [[ -f "${f%/*}/$h" ]] || unread+=("${f%/*}/$h")
  done
done
plugin_bundle_manifests::check .
if ((PLUGIN_BUNDLE_MANIFESTS_PRESENT)); then
  declare -A bundle_dests=()
  gh_reads_dests=()
  gh_dests=()
  while read -r src dest _; do
    [[ -n "$src" && "$src" != \#* && -n "${dest:-}" ]] || continue
    bundle_dests["$dest"]=1
    [[ "$dest" == */gh-reads.sh ]] && gh_reads_dests+=("$dest")
    [[ "$src" == "lib/gh.sh" ]] && gh_dests+=("$dest")
  done < <(plugin_bundle_manifests::cat .)
  for dest in ${gh_dests[@]+"${gh_dests[@]}"}; do
    reads="${dest%/*}/gh-reads.sh"
    [[ -n "${bundle_dests[$reads]:-}" || -f "$reads" ]] || unmetered+=("$reads")
  done
  for dest in ${gh_reads_dests[@]+"${gh_reads_dests[@]}"}; do
    for h in yaml-subset.awk resolve-convention-home.sh; do
      helper="${dest%/*}/$h"
      [[ -n "${bundle_dests[$helper]:-}" || -f "$helper" ]] || unread+=("$helper")
    done
  done
fi

stale=0
# shellcheck disable=SC2310  # false-positive: the non-zero return IS the handled case
read_list::report_stale baseline "$BASELINE" "no longer calls gh outside lib/gh.sh, or is gone; delete its line" || stale=1

if ((${#findings[@]} == 0 && ${#unread[@]} == 0 && ${#unmetered[@]} == 0 && stale == 0)); then
  printf 'check-gh-seam-coverage: %d plugin shell file(s) scanned; every gh call goes through lib/gh.sh but %d baselined script(s).\n' \
    "${#files[@]}" "${#baseline[@]}"
  exit 0
fi

if ((${#findings[@]} > 0)); then
  printf "%s: calls gh without sourcing its plugin's lib/gh.sh, so lib/gh-reads.sh neither logs nor gates the call\n" "${findings[@]}" |
    LC_ALL=C sort >&2
  printf "check-gh-seam-coverage: %d script(s) call gh outside the seam; source the plugin's lib/gh.sh (a plugin without one registers lib/gh.sh, lib/gh-reads.sh, lib/yaml-subset.awk and lib/resolve-convention-home.sh copies in scripts/plugin-bundles.d/*.txt).\n" \
    "${#findings[@]}" >&2
fi
if ((${#unmetered[@]} > 0)); then
  printf "%s: missing beside a copy of lib/gh.sh, which without it calls gh with no budget, cache or log; register the copy in scripts/plugin-bundles.d/*.txt, or replace the gh.sh copy with a file that sources the plugin's lib/gh.sh. Not a fix: a row in $BASELINE\n" \
    "${unmetered[@]}" >&2
fi
if ((${#unread[@]} > 0)); then
  printf "%s: missing beside gh-reads.sh, which needs it to read the repository's github-access settings; register the copy in scripts/plugin-bundles.d/*.txt\n" \
    "${unread[@]}" >&2
fi
exit 1
