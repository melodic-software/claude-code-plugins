#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/rule-scope.sh
source "$SCRIPT_DIR/lib/rule-scope.sh"
# shellcheck source=lib/agents-md.sh
source "$SCRIPT_DIR/lib/agents-md.sh"
# shellcheck source=lib/handoff.sh
source "$SCRIPT_DIR/lib/handoff.sh"

usage() {
  cat <<'EOF'
audit-spine.sh — run every deterministic audit check and print one block.

Usage: audit-spine.sh [--repo <dir>] [--summary|--json] [--unattended]

  (no arg)      the `Label: value` header, then a Findings block
  --repo <dir>  audit <dir> instead of the current directory (alias: --root)
  --summary     the header only
  --json        one candidate-handoff/v1 envelope of the N1, RD1, M2 and RF findings;
                a check that cannot run is a gaps[] entry; exit 0
  --unattended  strictly read-only, never prompts
  --help        this message

Each check runs once per pass; the header counts come from its findings.
EOF
}

summary=0
json=0
root=""
while (($#)); do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --summary) summary=1 ;;
    --json) json=1 ;;
    --unattended) export GIT_OPTIONAL_LOCKS=0 GIT_TERMINAL_PROMPT=0 ;;
    --root | --repo)
      [[ -n "${2:-}" ]] || {
        echo "audit-spine.sh: $1 needs a directory" >&2
        exit 2
      }
      root="$2"
      shift
      ;;
    *)
      echo "audit-spine.sh: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

if [[ -n "$root" ]]; then
  cd "$root" 2>/dev/null || {
    echo "audit-spine.sh: --repo is not a readable directory: $root" >&2
    exit 2
  }
fi
((json && summary)) && {
  echo "audit-spine.sh: --json and --summary are exclusive" >&2
  exit 2
}

CHECKS=(nested-agents-check.sh orphan-rule-check.sh memory-index-refs-check.sh rule-frontmatter-check.sh)
check_out=() check_count=() check_args=()
((summary)) && check_args=(--count)
for i in "${!CHECKS[@]}"; do
  if check_out[i]="$(bash "$SCRIPT_DIR/${CHECKS[i]}" ${check_args[@]+"${check_args[@]}"} 2>/dev/null)"; then
    if ((summary)); then
      check_count[i]="${check_out[i]}"
    else
      check_count[i]="$(grep -cE '^(FAIL|WARN)' <<<"${check_out[i]}")"
    fi
  else
    check_out[i]=""
    check_count[i]="?"
  fi
done

if ((json)); then
  read_root="$(git rev-parse --show-toplevel 2>/dev/null | tr -d '\r')"
  [[ -n "$read_root" ]] || read_root="$(pwd -P)"
  candidates="" gaps="" ran=0
  for i in "${!CHECKS[@]}"; do
    if [[ "${check_count[i]}" == "?" ]]; then
      gaps+="${gaps:+,}$(handoff_gap check-failed "${CHECKS[i]}" "${CHECKS[i]} exited non-zero in $read_root (a git-backed check needs a git repository)")"
      continue
    fi
    ran=$((ran + 1))
    while IFS= read -r line; do
      c="$(handoff_from_line "$line")"
      [[ -n "$c" ]] && candidates+="${candidates:+,}$c"
    done <<<"${check_out[i]}"
  done
  handoff_envelope "skills/audit/scripts/audit-spine.sh" "$(handoff_repo_identity "$read_root")" "$candidates" "$gaps" "$ran"
  exit 0
fi

stat() { bash "$SCRIPT_DIR/$1" "${@:2}" 2>/dev/null || echo "?"; }

rules_total=0
rules_scoped=0
if [[ -d .claude/rules ]]; then
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    rules_total=$((rules_total + 1))
    rule_frontmatter_declares "$f" paths && rules_scoped=$((rules_scoped + 1))
  done < <(rule_files .claude/rules)
fi

root_file="$(agents_md_root_file)"

echo "Memory files: $(stat memory-dir-stats.sh --md-count)"
echo "MEMORY.md loaded lines (200 cap): $(stat memory-dir-stats.sh --memory-lines)"
echo "MEMORY.md loaded bytes (25KB cap): $(stat memory-dir-stats.sh --memory-bytes)"
echo "Rules files: ${rules_total} (always-loaded: $((rules_total - rules_scoped)), path-scoped: ${rules_scoped})"
echo "Project root file: ${root_file:-none}"
echo "Root file loaded lines, @imports expanded (200 target): $(stat instruction-load-stats.sh --lines)"
echo "CLAUDE.local.md exists: $(test -f CLAUDE.local.md && echo yes || echo no)"
echo "Always-loaded set, estimated tokens (bytes/4): $(stat instruction-load-stats.sh --tokens)"
echo "Nested AGENTS.md unwired (N1): ${check_count[0]}"
echo "Orphan always-loaded rules (RD1): ${check_count[1]}"
echo "MEMORY.md index issues (M2): ${check_count[2]}"
echo "Rule front matter Claude Code ignores (RF1, RF2): ${check_count[3]}"

((summary)) && exit 0

echo
echo "Findings:"
findings="$(printf '%s\n' "${check_out[@]}" | LC_ALL=C grep -aE '^(FAIL|WARN)')"
printf '%s\n' "${findings:-none from the deterministic spine}"
exit 0
