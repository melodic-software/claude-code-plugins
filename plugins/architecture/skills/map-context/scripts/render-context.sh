#!/usr/bin/env bash
set -uo pipefail

usage() {
  cat <<'EOF'
Render context.json as a C4 system context diagram.
Usage: render-context.sh --record <file> --out <dir> [--dialect likec4|c4-plantuml|none]
  --record <file>  context.json from collect-context.sh
  --out <dir>      directory context.md is written into
  --dialect <d>    likec4, c4-plantuml, or none (default; mermaid is refused)
Prints: context: focal=<name> externals=<n> actors=<n> thin=<yes|no> dialect=<d>
Exit: 0 written; 1 unreadable, not schema_version 1, or not the one-object-per-line layout
(nothing written); 2 usage.
EOF
}

die() {
  printf 'render-context.sh: %s\n' "$1" >&2
  exit "$2"
}

record=""
outdir=""
dialect="none"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --record=* | --out=* | --dialect=*)
      set -- "${1%%=*}" "${1#*=}" "${@:2}"
      ;;
    --record)
      [[ $# -ge 2 ]] || die "--record needs a path" 2
      record="$2"
      shift 2
      ;;
    --out)
      [[ $# -ge 2 ]] || die "--out needs a directory" 2
      outdir="$2"
      shift 2
      ;;
    --dialect)
      [[ $# -ge 2 ]] || die "--dialect needs likec4, c4-plantuml, or none" 2
      dialect="$2"
      shift 2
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
case "$dialect" in
  likec4 | c4-plantuml | none) ;;
  *) die "--dialect must be likec4, c4-plantuml, or none (diagram_dialect.system), got: $dialect" 2 ;;
esac
[[ -r "$record" ]] || die "cannot read record: $record" 1
[[ -d "$outdir" ]] || die "not a directory: $outdir" 1
grep -q '"schema_version"[[:space:]]*:[[:space:]]*1' "$record" ||
  die "not a schema_version 1 record: $record" 1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/architecture/lib/record-layout.sh
source "${SCRIPT_DIR%/*/*/*}/lib/record-layout.sh"
layout_problem="$(
  awk -f "$RECORD_OPEN_ARRAY_AWK" -f - "$record" <<'AWK'
BEGIN {
  shape["actors"] = "^[[:space:]]*[{]\"name\":"
  shape["externals"] = "^[[:space:]]*[{]\"host\":"
}
/"focal"[[:space:]]*:[[:space:]]*\{"name":/ { saw_focal = 1 }
open != "" {
  if ($0 ~ /^[[:space:]]*\][[:space:]]*,?[[:space:]]*$/) { seen[open] = 1; open = ""; next }
  if ($0 !~ shape[open]) { problem = "line " NR " is not one " open " object"; exit }
  next
}
{
  open_array("actors")
  if (problem == "" && open == "") open_array("externals")
  if (problem != "") exit
}
END {
  if (problem == "" && open != "") problem = "the " open " array never closes"
  if (problem == "" && !("actors" in seen)) problem = "no actors array was found"
  if (problem == "" && !("externals" in seen)) problem = "no externals array was found"
  if (problem == "" && !saw_focal) problem = "no focal object was found"
  print problem
}
AWK
)"
[[ -z "$layout_problem" ]] ||
  die "record is not in the one-object-per-line layout collect-context.sh writes ($layout_problem); regenerate it: $record" 1

target="$outdir/context.md"

OUT_FILE="$target" DIALECT="$dialect" awk -f "${SCRIPT_DIR%/*/*/*}/lib/jstr.awk" \
  -f "$SCRIPT_DIR/render-context.awk" "$record"

exit 0
