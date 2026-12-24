#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/imports.sh
source "$SCRIPT_DIR/lib/imports.sh"
# shellcheck source=lib/rule-scope.sh
source "$SCRIPT_DIR/lib/rule-scope.sh"
# shellcheck source=lib/agents-md.sh
source "$SCRIPT_DIR/lib/agents-md.sh"

usage() {
  cat <<'EOF'
instruction-load-stats.sh — size of the instruction layer as Claude Code loads it.

Usage: instruction-load-stats.sh (--lines|--bytes) [--file <path>]
       instruction-load-stats.sh (--tokens|--breakdown|--help)

  --lines       non-blank loaded lines of one root file with its @imports expanded
  --bytes       loaded bytes of that file with its @imports expanded
  --file <p>    the root file (default: CLAUDE.md, else .claude/CLAUDE.md, else the
                first AGENTS.md nothing displaces)
  --tokens      estimated tokens (bytes / 4) of the whole always-loaded set
  --breakdown   one TSV row per loaded file: status, lines, bytes, path; then TOTAL
  --help        this message

Block-level HTML comments are stripped before counting; comments inside fenced
code are kept. Imports follow the memory doc: relative to the importing file,
four hops deep, code spans and fences skipped. An import outside the repository,
or a project rule linked from outside it, is listed as external and not counted:
it loads only once external imports are approved. Stat modes print one integer,
exit 0.
EOF
}

mode=""
file_arg=""
while (($# > 0)); do
  case "$1" in
    --lines | --bytes | --tokens | --breakdown) mode="$1" ;;
    --file)
      shift
      file_arg="${1:-}"
      ;;
    --help | -h)
      usage
      exit 0
      ;;
    *)
      usage >&2
      exit 2
      ;;
  esac
  shift
done
[[ -n "$mode" ]] || {
  usage >&2
  exit 2
}

[[ -f "$file_arg" ]] && file_arg="$(il_realpath "$file_arg")"
repo_root=$(git rev-parse --show-toplevel 2>/dev/null | tr -d '\r')
[[ -n "$repo_root" ]] || repo_root="$PWD"
cd "$repo_root" || exit 2
PROJECT_ROOT="$(il_realpath "$repo_root")"
IL_ROOT="$PROJECT_ROOT"

