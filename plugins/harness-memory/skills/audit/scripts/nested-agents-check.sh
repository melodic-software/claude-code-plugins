#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/imports.sh
source "$SCRIPT_DIR/lib/imports.sh"
# shellcheck source=lib/agents-md.sh
source "$SCRIPT_DIR/lib/agents-md.sh"
# shellcheck source=lib/handoff.sh
source "$SCRIPT_DIR/lib/handoff.sh"
HANDOFF_SCRIPT="skills/audit/scripts/nested-agents-check.sh"

usage() {
  cat <<'EOF'
nested-agents-check.sh — flag a tracked nested AGENTS.md that a CLAUDE.md blocks
and no CLAUDE.md imports.

Usage: nested-agents-check.sh [--repo <dir>] [--count|--check|--json] [--unattended]

  (no arg)      print one FAIL line per unwired nested AGENTS.md; exit 0
  --count       print the integer finding count only; exit 0
  --check       print the findings; exit 1 when there is at least one
  --json        print one candidate-handoff/v1 envelope; exit 0
  --repo <dir>  read the repository containing <dir> (default: the current directory)
  --unattended  strictly read-only, never prompts
  --help        this message

Blocked = a CLAUDE.md, .claude/CLAUDE.md or CLAUDE.local.md in its own
directory or any directory above it; Claude Code reads those instead of the
AGENTS.md. Wired = one of them is the AGENTS.md (symlink) or imports it within
four hops. A nested AGENTS.md nothing blocks is read directly and is not a
finding. Root-level AGENTS.md, the .claude, .codex, .cursor, .gemini,
.github, node_modules, vendor, and .git trees, their chezmoi source trees
(dot_claude, private_dot_claude, and so on), and test-data trees (fixtures,
__fixtures__, evals, testdata) are not examined. With --json, a directory
outside any git repository, or a git index that cannot be read, is a gaps[]
entry, not an error; without --json, an unreadable index exits 1.
EOF
}

mode="report"
repo=""
while (($#)); do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --count | --check | --json)
      [[ "$mode" == "report" || "$mode" == "${1#--}" ]] || {
        echo "nested-agents-check: --count, --check and --json are exclusive" >&2
        exit 2
      }
      mode="${1#--}"
      ;;
    --unattended) export GIT_OPTIONAL_LOCKS=0 GIT_TERMINAL_PROMPT=0 ;;
    --repo)
      [[ -n "${2:-}" ]] || {
        echo "nested-agents-check: --repo needs a directory" >&2
        exit 2
      }
      repo="$2"
      shift
      ;;
    *)
      echo "nested-agents-check: unknown argument: $1" >&2
      exit 2
      ;;
  esac
  shift
done

if [[ -n "$repo" ]]; then
  cd "$repo" 2>/dev/null || {
    echo "nested-agents-check: --repo is not a readable directory: $repo" >&2
    exit 2
  }
fi

repo_root=$(git rev-parse --show-toplevel 2>/dev/null | tr -d '\r')
if [[ -z "$repo_root" ]]; then
  if [[ "$mode" == "json" ]]; then
    handoff_envelope "$HANDOFF_SCRIPT" "$(pwd -P)" "" \
      "$(handoff_gap not-a-repository git "$(pwd -P) is not inside a git repository, so no tracked AGENTS.md can be listed")" 0
    exit 0
  fi
  echo "nested-agents-check: not inside a git repository" >&2
  exit 1
fi
cd "$repo_root" || exit 1

nested_agents() {
  git ls-files -z 2>/dev/null | tr '\0' '\n' | awk '
    $0 == "" { next }
    {
      n = split($0, seg, "/")
      if (n < 2) next
      if (seg[n] != "AGENTS.md") next
      for (i = 1; i < n; i++) {
        if (seg[i] ~ /^(\.(claude|codex|cursor|gemini|github|git)|node_modules|vendor|fixtures|__fixtures__|evals|testdata)$/ ||
            seg[i] ~ /^((exact|external|private|readonly|remove)_)*dot_(claude|codex|cursor|gemini)$/) next
      }
      print
    }
  ' | LC_ALL=C sort
}

is_unwired() {
  local agents="$1" dir parent want entry blocked=0
  dir="$PWD/$(dirname "$agents")"
  want="$(il_realpath "$agents")"
  while :; do
    for entry in "$dir/CLAUDE.md" "$dir/.claude/CLAUDE.md" "$dir/CLAUDE.local.md"; do
      [[ -f "$entry" ]] || continue
      il_reaches "$entry" "$want" && return 1
      [[ "$entry" == "$dir/.claude/CLAUDE.md" ]] && agents_md_is_user_root "$dir/.claude" && continue
      blocked=1
    done
    parent="$(dirname "$dir")"
    [[ "$parent" == "$dir" ]] && break
    dir="$parent"
  done
  ((blocked))
}

finding_line() {
  echo "FAIL [N1]: ${1} is blocked by a CLAUDE.md on its own path and no CLAUDE.md or CLAUDE.local.md imports it, so this file never loads; add a one-line \`@AGENTS.md\` CLAUDE.md beside it."
}

if ! discovered="$(nested_agents)"; then
  if [[ "$mode" == "json" ]]; then
    handoff_envelope "$HANDOFF_SCRIPT" "$(candidate_handoff_repo_identity "$repo_root")" "" \
      "$(handoff_gap index-unreadable git "git ls-files failed in $repo_root, so no tracked AGENTS.md can be listed")" 0
    exit 0
  fi
  echo "nested-agents-check: git ls-files failed; the git index could not be read" >&2
  exit 1
fi

findings=()
while IFS= read -r agents; do
  [[ -n "$agents" ]] || continue
  is_unwired "$agents" && findings+=("$agents")
done <<<"$discovered"

if [[ "$mode" == "count" ]]; then
  printf '%s\n' "${#findings[@]}"
  exit 0
fi

if [[ "$mode" == "json" ]]; then
  candidates=""
  for agents in ${findings[@]+"${findings[@]}"}; do
    candidates+="${candidates:+,}$(handoff_from_line "$(finding_line "$agents")")"
  done
  handoff_envelope "$HANDOFF_SCRIPT" "$(candidate_handoff_repo_identity "$repo_root")" "$candidates" "" 1
  exit 0
fi

if [[ "${#findings[@]}" -eq 0 ]]; then
  echo "No unwired nested AGENTS.md files."
  exit 0
fi
for agents in "${findings[@]}"; do
  finding_line "$agents"
done
[[ "$mode" == "check" ]] && exit 1
exit 0
