#!/usr/bin/env bash
# Exit: 0 on scan paths; 2 on unknown args.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$SCRIPT_DIR"
while [[ "$PLUGIN_ROOT" != "/" && ! -f "$PLUGIN_ROOT/.claude-plugin/plugin.json" && ! -f "$PLUGIN_ROOT/lib/exclude-paths.sh" ]]; do
  PLUGIN_ROOT="$(dirname "$PLUGIN_ROOT")"
done
# shellcheck source=plugins/docs-hygiene/lib/exclude-paths.sh
source "$PLUGIN_ROOT/lib/exclude-paths.sh"

usage() {
  cat <<'EOF'
audit-scan.sh — classify markdown targets SKIP/COMPRESS/UNCERTAIN.

Usage:
  audit-scan.sh [--articles keep|cut] <file.md>...
  audit-scan.sh --help

  --articles  the run's resolved compress_articles value; default keep. Under
              keep the COMPRESS reason names no article cuts.

Paths matching exclude_paths in docs/conventions/docs-hygiene.yaml are dropped.
Exit: 0 on scan, 2 on unknown arguments.
EOF
}

TARGETS=()
ARTICLES=keep
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --articles)
      case "${2:-}" in
        keep | cut) ARTICLES="$2" ;;
        *)
          echo "audit-scan.sh: --articles takes keep or cut" >&2
          exit 2
          ;;
      esac
      shift 2
      ;;
    -*)
      echo "audit-scan.sh: unknown arg '$1'" >&2
      exit 2
      ;;
    *)
      TARGETS+=("$1")
      shift
      ;;
  esac
done

