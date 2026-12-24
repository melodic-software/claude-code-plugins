#!/usr/bin/env bash
# Exit: 0 facts emitted (including zero facts), 2 usage/environment error.
set -euo pipefail
shopt -s inherit_errexit

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/docs-hygiene/lib/lexical-path.sh
source "${SCRIPT_DIR%/*/*/*}/lib/lexical-path.sh"

usage() {
  cat <<'USAGE'
Usage: detect.sh <path> [<path> ...]

Emit progressive-disclosure facts for markdown files or directories.
Directories are scanned recursively for *.md (skipping node_modules, .git,
vendor, evals/fixtures, CHANGELOG.md). A directory containing SKILL.md is additionally
analyzed as a hub root (orphan spokes, spoke-to-spoke chains).
Exit: 0 facts emitted, 2 usage/environment error.
USAGE
}

if [[ $# -eq 0 ]]; then
  usage >&2
  exit 2
fi
if [[ "$1" == "--help" || "$1" == "-h" ]]; then
  usage
  exit 0
fi

collect() {
  local root="$1" f rel
  find "$root" -type f -name '*.md' | LC_ALL=C sort | while IFS= read -r f; do
    rel="${f#"$root"/}"
    case "$rel" in
      node_modules/* | */node_modules/* | .git/* | */.git/* | \
        vendor/* | */vendor/* | evals/fixtures/* | */evals/fixtures/* | \
        CHANGELOG.md | */CHANGELOG.md) continue ;;
      *) printf '%s\n' "$f" ;;
    esac
  done
}

TARGETS=()
TROOTS=()
HUB_ROOTS=()
for arg in "$@"; do
  if [[ -f "$arg" ]]; then
    TARGETS+=("$arg")
    TROOTS+=(".")
  elif [[ -d "$arg" ]]; then
    while IFS= read -r f; do
      TARGETS+=("$f")
      TROOTS+=("$arg")
    done < <(collect "$arg")
  else
    echo "detect.sh: no such file or directory: $arg" >&2
    exit 2
  fi
done

if [[ ${#TARGETS[@]} -eq 0 ]]; then
  printf 'summary\tfiles=0\tpointers=0\tunresolved=0\torphans=0\tchains=0\n'
  exit 0
fi

for t in "${TARGETS[@]}"; do
  if [[ "$(basename "$t")" == "SKILL.md" ]]; then
    HUB_ROOTS+=("$(dirname "$t")")
  fi
done

frontmatter() {
  awk 'NR==1 && $0!="---" {exit} NR==1 {inside=1; next}
       inside && $0=="---" {exit} inside {print}' "$1"
}

classify_tier() {
  local path="$1" rel="$2" base fm repo_root
  base="$(basename "$path")"
  case "$base" in
    CLAUDE.md | CLAUDE.local.md | AGENTS.md | MEMORY.md)
      repo_root=no
      [[ "$base" == MEMORY.md ]] || repo_root="$(at_repo_root "$path")"
      if [[ "$rel" == "$base" || "$repo_root" == yes ]]; then
        printf 'always'
      else
        printf 'invocation'
      fi
      return
      ;;
    SKILL.md)
      printf 'invocation'
      return
      ;;
    *) ;;
  esac
  case "$path" in
    */.claude/rules/*.md | .claude/rules/*.md)
      fm="$(frontmatter "$path")"
      if grep -Eq '^[[:space:]]*paths[[:space:]]*:' <<<"$fm"; then
        printf 'invocation'
      else
        printf 'always'
      fi
      return
      ;;
    */.claude/agents/*.md | .claude/agents/*.md | */agents/*.md | \
      */.claude/commands/*.md | .claude/commands/*.md | */commands/*.md)
      printf 'invocation'
      return
      ;;
    */context/*.md | */reference/*.md | */references/*.md | */docs/*.md | docs/*.md)
      printf 'on-demand'
      return
      ;;
    *) ;;
  esac
  printf 'unknown'
}

at_repo_root() {
  local dir
  dir="$(dirname "$1")"
  if [[ "$dir" == "." ]]; then
    dir="$PWD"
  fi
  if [[ -e "$dir/.git" ]]; then
    printf 'yes'
  else
    printf 'no'
  fi
}

has_toc() {
  local n
  n="$(head -40 "$1" 2>/dev/null | grep -o '](#' | wc -l | tr -d '[:space:]')" || true
  [[ "${n:-0}" -ge 3 ]] && printf 'yes' || printf 'no'
}

md_links() {
  local ln target ctx
  { grep -n -o '\][(][^)#][^)]*[)]' "$1" 2>/dev/null || true; } |
    sed -E 's/^([0-9]+):\]\(([^)]*)\)$/\1\t\2/' |
    while IFS=$'\t' read -r ln target; do
      target="${target%%#*}"
      case "$target" in
        http://* | https://* | mailto:*) continue ;;
        *.md) ;;
        *) continue ;;
      esac
      ctx=""
      # shellcheck disable=SC2310 # false-positive: an unreadable excerpt still leaves the link to report
      [[ "${2:-}" == no-ctx ]] || ctx="$(line_ctx "$1" "$ln")" || :
      printf '%s\t%s\tlink\t%s\n' "$ln" "$target" "$ctx"
    done
}

line_ctx() {
  sed -n "${2}p" "$1" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' | cut -c1-160
}

backtick_paths() {
  local hit ln span target ctx
  # shellcheck disable=SC2016  # literal backticks are the matched delimiters
  { grep -n -oE '`[^`[:space:]]+`' "$1" 2>/dev/null || true; } |
    while IFS= read -r hit; do
      ln="${hit%%:*}"
      span="${hit#*:}"
      span="${span//\`/}"
      target="${span%%#*}"
      case "${target#\$\{CLAUDE_[A-Z_]*\}/}" in
        /* | *[!A-Za-z0-9._+/-]*) continue ;;
        */*.md) ;;
        *) continue ;;
      esac
      ctx=""
      # shellcheck disable=SC2310 # false-positive: an unreadable excerpt still leaves the link to report
      [[ "${2:-}" == no-ctx ]] || ctx="$(line_ctx "$1" "$ln")" || :
      printf '%s\t%s\ttick\t%s\n' "$ln" "$target" "$ctx"
    done
}

