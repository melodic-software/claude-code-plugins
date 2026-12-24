#!/usr/bin/env bash
set -uo pipefail

usage() {
  cat <<'EOF'
Render flow.json as a mermaid sequence diagram.
Usage: render-flow.sh --record <file> --out <dir>
  --record <file>  flow.json from collect-flow.sh
  --out <dir>      directory flow.md is written into
Exit: 0 written; 1 unreadable, not schema_version 1, or not the one-object-per-line layout
(nothing written); 2 usage.
EOF
}

die() {
  printf 'render-flow.sh: %s\n' "$1" >&2
  exit "$2"
}

record=""
outdir=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --record)
      [[ $# -ge 2 ]] || die "--record needs a path" 2
      record="$2"
      shift 2
      ;;
    --record=*)
      record="${1#--record=}"
      shift
      ;;
    --out)
      [[ $# -ge 2 ]] || die "--out needs a directory" 2
      outdir="$2"
      shift 2
      ;;
    --out=*)
      outdir="${1#--out=}"
      shift
      ;;
    *) die "unknown argument: $1" 2 ;;
  esac
done

[[ -n "$record" && -n "$outdir" ]] || {
  usage >&2
  exit 2
}
[[ -r "$record" ]] || die "cannot read record: $record" 1
[[ -d "$outdir" ]] || die "not a directory: $outdir" 1
grep -q '"schema_version"[[:space:]]*:[[:space:]]*1' "$record" ||
  die "not a schema_version 1 record: $record" 1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/architecture/lib/record-layout.sh
source "${SCRIPT_DIR%/*/*/*}/lib/record-layout.sh"
layout_problem="$(record_layout_problem "$record" hops:from_role 'entry{name' truncated)"
[[ -z "$layout_problem" ]] ||
  die "record is not in the one-object-per-line layout collect-flow.sh writes ($layout_problem); regenerate it: $record" 1

OUT_FILE="$outdir/flow.md" awk -f "$SCRIPT_DIR/render-flow.awk" "$record"