if [[ ${#TARGETS[@]} -eq 0 ]]; then
  echo "audit-scan.sh: pass one or more .md paths" >&2
  exit 2
fi

FLAVOR_RE='just|really|basically|actually|simply|perhaps|somewhat|very|quite|might|in order to|due to the fact that|make use of|it is important to|note that|keep in mind'

emit_row() {
  # shellcheck disable=SC2016 # intentional backticks in markdown table cells
  printf '| `%s` | %s | %s | %s |\n' "$1" "$2" "$3" "$4"
}

chezmoi_target_path() {
  local seg segs=() out=()
  IFS=/ read -ra segs <<<"$1"
  for seg in "${segs[@]}"; do
    while [[ "$seg" == private_* || "$seg" == readonly_* || "$seg" == executable_* ]]; do
      seg="${seg#*_}"
    done
    [[ "$seg" == dot_* ]] && seg=".${seg#dot_}"
    out+=("${seg%.tmpl}")
  done
  (
    IFS=/
    printf '%s' "${out[*]}"
  )
}

is_signal1_path() {
  local f base
  f="$(chezmoi_target_path "$1")"
  base="${f##*/}"
  [[ "$f" == '.claude/rules' || "$f" == '.claude/rules/'* ||
    "$f" == *'/.claude/rules' || "$f" == *'/.claude/rules/'* ]] && return 0
  [[ "$f" == '.claude/agents/'*.md || "$f" == *'/.claude/agents/'*.md ]] && return 0
  [[ "$base" == 'AGENTS.md' || "$base" == 'CLAUDE.md' || "$base" == 'SKILL.md' ]] && return 0
  return 1
}

word_count() {
  local n
  n=$(wc -w <"$1" | tr -d ' ')
  ((n < 50)) && n=50
  echo "$n"
}

prose_view() {
  awk '
    /^[[:space:]]*(```|~~~)/ { fence = !fence; next }
    fence { next }
    /^[[:space:]]*>/ { next }
    {
      gsub(/`[^`]*`/, "")
      gsub(/"[^"]*"/, "")
      gsub(/“[^”]*”/, "")
      print
    }
  ' "$1" 2>/dev/null
}

classify_file() {
  local file="$1"
  local words tick_pairs path_hits flavor_hits
  if [[ ! -f "$file" ]]; then
    emit_row "$file" '—' 'SKIP' 'reason=missing'
    return 0
  fi
  words=$(word_count "$file")

  if is_signal1_path "$file"; then
    # shellcheck disable=SC2016 # intentional backticks in markdown table cells
    emit_row "$file" '≤3%' 'SKIP' 'author-time-disciplined path (signal 1); empirical baseline 3/3 reverted; use `--force` only for targeted sub-3% diff'
    return 0
  fi
  if grep -Fq 'Prose compression discipline' "$file" 2>/dev/null; then
    # shellcheck disable=SC2016 # intentional backticks in markdown table cells
    emit_row "$file" '≤3%' 'SKIP' 'author-time-disciplined; signal 4 cite; empirical baseline 3/3 reverted; use `--force` only for targeted sub-3% diff'
    return 0
  fi

  tick_pairs=$(grep -o '`' "$file" 2>/dev/null | wc -l | tr -d ' ')
  tick_pairs=$((tick_pairs / 2))
  path_hits=$(grep -Eo '(@[a-z][a-z0-9._/-]+\.(md|cs|sh|json|yaml)|@[A-Za-z0-9._/-]+|[a-z][a-z0-9._/-]+\.(md|cs|sh|json|yaml))' "$file" 2>/dev/null | wc -l | tr -d ' ')
  local prose prose_words
  prose="$(prose_view "$file")"
  flavor_hits=$(printf '%s\n' "$prose" | grep -oiwE "$FLAVOR_RE" | wc -l | tr -d ' ')
  prose_words=$(printf '%s\n' "$prose" | wc -w | tr -d ' ')
  ((prose_words < 50)) && prose_words=50

  local tick_dens path_dens flavor_dens
  tick_dens=$((tick_pairs * 1000 / words))
  path_dens=$((path_hits * 1000 / words))
  flavor_dens=$((flavor_hits * 1000 / prose_words))

  if [[ "$flavor_dens" -lt 5 ]]; then
    emit_row "$file" '≤3%' 'SKIP' "flavor-token density $flavor_dens/kw < 5; disciplined-by-authorship; empirical baseline 9/9 reverted at 0.02-0.4%"
    return 0
  fi
  if [[ "$tick_dens" -gt 10 || "$path_dens" -gt 8 ]]; then
    emit_row "$file" '3-7%' 'UNCERTAIN' "inline-code density $tick_dens/kw AND/OR cross-ref density $path_dens/kw; flavor band narrow"
    return 0
  fi
  local cuts='filler/hedging; articles kept (compress_articles: keep)'
  [[ "$ARTICLES" == cut ]] && cuts='filler/hedging/articles'
  emit_row "$file" '5-15%' 'COMPRESS' "verbose-prose baseline; expected flavor cuts on $cuts"
}

LOADED_EXCLUDE_ROOT=""
target_is_excluded() {
  local target="$1" dir="" root=""
  if [[ "$target" == */* ]]; then
    dir="${target%/*}"
  else
    dir="."
  fi
  [[ -d "$dir" ]] || dir="."
  root="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null | tr -d '\r' || true)"
  if [[ -z "$root" ]]; then
    return 1
  fi
  if [[ "$root" != "$LOADED_EXCLUDE_ROOT" ]]; then
    exclude_paths_load "$root"
    LOADED_EXCLUDE_ROOT="$root"
  fi
  exclude_paths_is_excluded "$target"
}

printf '| target | expected_yield_pct | classify | reason |\n'
printf '|---|---|---|---|\n'

skips=0 compress=0 uncertain=0
mapfile -t SORTED < <(printf '%s\n' "${TARGETS[@]}" | LC_ALL=C sort -u)
for f in "${SORTED[@]}"; do
  if target_is_excluded "$f"; then
    continue
  fi
  row="$(classify_file "$f")"
  printf '%s\n' "$row"
  case "$row" in
    *'| SKIP |'*) skips=$((skips + 1)) ;;
    *'| COMPRESS |'*) compress=$((compress + 1)) ;;
    *'| UNCERTAIN |'*) uncertain=$((uncertain + 1)) ;;
    *) ;;
  esac
done
printf '\nTotal: %s skips, %s compress-recommended, %s uncertain\n' "$skips" "$compress" "$uncertain"
exit 0
