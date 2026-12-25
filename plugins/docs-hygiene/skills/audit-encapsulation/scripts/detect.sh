#!/usr/bin/env bash
# Exit: 0 no candidates, 1 candidates exist, 2 environment error.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/docs-hygiene/lib/exclude-paths.sh
source "${SCRIPT_DIR%/*/*/*}/lib/exclude-paths.sh"
# shellcheck source=plugins/docs-hygiene/lib/lexical-path.sh
source "${SCRIPT_DIR%/*/*/*}/lib/lexical-path.sh"

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null | tr -d '\r' || pwd)"
cd "$REPO_ROOT"

INCLUDE_SKILLS=0
APPLY_FILTERS=0
ALLOWLIST_FILE=""
ALLOWLIST_EXPLICIT=0
while [[ $# -gt 0 ]]; do
  arg="$1"
  shift
  case "$arg" in
    --include-skills) INCLUDE_SKILLS=1 ;;
    --apply-filters) APPLY_FILTERS=1 ;;
    --allowlist)
      if [[ $# -eq 0 ]]; then
        echo "audit-encapsulation/detect: --allowlist needs a file" >&2
        exit 2
      fi
      ALLOWLIST_FILE="$1"
      ALLOWLIST_EXPLICIT=1
      shift
      ;;
    --help | -h)
      cat <<'USAGE'
Usage: audit-encapsulation detect [--include-skills] [--apply-filters] [--allowlist <file>]

Enumerate candidate citations into private skill internals.
Output TSV: file, line, match-text.
Exit: 0 no candidates, 1 candidates exist, 2 environment error.

Exit 1 means candidates remain after mechanical filters — not adjudicated
violations. Classify via the skill filter taxonomy before gating. Do not
hard-gate CI on this exit code alone.

Matched path prefixes: .claude/skills/<X>/..., plugins/<plugin>/skills/<X>/...,
and relative forms (skills/<X>/... plugin-README short cites, plus ../-prefixed
cites whose lexical resolution lands on a private skill surface). Every text
file git lists (tracked or untracked, not ignored) is read, skipping
node_modules/, .claude/worktrees/ and (without --include-skills) .claude/skills/;
outside git the working directory is walked instead.

In a marketplace monorepo (plugins/ present), a file under plugins/<q>/ that
cites another plugin's skill folder is flagged for the skill root, a bare
SKILL.md, and the scripts/ entry surface, whether spelled as a path, a ../ path
or a github.com tree/blob or raw.githubusercontent.com URL. A cite inside the
same plugin stays legal. When .claude-plugin/marketplace.json names the
marketplace, <plugin>@<marketplace-id> outside an install recipe line is flagged.

  --include-skills    Include .claude/skills/ in scope (intra-skill self-citation review)
  --apply-filters     Drop self-citation and worktree path hits (mechanical filters only)
  --allowlist <file>  Rows of `path<TAB>reason` (path or dir/ prefix) the scan skips;
                      default docs/conventions/audit-encapsulation-allowlist.tsv

Paths matching exclude_paths in docs/conventions/docs-hygiene.yaml are dropped.
USAGE
      exit 0
      ;;
    *)
      echo "audit-encapsulation/detect: unknown arg '$arg'" >&2
      exit 2
      ;;
  esac
done

ALLOW_PATHS=()
if [[ "$ALLOWLIST_EXPLICIT" -eq 0 ]]; then
  if [[ -f "config/audit-encapsulation-allowlist.tsv" ]]; then
    ALLOWLIST_FILE="config/audit-encapsulation-allowlist.tsv"
  else
    ALLOWLIST_FILE="docs/conventions/audit-encapsulation-allowlist.tsv"
  fi
fi
if [[ -f "$ALLOWLIST_FILE" ]]; then
  allow_n=0
  while IFS= read -r allow_line || [[ -n "$allow_line" ]]; do
    allow_n=$((allow_n + 1))
    allow_line="${allow_line%$'\r'}"
    [[ -z "${allow_line//[[:space:]]/}" || "$allow_line" == '#'* ]] && continue
    allow_path="${allow_line%%$'\t'*}"
    allow_reason=""
    [[ "$allow_line" == *$'\t'* ]] && allow_reason="${allow_line#*$'\t'}"
    if [[ -z "$allow_path" || -z "${allow_reason//[[:space:]]/}" ]]; then
      echo "audit-encapsulation/detect: $ALLOWLIST_FILE:$allow_n needs a path and a reason, tab-separated" >&2
      exit 2
    fi
    ALLOW_PATHS+=("$allow_path")
  done <"$ALLOWLIST_FILE"