ancestor_with() {
  local d="$1" rel=''
  [[ "$d" == /* ]] || {
    rel=1
    d="$PWD/$d"
  }
  while :; do
    if [[ -e "$d/$2" ]]; then
      if [[ -n "$rel" && "$d" == "$PWD"* ]]; then
        d="${d#"$PWD"}"
        d="${d#/}"
        d="${d:-.}"
      fi
      printf '%s' "$d"
      return 0
    fi
    [[ -z "$d" || "$d" == / ]] && return 1
    d="${d%/*}"
  done
}

pointer_paths() {
  local dir="$1" target="$2" kind="$3" rest base
  case "$target" in
    \$\{CLAUDE_*\}/*)
      rest="${target#*\}/}"
      # shellcheck disable=SC2016,SC2310  # literal-token patterns; a missing root is not fatal
      case "$target" in
        '${CLAUDE_PLUGIN_ROOT}/'*) base="$(ancestor_with "$dir" .claude-plugin/plugin.json)" || : ;;
        '${CLAUDE_SKILL_DIR}/'*) base="$(ancestor_with "$dir" SKILL.md)" || : ;;
        '${CLAUDE_PROJECT_DIR}/'*) base="$(ancestor_with "$dir" .git)" || : ;;
        *) return 0 ;;
      esac
      if [[ -n "$base" ]]; then printf '%s\n' "$base/$rest"; else printf '%s\n' "$dir/$target"; fi
      ;;
    *)
      printf '%s\n' "$dir/$target"
      [[ "$kind" == tick ]] || return 0
      for rest in SKILL.md .claude-plugin/plugin.json .git; do
        # shellcheck disable=SC2310 # false-positive: the return value is the answer, so set -e must not act on it
        base="$(ancestor_with "$dir" "$rest")" && printf '%s\n' "$base/$target"
      done
      ;;
  esac
  return 0
}

any_file_exists() {
  local p
  while IFS= read -r p; do
    [[ -f "$p" ]] && return 0
  done <<<"$1"
  return 1
}

FILE_RECORDS="$(mktemp)"
POINTER_RECORDS="$(mktemp)"
CHAIN_RECORDS="$(mktemp)"
ORPHAN_RECORDS="$(mktemp)"
trap 'rm -f "$FILE_RECORDS" "$POINTER_RECORDS" "$CHAIN_RECORDS" "$ORPHAN_RECORDS"' EXIT

declare -A seen_files=() seen_ptr=() reached=()
pointers=0
unresolved=0
for i in "${!TARGETS[@]}"; do
  f="${TARGETS[$i]}"
  root="${TROOTS[$i]}"
  [[ -n "${seen_files[$f]:-}" ]] && continue
  seen_files[$f]=1

  rel="${f#"$root"/}"
  lines="$(wc -l <"$f" | tr -d '[:space:]')"
  words="$(wc -w <"$f" | tr -d '[:space:]')"
  h2="$(grep -c '^## ' "$f" 2>/dev/null || true)"
  tier="$(classify_tier "$f" "$rel")"
  toc="$(has_toc "$f")"
  printf 'file\t%s\tlines=%s\twords=%s\th2=%s\ttier=%s\ttoc=%s\n' \
    "$f" "$lines" "$words" "${h2:-0}" "$tier" "$toc" >>"$FILE_RECORDS"

  dir="$(dirname "$f")"
  seen_ptr=()
  while IFS=$'\t' read -r ln target kind ctx; do
    [[ -z "${target:-}" ]] && continue
    key="$ln"$'\t'"$target"
    [[ -n "${seen_ptr[$key]:-}" ]] && continue
    seen_ptr[$key]=1
    paths="$(pointer_paths "$dir" "$target" "$kind")"
    [[ -z "$paths" ]] && continue
    pointers=$((pointers + 1))
    # shellcheck disable=SC2310 # false-positive: the return value is the answer, so set -e must not act on it
    if any_file_exists "$paths"; then
      resolved='yes'
    else
      resolved='no'
      unresolved=$((unresolved + 1))
    fi
    printf 'pointer\t%s\t%s\t%s\tresolved=%s\tctx=%s\n' \
      "$f" "$ln" "$target" "$resolved" "$ctx" >>"$POINTER_RECORDS"
  done < <(
    md_links "$f"
    backtick_paths "$f"
  )
done

mapfile -t HUB_ROOTS < <(printf '%s\n' "${HUB_ROOTS[@]:-}" | grep -v '^$' | LC_ALL=C sort -u)

chains=0
orphans=0
ref_candidates() {
  {
    md_links "$1" no-ctx | cut -f2,3
    # shellcheck disable=SC2016  # literal backticks are the matched delimiters
    { grep -oE '`[^` ]+\.md`' "$1" 2>/dev/null || true; } | tr -d '`' | sed 's/$/\ttick/'
    backtick_paths "$1" no-ctx | cut -f2,3
  } | LC_ALL=C sort -u
}

for hub in "${HUB_ROOTS[@]:-}"; do
  [[ -n "$hub" && -f "$hub/SKILL.md" ]] || continue
  reached=(["$hub/SKILL.md"]=1)
  queue=("$hub/SKILL.md")
  while ((${#queue[@]})); do
    cur="${queue[0]}"
    queue=("${queue[@]:1}")
    curdir="$(dirname "$cur")"
    while IFS=$'\t' read -r cand kind; do
      [[ -z "$cand" ]] && continue
      while IFS= read -r raw; do
        # shellcheck disable=SC2310 # false-positive: the return value is the answer, so set -e must not act on it
        lexical_resolve_to t "$raw" || continue
        [[ -f "$t" ]] || continue
        case "$t" in
          "$hub"/*) ;;
          *) continue ;;
        esac
        if [[ -z "${reached[$t]:-}" ]]; then
          reached[$t]=1
          queue+=("$t")
        fi
      done < <(pointer_paths "$curdir" "$cand" "$kind")
    done < <(ref_candidates "$cur")
  done
  while IFS= read -r spoke; do
    rel="${spoke#"$hub"/}"
    case "$rel" in
      scripts/* | vendor/* | evals/* | node_modules/*) continue ;;
      *) ;;
    esac
    if [[ -z "${reached[$spoke]:-}" ]]; then
      printf 'orphan\t%s\thub=%s\n' "$spoke" "$hub" >>"$ORPHAN_RECORDS"
      orphans=$((orphans + 1))
    fi
    while IFS=$'\t' read -r ln target _ _; do
      [[ -z "${target:-}" ]] && continue
      chains=$((chains + 1))
      printf 'chain\t%s\t%s\t%s\n' "$spoke" "$ln" "$target" >>"$CHAIN_RECORDS"
    done < <(md_links "$spoke" no-ctx)
  done < <(find "$hub" -mindepth 2 -type f -name '*.md' | LC_ALL=C sort)
done

LC_ALL=C sort "$FILE_RECORDS"
LC_ALL=C sort "$POINTER_RECORDS"
LC_ALL=C sort "$ORPHAN_RECORDS"
LC_ALL=C sort "$CHAIN_RECORDS"
printf 'summary\tfiles=%s\tpointers=%s\tunresolved=%s\torphans=%s\tchains=%s\n' \
  "${#seen_files[@]}" "$pointers" "$unresolved" "$orphans" "$chains"
exit 0