loaded_content() {
  tr -d '\r' <"$1" | LC_ALL=C awk "$(<"$SCRIPT_DIR/lib/uncomment.awk")"'
    incomment {
      pending = pending $0 "\n"
      close_at = index($0, "-->")
      if (close_at == 0) next
      incomment = 0; pending = ""
      print uncomment(substr($0, close_at + 3))
      next
    }
    /^[[:space:]]*```/ { fence = !fence; print; next }
    fence { print; next }
    /^[[:space:]]*<!--/ { print uncomment($0); next }
    { print }
    END { printf "%s", pending }
  '
}

count_lines() { loaded_content "$1" | grep -c '[^[:space:]]'; }
count_bytes() { loaded_content "$1" | wc -c; }

scope_roots() {
  local scope="$1" base="$2" f
  if [[ "$scope" == "project" ]]; then
    for f in CLAUDE.md .claude/CLAUDE.md CLAUDE.local.md; do
      [[ -f "$f" ]] && printf '%s\t%s\n' "$scope" "$f"
    done
    while IFS= read -r agents_file; do
      [[ -n "$agents_file" ]] && printf '%s\t%s\n' "$scope" "$agents_file"
    done < <(agents_md_native_files)
  else
    [[ -f "$base/CLAUDE.md" ]] && printf '%s\t%s\n' "$scope" "$base/CLAUDE.md"
  fi
  [[ -d "$base/rules" ]] || return 0
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    rule_frontmatter_declares "$f" paths || printf '%s\t%s\n' "$scope" "$f"
  done < <(rule_files "$base/rules")
}

USER_DIR="${CLAUDE_CONFIG_DIR:-${HOME:-}/.claude}"

always_loaded_roots() {
  scope_roots project .claude
  [[ -n "${CLAUDE_CONFIG_DIR:-}${HOME:-}" && -d "$USER_DIR" ]] || return 0
  scope_roots user "$USER_DIR"
}

relpath() {
  local p="$1"
  [[ "$p" == "$PROJECT_ROOT"/* ]] && p="${p#"$PROJECT_ROOT"/}"
  printf '%s' "$p"
}

if [[ "$mode" == "--lines" || "$mode" == "--bytes" ]]; then
  target="${file_arg:-$(agents_md_root_file)}"
  if [[ -z "$target" || ! -f "$target" ]]; then
    echo 0
    exit 0
  fi
  user_root="$(il_realpath "$USER_DIR")"
  [[ "$target" == "$PROJECT_ROOT"/* || "$target" != "$user_root"/* ]] || IL_ROOT="$user_root"
  total=0
  while IFS=$'\t' read -r status path; do
    [[ "$status" == root || "$status" == import ]] || continue
    if [[ "$mode" == "--lines" ]]; then n=$(count_lines "$path"); else n=$(count_bytes "$path"); fi
    total=$((total + n))
  done < <(il_walk "$target")
  printf '%s\n' "$total"
  exit 0
fi

roots="$(always_loaded_roots)"
declare -A walks=() counted=()
while IFS= read -r root; do
  [[ -z "$root" ]] || walks[$root]=pending
done <<<"$roots"

rules_as_listed() { find -L "$1/rules" -name '*.md' -type f 2>/dev/null; }

walk_sharing_loaded() {
  local scope="$1" root key status path IL_ROOT="$2" IL_LOADED="|"
  while IFS= read -r root; do
    key="$scope"$'\t'"$root"
    [[ -n "${walks[$key]:-}" ]] || continue
    walks[$key]="$(il_walk "$root")"
    while IFS=$'\t' read -r status path; do
      [[ "$status" == root || "$status" == import ]] && IL_LOADED+="$path|"
    done <<<"${walks[$key]}"
  done
}

walk_sharing_loaded project "$PROJECT_ROOT" < <(
  printf '%s\n' CLAUDE.md .claude/CLAUDE.md
  rules_as_listed .claude
  echo CLAUDE.local.md
)
walk_sharing_loaded project "$PROJECT_ROOT" < <(printf '%s\n' AGENTS.md .claude/AGENTS.md)
walk_sharing_loaded user "$(il_realpath "$USER_DIR")" < <(
  printf '%s\n' "$USER_DIR/CLAUDE.md"
  rules_as_listed "$USER_DIR"
)

rows=()
row_keys=()
lines_total=0
bytes_total=0
while IFS=$'\t' read -r scope root; do
  [[ -n "$root" ]] || continue
  walk="$scope"$'\t'"$root"
  while IFS=$'\t' read -r status path; do
    [[ -n "$path" ]] || continue
    [[ "$status" == root && "$root" == .claude/rules/* && "$path" != "$PROJECT_ROOT"/* ]] && status=external
    key="$status $path" l=0 b=0
    [[ "$status" == root || "$status" == import ]] && key="$path"
    [[ -n "${counted[$key]:-}" ]] && continue
    counted[$key]=1
    if [[ "$key" == "$path" ]]; then
      [[ "$mode" == "--breakdown" ]] && l=$(count_lines "$path")
      b=$(count_bytes "$path")
    fi
    bytes_total=$((bytes_total + b))
    lines_total=$((lines_total + l))
    [[ "$mode" == "--breakdown" ]] || continue
    rows+=("$(printf '%s\t%s\t%s\t%s\t%s' "$scope" "$status" "$l" "$b" "$(relpath "$path")")")
    row_keys+=("$key")
  done <<<"${walks[$walk]}"
done <<<"$roots"

tokens=$((bytes_total / 4))
if [[ "$mode" == "--tokens" ]]; then
  printf '%s\n' "$tokens"
  exit 0
fi

printf 'scope\tstatus\tlines\tbytes\tpath\n'
for i in "${!rows[@]}"; do
  [[ "${row_keys[i]}" == "depth "* && -n "${counted[${row_keys[i]#depth }]:-}" ]] && continue
  printf '%s\n' "${rows[i]}"
done
printf 'TOTAL\t%s\t%s\t~%s tokens (bytes/4, estimate)\n' "$lines_total" "$bytes_total" "$tokens"
exit 0
