#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Render data-model.md (and data-model.dbml) from a collect-data.sh record.
Usage: render-data.sh --record <data-model.json> --out <dir> [options]
  --record <file>      data-model.json from collect-data.sh
  --out <dir>          directory the artifacts are written into
  --dialect <d>        mermaid or dbml
  --scope <s>          module (default), all, or a module name
  --include-columns    draw columns as well as entities
Exit: 0 written (a collected refusal is still 0); 1 unreadable record; 2 usage;
3 scope unresolved, refusal written.
EOF
}

die() {
  printf 'render-data.sh: %s\n' "$1" >&2
  exit "$2"
}

record=""
out=""
dialect="mermaid"
scope="module"
columns=0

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
    --out)
      [[ $# -ge 2 ]] || die "--out needs a path" 2
      out="$2"
      shift 2
      ;;
    --dialect)
      [[ $# -ge 2 ]] || die "--dialect needs a value" 2
      dialect="$2"
      shift 2
      ;;
    --scope)
      [[ $# -ge 2 ]] || die "--scope needs a value" 2
      scope="$2"
      shift 2
      ;;
    --include-columns)
      columns=1
      shift
      ;;
    *)
      die "unknown argument: $1" 2
      ;;
  esac
done

[[ -n "$record" && -n "$out" ]] || die "--record and --out are required" 2
[[ -f "$record" ]] || die "record is not a file: $record" 1
[[ "$dialect" == "mermaid" || "$dialect" == "dbml" ]] || die "dialect must be mermaid or dbml" 2

mkdir -p "$out"
md="$out/data-model.md"
dbml="$out/data-model.dbml"

set +e
summary="$(
  awk -v dialect="$dialect" -v scope_arg="$scope" -v columns="$columns" -v md="$md" -v dbml="$dbml" \
    -f "$SCRIPT_DIR/data-record.awk" -f "$SCRIPT_DIR/data-diagram.awk" -f "$SCRIPT_DIR/render-data.awk" "$record"
)"
rc=$?
set -e
if [[ $rc -ne 0 && $rc -ne 3 ]]; then
  rm -f "$md" "$dbml"
  exit "$rc"
fi
printf '%s\n' "$summary"
exit "$rc"
