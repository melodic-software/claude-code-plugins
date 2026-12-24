#!/usr/bin/env bash
set -uo pipefail

usage() {
  cat <<'EOF'
Render dependency-graph.json as a mermaid flowchart of internal edges.
Usage: render-dependencies.sh --record <dependency-graph.json> --out <dir> [options]
  --record <file>      dependency-graph.json from dependency-graph.sh
  --out <dir>          directory dependency-graph.md is written into
  --include-external   draw internal and external package nodes
  --external-only      draw only external package nodes
  --cycles-only        draw only internal edges on a reported cycle
Exit: 0 written, or result unknown written as prose; 1 unreadable record, not schema_version 1,
or not the one-object-per-line layout (nothing written); 2 usage.
EOF
}

die() {
  printf 'render-dependencies.sh: %s\n' "$1" >&2
  exit "$2"
}

record=""
outdir=""
include_external=0
external_only=0
cycles_only=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --record=* | --out=*)
      set -- "${1%%=*}" "${1#*=}" "${@:2}"
      ;;
    --record)
      [[ $# -ge 2 ]] || die "--record needs a file" 2
      record="$2"
      shift 2
      ;;
    --out)
      [[ $# -ge 2 ]] || die "--out needs a directory" 2
      outdir="$2"
      shift 2
      ;;
    --include-external)
      include_external=1
      shift
      ;;
    --external-only)
      external_only=1
      shift
      ;;
    --cycles-only)
      cycles_only=1
      shift
      ;;
    *)
      die "unknown argument: $1" 2
      ;;
  esac
done

[[ -n "$record" && -n "$outdir" ]] || {
  usage >&2
  exit 2
}
if [[ "$include_external" -eq 1 && "$external_only" -eq 1 ]]; then
  die "--include-external and --external-only are mutually exclusive" 2
fi
[[ -r "$record" ]] || die "cannot read record: $record" 1
[[ -d "$outdir" ]] || die "not a directory: $outdir" 1
grep -Eq '"schema_version"[[:space:]]*:[[:space:]]*1[[:space:]]*([,}]|$)' "$record" ||
  die "not a schema_version 1 record: $record" 1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/architecture/lib/record-layout.sh
source "${SCRIPT_DIR%/*/*/*}/lib/record-layout.sh"
layout_problem="$(
  awk -f "$RECORD_OPEN_ARRAY_AWK" -f - "$record" <<'AWK'
BEGIN {
  nkeys = split("nodes edges cycles findings", keys, " ")
  shape["nodes"] = "^[[:space:]]*[{]\"id\":"
  shape["edges"] = "^[[:space:]]*[{]\"from\":"
  shape["cycles"] = "^[[:space:]]*[{]\"id\":"
  shape["findings"] = "^[[:space:]]*[{]\"kind\":"
}
open != "" {
  if ($0 ~ /^[[:space:]]*\][[:space:]]*,?[[:space:]]*$/) { seen[open] = 1; open = ""; next }
  if ($0 !~ shape[open]) { problem = "line " NR " is not one " open " object"; exit }
  next
}
{
  for (i = 1; i <= nkeys && problem == "" && open == ""; i++) open_array(keys[i])
  if (problem != "") exit
}
END {
  if (problem == "" && open != "") problem = "the " open " array never closes"
  for (i = 1; i <= nkeys && problem == ""; i++)
    if (!(keys[i] in seen)) problem = "no " keys[i] " array was found"
  print problem
}
AWK
)"
[[ -z "$layout_problem" ]] ||
  die "record is not in the one-object-per-line layout dependency-graph.sh writes ($layout_problem); regenerate it: $record" 1

outfile="$outdir/dependency-graph.md"
errfile="$(mktemp)"
trap 'rm -f "$errfile"' EXIT

summary="$(
  awk -v outfile="$outfile" \
    -v include_external="$include_external" \
    -v external_only="$external_only" \
    -v cycles_only="$cycles_only" \
    -f "$SCRIPT_DIR/render-dependencies.awk" "$record" 2>"$errfile"
)"
rc=$?
if [[ "$rc" -ne 0 ]]; then
  rm -f "$outfile"
  errtext="$(cat "$errfile")"
  [[ -n "$errtext" ]] || errtext="renderer failed"
  die "$errtext" 1
fi
printf '%s\n' "$summary"
exit 0