elif [[ "$ALLOWLIST_EXPLICIT" -eq 1 ]]; then
  echo "audit-encapsulation/detect: allowlist '$ALLOWLIST_FILE' not found" >&2
  exit 2
fi

is_allowlisted() {
  local file="$1" p
  for p in ${ALLOW_PATHS[@]+"${ALLOW_PATHS[@]}"}; do
    if [[ "$p" == */ ]]; then
      [[ "$file" == "$p"* ]] && return 0
    else
      [[ "$file" == "$p" ]] && return 0
    fi
  done
  return 1
}

list_candidate_files() {
  if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git ls-files -z --cached --others --exclude-standard
  else
    find . \( -name .git -o -name node_modules \) -prune -o -type f -print0
  fi
}

exclude_paths_load "$REPO_ROOT"

SCOPE_FILES=()
RAW_IN_SCOPE=0
while IFS= read -r -d '' f; do
  f="${f#./}"
  [[ -f "$f" ]] || continue
  case "$f" in
    node_modules/* | */node_modules/* | .git/* | .claude/worktrees/*) continue ;;
    .claude/skills/*) [[ "$INCLUDE_SKILLS" -eq 0 ]] && continue ;;
    *) ;;
  esac
  RAW_IN_SCOPE=$((RAW_IN_SCOPE + 1))
  # shellcheck disable=SC2310 # false-positive: the return value is the answer, so set -e must not act on it
  exclude_paths_is_excluded "$f" && continue
  SCOPE_FILES+=("$f")
done < <(list_candidate_files)

if [[ ${#SCOPE_FILES[@]} -eq 0 ]]; then
  if ((RAW_IN_SCOPE > 0)); then
    if [[ "$APPLY_FILTERS" -eq 1 ]]; then
      printf 'Summary: raw=0 mech-filtered=0 candidates=0\n' >&2
    fi
    exit 0
  fi
  echo "audit-encapsulation: no in-scope files present" >&2
  exit 2
fi

SCOPE_LIST="$(mktemp)"
printf '%s\0' "${SCOPE_FILES[@]}" >"$SCOPE_LIST"

PATTERN='\.claude/skills/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/|\.claude/skills/[A-Za-z0-9_.-]+/SKILL\.md#|\.claude/skills/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+\.schema\.json|plugins/[A-Za-z0-9_.-]+/skills/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/|plugins/[A-Za-z0-9_.-]+/skills/[A-Za-z0-9_.-]+/SKILL\.md#|plugins/[A-Za-z0-9_.-]+/skills/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+\.schema\.json|skills/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/|skills/[A-Za-z0-9_.-]+/SKILL\.md#|skills/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+\.schema\.json'

SCRIPTS_RE='^(\.claude/skills/[A-Za-z0-9_.-]+/scripts/|plugins/[A-Za-z0-9_.-]+/skills/[A-Za-z0-9_.-]+/scripts/|skills/[A-Za-z0-9_.-]+/scripts/)'

RESOLVED=""
resolve_from() {
  local dir="."
  [[ "$1" == */* ]] && dir="${1%/*}"
  lexical_resolve_to RESOLVED "$dir/$2"
}

