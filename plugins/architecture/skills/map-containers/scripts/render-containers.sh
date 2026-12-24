#!/usr/bin/env bash
set -uo pipefail

usage() {
  cat <<'EOF'
Render containers.json as a C4 container diagram.
Usage: render-containers.sh --record <file> --out <dir> [--dialect likec4|c4-plantuml|none]
  --record <file>  containers.json from collect-containers.sh
  --out <dir>      directory containers.md is written into
  --dialect <d>    likec4, c4-plantuml, or none (default; mermaid is refused)
Exit: 0 written; 1 unreadable, not schema_version 1, or wrong layout (nothing written); 2 usage.
EOF
}

die() {
  printf 'render-containers.sh: %s\n' "$1" >&2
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
    *) die "unknown argument: $1" 2 ;;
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
    shape["containers"] = "^[[:space:]]*[{]\"id\":"
    shape["modules"] = "^[[:space:]]*[{]\"container\":"
    shape["edges"] = "^[[:space:]]*[{]\"from\":"
    shape["findings"] = "^[[:space:]]*[{]\"kind\":"
  }
  open != "" {
    if ($0 ~ /^[[:space:]]*\][[:space:]]*,?[[:space:]]*$/) { seen[open] = 1; open = ""; next }
    if ($0 !~ shape[open]) { problem = "line " NR " is not one " open " object"; exit }
    next
  }
  {
    open_array("containers")
    if (problem == "" && open == "") open_array("modules")
    if (problem == "" && open == "") open_array("edges")
    if (problem == "" && open == "") open_array("findings")
    if (problem != "") exit
  }
  END {
    if (problem == "" && open != "") problem = "the " open " array never closes"
    if (problem == "" && !("containers" in seen)) problem = "no containers array was found"
    if (problem == "" && !("modules" in seen)) problem = "no modules array was found"
    if (problem == "" && !("edges" in seen)) problem = "no edges array was found"
    print problem
  }
AWK
)"
[[ -z "$layout_problem" ]] ||
  die "record is not in the one-object-per-line layout collect-containers.sh writes ($layout_problem); regenerate it: $record" 1

target="$outdir/containers.md"

OUT_FILE="$target" DIALECT="$dialect" awk -f "${SCRIPT_DIR%/*/*/*}/lib/jstr.awk" \
  -f "$SCRIPT_DIR/render-containers.awk" "$record"
