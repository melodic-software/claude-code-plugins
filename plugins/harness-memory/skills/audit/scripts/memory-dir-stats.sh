#!/usr/bin/env bash
set -uo pipefail

usage() {
  cat <<'EOF'
memory-dir-stats.sh — emit one auto-memory statistic as a single integer.

Usage: memory-dir-stats.sh (--md-count|--memory-lines|--memory-bytes|--help)

  --md-count       print the number of *.md files in the current project's memory dir
  --memory-lines   print the loaded-content line count of that dir's MEMORY.md (0 when absent)
  --memory-bytes   print the loaded-content byte count of that dir's MEMORY.md (0 when absent)
  --help           this message

The MEMORY.md stats measure the content that loads: YAML frontmatter and block-level
HTML comments are stripped before the index is loaded, so they don't count toward the
200-line/25KB limits. A block that never closes is counted as content, comments inside
fenced code blocks are kept, and byte counts are of LF-normalized content — criteria.md
M1 records these readings. Resolves the memory dir via the sibling resolve-memory-dir.sh.
Every stat mode prints exactly one integer and always exits 0; a bad or missing mode
exits 2.
EOF
}

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  usage
  exit 0
fi

mode="${1:-}"
if [[ "$mode" != "--md-count" && "$mode" != "--memory-lines" && "$mode" != "--memory-bytes" ]]; then
  usage >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

memory_dir=$(bash "$SCRIPT_DIR/resolve-memory-dir.sh" 2>/dev/null)

if [[ -z "$memory_dir" ]]; then
  echo "0"
  exit 0
fi

if [[ "$mode" == "--md-count" ]]; then
  shopt -s nullglob
  files=("$memory_dir"/*.md)
  shopt -u nullglob
  printf '%s\n' "${#files[@]}"
  exit 0
fi

index="$memory_dir/MEMORY.md"
if [[ ! -f "$index" ]]; then
  echo "0"
  exit 0
fi

strip_unloaded() {
  tr -d '\r' <"$index" | LC_ALL=C awk -f "$SCRIPT_DIR/lib/uncomment.awk" -f "$SCRIPT_DIR/loaded-memory-lines.awk"
}

if [[ "$mode" == "--memory-lines" ]]; then
  n=$(strip_unloaded | wc -l)
else
  n=$(strip_unloaded | wc -c)
fi
printf '%s\n' "$((n))"