is_private_skill_path() {
  local p="$1"
  [[ "$p" =~ ^(\.claude/skills/|plugins/[^/]+/skills/)[A-Za-z0-9_.-]+/scripts(/|$) ]] && return 1
  [[ "$p" =~ ^(\.claude/skills/|plugins/[^/]+/skills/)[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+(/|$) ]] && return 0
  [[ "$p" =~ ^(\.claude/skills/|plugins/[^/]+/skills/)[A-Za-z0-9_.-]+/SKILL\.md# ]] && return 0
  [[ "$p" =~ ^(\.claude/skills/|plugins/[^/]+/skills/)[A-Za-z0-9_.-]+/[^/]+\.schema\.json ]] && return 0
  return 1
}

RECOVERED=""
recover_dotdot_prefix() {
  local file="$1" line_no="$2" text="$3" src before
  RECOVERED="$text"
  [[ "$text" == ../* ]] && return 0
  src="$(sed -n "${line_no}p" "$file" 2>/dev/null || true)"
  [[ -n "$src" && "$src" == *"$text"* ]] || return 1
  before="${src%%"$text"*}"
  if [[ "$before" =~ ((\.\./)+([A-Za-z0-9_.-]+/)*)$ ]]; then
    RECOVERED="${BASH_REMATCH[1]}$text"
    return 0
  fi
  return 1
}

resolves_into_self() {
  # shellcheck disable=SC2310 # false-positive: the return value is the answer, so set -e must not act on it
  recover_dotdot_prefix "$1" "$2" "$3" || return 0
  # shellcheck disable=SC2310 # false-positive: the return value is the answer, so set -e must not act on it
  resolve_from "$1" "$RECOVERED" || return 1
  [[ "$RESOLVED" == "$4"* ]]
}

CROSS_TARGET=""
is_cross_plugin_cite() {
  local file="$1" line_no="$2" text="$3" own
  [[ "$file" =~ ^plugins/([^/]+)/ ]] || return 1
  own="${BASH_REMATCH[1]}"
  CROSS_TARGET="$text"
  if [[ "$text" != plugins/* ]]; then
    # shellcheck disable=SC2310 # false-positive: the return value is the answer, so set -e must not act on it
    recover_dotdot_prefix "$file" "$line_no" "$text" || return 1
    # shellcheck disable=SC2310 # false-positive: the return value is the answer, so set -e must not act on it
    resolve_from "$file" "$RECOVERED" || return 1
    CROSS_TARGET="$RESOLVED"
  fi
  [[ "$CROSS_TARGET" =~ ^plugins/([^/]+)/skills/ && "${BASH_REMATCH[1]}" != "$own" ]]
}

is_cross_plugin_surface() {
  [[ "$3" == *'#' ]] && return 1
  # shellcheck disable=SC2310 # false-positive: the return value is the answer, so set -e must not act on it
  is_cross_plugin_cite "$@" || return 1
  [[ "$CROSS_TARGET" =~ ^plugins/[^/]+/skills/[^/]+(/SKILL\.md)?$ ]]
}

is_mechanically_legal() {
  local file="$1" line_no="$2" text="$3" self self_root
  if [[ "$file" =~ ^\.claude/skills/([^/]+)/ ]]; then
    self="${BASH_REMATCH[1]}"
    self_root=".claude/skills/${self}/"
    [[ "$text" == *"$self_root"* ]] && return 0
  elif [[ "$file" =~ ^(plugins/[^/]+)/skills/([^/]+)/ ]]; then
    self="${BASH_REMATCH[2]}"
    self_root="${BASH_REMATCH[1]}/skills/${self}/"
    [[ "$text" == "$self_root"* || "$text" == *"/$self_root"* ]] && return 0
  else
    [[ "$file" == *".worktrees/"* || "$text" == *".worktrees/"* ||
      "$file" == *".claude/worktrees/"* || "$text" == *".claude/worktrees/"* ||
      "$file" == *".git/worktrees/"* || "$text" == *".git/worktrees/"* ]]
    return
  fi
  [[ "$text" == "skills/${self}/"* || "$text" == ../* ]] || return 1
  resolves_into_self "$file" "$line_no" "$text" "$self_root"
}

split_hit() {
  line_no="${1%%:*}"
  text="${1#*:}"
}

HIT_FILES=()
HIT_LINES=()
HIT_TEXTS=()
HIT_KEYS=$'\n'
record_hit() {
  HIT_FILES+=("$file")
  HIT_LINES+=("$line_no")
  HIT_TEXTS+=("$text")
  HIT_KEYS+="$file:$line_no"$'\n'
}

trap 'rm -f "$SCOPE_LIST"' EXIT

scan_scope() {
  xargs -0 grep -EHnoI --null -e "$1" -- <"$SCOPE_LIST" 2>/dev/null || true
}

while IFS= read -r -d '' file && IFS= read -r hit; do
  split_hit "$hit"
  # shellcheck disable=SC2310 # false-positive: the return value is the answer, so set -e must not act on it
  if [[ "$text" =~ $SCRIPTS_RE ]] && ! is_cross_plugin_cite "$file" "$line_no" "$text"; then
    continue
  fi
  record_hit
done < <(scan_scope "$PATTERN")

CROSS_PATTERN='plugins/[A-Za-z0-9_.-]+/skills/[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)*#?|(\.\./)+([A-Za-z0-9_.-]+/)*skills/[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)*#?'
while IFS= read -r -d '' file && IFS= read -r hit; do
  split_hit "$hit"
  text="${text%"${text##*[!.]}"}"
  # shellcheck disable=SC2310 # false-positive: the return value is the answer, so set -e must not act on it
  is_cross_plugin_surface "$file" "$line_no" "$text" || continue
  record_hit
done < <(scan_scope "$CROSS_PATTERN")

MARKETPLACE_ID=""
if [[ -f .claude-plugin/marketplace.json ]]; then
  MARKETPLACE_ID="$(sed -n 's/^[[:space:]]*"name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' \
    .claude-plugin/marketplace.json | head -n 1 || true)"
  [[ "$MARKETPLACE_ID" =~ ^[A-Za-z0-9_.-]+$ ]] || MARKETPLACE_ID=""
fi
if [[ -n "$MARKETPLACE_ID" ]]; then
  ID_ESCAPED="${MARKETPLACE_ID//./\\.}"
  RECIPE_RE='plugin[[:space:]]+(install|uninstall|update|enable|disable)'
  while IFS= read -r -d '' file && IFS= read -r hit; do
    split_hit "$hit"
    [[ "$text" =~ [^A-Za-z0-9_.-]$ ]] && text="${text%?}"
    text="${text%"${text##*[!.]}"}"
    src="$(sed -n "${line_no}p" "$file" 2>/dev/null || true)"
    [[ "$src" =~ $RECIPE_RE ]] && continue
    record_hit
  done < <(scan_scope "[A-Za-z0-9_.-]+@${ID_ESCAPED}\\.?([^A-Za-z0-9_.-]|\$)")
fi

DOTDOT_PATTERN='(\.\./)+([A-Za-z0-9_.-]+/)+([A-Za-z0-9_.-]+/|SKILL\.md#|[A-Za-z0-9_.-]+\.schema\.json)'
while IFS= read -r -d '' file && IFS= read -r hit; do
  split_hit "$hit"
  [[ "$text" == *"/skills/"* ]] && continue
  # shellcheck disable=SC2310 # false-positive: the return value is the answer, so set -e must not act on it
  resolve_from "$file" "$text" || continue
  # shellcheck disable=SC2310 # false-positive: the return value is the answer, so set -e must not act on it
  is_private_skill_path "$RESOLVED" || continue
  record_hit
done < <(scan_scope "$DOTDOT_PATTERN")

ANCHOR_PATTERN='((\.\./)+|plugins/[A-Za-z0-9_.-]+/|\.claude/)?([A-Za-z0-9_.-]+/)*skills/[A-Za-z0-9_.-]+/([A-Za-z0-9_.-]+/)*[A-Za-z0-9_.-]+\.md#[A-Za-z0-9_-]+'
while IFS= read -r -d '' file && IFS= read -r hit; do
  split_hit "$hit"
  [[ "$HIT_KEYS" == *$'\n'"$file:$line_no"$'\n'* ]] && continue
  target="${text%%#*}"
  if [[ "$target" != plugins/* && "$target" != .claude/* ]]; then
    # shellcheck disable=SC2310 # false-positive: the return value is the answer, so set -e must not act on it
    resolve_from "$file" "$target" || continue
    target="$RESOLVED"
  fi
  [[ "$target" =~ ^((\.claude/skills/|plugins/[^/]+/skills/)[A-Za-z0-9_.-]+/) ]] || continue
  [[ "$file" == "${BASH_REMATCH[1]}"* ]] && continue
  record_hit
done < <(scan_scope "$ANCHOR_PATTERN")

raw=0
candidates=0
for ((i = 0; i < ${#HIT_FILES[@]}; i++)); do
  file="${HIT_FILES[i]}" line_no="${HIT_LINES[i]}" text="${HIT_TEXTS[i]}"
  # shellcheck disable=SC2310 # false-positive: the return value is the answer, so set -e must not act on it
  is_allowlisted "$file" && continue
  raw=$((raw + 1))
  # shellcheck disable=SC2310 # false-positive: the return value is the answer, so set -e must not act on it
  if [[ "$APPLY_FILTERS" -eq 1 ]] && is_mechanically_legal "$file" "$line_no" "$text"; then
    continue
  fi
  candidates=$((candidates + 1))
  printf '%s\t%s\t%s\n' "$file" "$line_no" "$text"
done

if [[ "$APPLY_FILTERS" -eq 1 ]]; then
  printf 'Summary: raw=%s mech-filtered=%s candidates=%s\n' \
    "$raw" "$((raw - candidates))" "$candidates" >&2
fi

exit "$((candidates > 0))"
