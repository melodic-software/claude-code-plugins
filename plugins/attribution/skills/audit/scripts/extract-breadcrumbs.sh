#!/usr/bin/env bash
# Exit: 0 on a clean run, 2 on usage error or an unreadable input path.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for needed in extract-breadcrumbs.awk stamp-lines.awk operands.awk; do
  [[ -r "$SCRIPT_DIR/$needed" ]] && continue
  echo "extract-breadcrumbs.sh: cannot read $SCRIPT_DIR/$needed; reinstall the attribution plugin" >&2
  exit 2
done
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

MODE=""
DIR=""
FILES=()

usage() {
  cat <<'EOF'
extract-breadcrumbs.sh — inventory provenance signals in markdown.

Usage:
  extract-breadcrumbs.sh --dir D
  extract-breadcrumbs.sh --files F [F...]

  --dir D     the markdown files directly in D (non-recursive: the sibling set)
  --files F   explicit files, grouped by their directories

Output: JSON on stdout — {directories: [{dir, files: [{file, urls, fences,
stamp_lines, quote_lines}]}], counts}. Diagnostics go to stderr.
EOF
}

require_no_mode() {
  if [[ -n "$MODE" ]]; then
    echo "extract-breadcrumbs.sh: --dir and --files are exclusive" >&2
    exit 2
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir)
      require_no_mode
      require_opt_value "extract-breadcrumbs.sh" "$@"
      MODE="dir"
      DIR="$2"
      shift 2
      ;;
    --files)
      require_no_mode
      MODE="files"
      shift
      while [[ $# -gt 0 && "$1" != -* ]]; do
        FILES+=("$1")
        shift
      done
      if [[ "${#FILES[@]}" -eq 0 ]]; then
        echo "extract-breadcrumbs.sh: --files requires at least one path" >&2
        exit 2
      fi
      ;;
    --help | -h)
      usage
      exit 0
      ;;
    *)
      echo "extract-breadcrumbs.sh: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ -z "$MODE" ]]; then
  echo "extract-breadcrumbs.sh: one of --dir or --files is required" >&2
  usage >&2
  exit 2
fi

if [[ "$MODE" == "dir" ]]; then
  if [[ ! -d "$DIR" ]]; then
    echo "extract-breadcrumbs.sh: not a directory: $DIR" >&2
    exit 2
  fi
  while IFS= read -r line; do
    [[ -n "$line" ]] && FILES+=("$line")
  done < <(find "$DIR" -maxdepth 1 -name '*.md' -type f 2>/dev/null | LC_ALL=C sort)
else
  for f in "${FILES[@]}"; do
    if [[ ! -f "$f" ]]; then
      echo "extract-breadcrumbs.sh: not a readable file: $f" >&2
      exit 2
    fi
  done
fi

GROUP_DIRS=()
FILE_DIRS=()
declare -A DIR_COUNT=()

for f in ${FILES[@]+"${FILES[@]}"}; do
  dir_of "$f"
  FILE_DIRS+=("$REPLY")
  n="${DIR_COUNT[$REPLY]:-0}"
  DIR_COUNT["$REPLY"]=$((n + 1))
done

if [[ "${#DIR_COUNT[@]}" -gt 0 ]]; then
  mapfile -t GROUP_DIRS < <(printf '%s\n' "${!DIR_COUNT[@]}" | LC_ALL=C sort)
fi

extract_all() {
  LC_ALL=C awk -v sizes="$1" -f "$SCRIPT_DIR/stamp-lines.awk" -f "$SCRIPT_DIR/operands.awk" \
    -f "$SCRIPT_DIR/extract-breadcrumbs.awk" -- "${@:2}"
}

AWK_ARGS=()
SIZES=""
declare -A DIR_NEXT=()
pos=0
for d in ${GROUP_DIRS[@]+"${GROUP_DIRS[@]}"}; do
  n="${DIR_COUNT[$d]}"
  AWK_ARGS[pos]="$d"
  DIR_NEXT["$d"]=$((pos + 1))
  SIZES+="$n "
  pos=$((pos + 1 + n))
done
for i in ${FILES[@]+"${!FILES[@]}"}; do
  d="${FILE_DIRS[i]}"
  pos="${DIR_NEXT[$d]}"
  AWK_ARGS[pos]="${FILES[i]}"
  DIR_NEXT["$d"]=$((pos + 1))
done

extract_all "$SIZES" ${AWK_ARGS[@]+"${AWK_ARGS[@]}"}
