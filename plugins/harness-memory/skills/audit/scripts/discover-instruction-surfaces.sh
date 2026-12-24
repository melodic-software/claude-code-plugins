#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/agents-md.sh
source "$SCRIPT_DIR/lib/agents-md.sh"
# shellcheck source=lib/rule-scope.sh
source "$SCRIPT_DIR/lib/rule-scope.sh"

SCOPE_FILTER="all"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help | -h)
      cat <<'EOF'
discover-instruction-surfaces.sh — list in-scope CLAUDE.md and rules files with their scope tag.

Usage: discover-instruction-surfaces.sh [--scope project|user|all] [--help]

Emits one TAB-separated record per file: <scope> <kind> <path>

  scope   project  — CLAUDE.md / .claude/CLAUDE.md / CLAUDE.local.md / AGENTS.md /
                     .claude/AGENTS.md at the current root, and .claude/rules/*.md
          user     — ${CLAUDE_CONFIG_DIR:-$HOME/.claude}/CLAUDE.md and .../rules/*.md
          both     — one physical file both layers reach (a repo rooted at ~, or one
                     rooted at ~/.claude itself). Emitted once, not twice.
  kind    claude-md | claude-local-md | agents-md | rule

An AGENTS.md is emitted only where Claude Code reads it as the project instructions: no
CLAUDE.md, .claude/CLAUDE.md or CLAUDE.local.md in the root or any directory above it to
displace it (the user root's own ~/.claude/CLAUDE.md does not count). Both AGENTS.md
and .claude/AGENTS.md load at session start, so each existing file gets its own row. Under
a one-line `@AGENTS.md` shim the CLAUDE.md row already covers that content, so the shim
emits one row, not two.

User-scope files load in EVERY session regardless of where the session starts, so they are
in audit scope. They are tagged so project-scoped criteria (C9) can skip them rather than
reporting a repo-scoped finding against a personal file.

Always exits 0. A surface that does not exist is simply not emitted.
EOF
      exit 0
      ;;
    --scope)
      shift
      SCOPE_FILTER="${1:-all}"
      ;;
    *)
      printf 'discover-instruction-surfaces.sh: unknown argument: %s\n' "$1" >&2
      exit 0
      ;;
  esac
  shift
done

emit() {
  local scope="$1" kind="$2" path="$3"
  case "$SCOPE_FILTER" in
    all | "$scope") ;;
    *) [[ "$scope" == "both" ]] || return 0 ;;
  esac
  printf '%s\t%s\t%s\n' "$scope" "$kind" "$path"
}

emit_rules() {
  local rules_dir="$1" scope="$2"
  while IFS= read -r rule; do
    [[ -n "$rule" ]] && emit "$scope" rule "$rule"
  done < <(rule_files "$rules_dir")
}

canon_dir() {
  [[ -d "$1" ]] || return 0
  (cd "$1" 2>/dev/null && pwd -P) || true
}

canon_file() {
  [[ -f "$1" ]] || return 0
  local d
  d="$(canon_dir "$(dirname "$1")")"
  [[ -n "$d" ]] || return 0
  printf '%s/%s' "$d" "$(basename "$1")"
}

config_root="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"

proj_rules_canon="$(canon_dir ".claude/rules")"
proj_rule_scope=project
if [[ -n "$proj_rules_canon" && "$proj_rules_canon" == "$(canon_dir "$config_root/rules")" ]]; then
  proj_rule_scope=both
fi

proj_md_canon="$(canon_file "CLAUDE.md")"
proj_md_scope=project
if [[ -n "$proj_md_canon" && "$proj_md_canon" == "$(canon_file "$config_root/CLAUDE.md")" ]]; then
  proj_md_scope=both
fi

if [[ -f "CLAUDE.md" ]]; then
  emit "$proj_md_scope" claude-md "CLAUDE.md"
fi
if [[ -f ".claude/CLAUDE.md" && "$(canon_file ".claude/CLAUDE.md")" != "$(canon_file "$config_root/CLAUDE.md")" ]]; then
  emit project claude-md ".claude/CLAUDE.md"
fi
[[ -f "CLAUDE.local.md" ]] && emit project claude-local-md "CLAUDE.local.md"
while IFS= read -r agents_file; do
  [[ -n "$agents_file" ]] && emit project agents-md "$agents_file"
done < <(agents_md_native_files)

if [[ -d ".claude/rules" ]]; then
  emit_rules ".claude/rules" "$proj_rule_scope"
fi

if [[ -d "$config_root" ]]; then
  if [[ -f "$config_root/CLAUDE.md" && "$proj_md_scope" != both ]]; then
    emit user claude-md "$config_root/CLAUDE.md"
  fi

  if [[ -d "$config_root/rules" && "$proj_rule_scope" != both ]]; then
    emit_rules "$config_root/rules" user
  fi
fi

exit 0
