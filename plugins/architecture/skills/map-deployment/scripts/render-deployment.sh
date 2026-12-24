#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Render deployment.md from a collect-deployment.sh record.
Usage: render-deployment.sh --record <deployment.json> --out <dir> [options]
  --record <file>  deployment.json from collect-deployment.sh
  --out <dir>      directory deployment.md is written into
  --dialect <d>    likec4, c4-plantuml, or none (default)
  --env <name>     one environment to render
  --diff <a> <b>   what differs between two environments
Exit: 0 rendered; 1 unreadable record; 2 usage; 3 unknown environment, refusal rendered.
EOF
}

die() {
  printf 'render-deployment.sh: %s\n' "$1" >&2
  exit "$2"
}

record=""
out=""
dialect="none"
env_filter=""
diff_a=""
diff_b=""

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
    --env)
      [[ $# -ge 2 ]] || die "--env needs a name" 2
      env_filter="$2"
      shift 2
      ;;
    --diff)
      [[ $# -ge 3 ]] || die "--diff needs two environments" 2
      diff_a="$2"
      diff_b="$3"
      shift 3
      ;;
    *)
      die "unknown argument: $1" 2
      ;;
  esac
done

[[ -n "$record" && -n "$out" ]] || die "--record and --out are required" 2
[[ -f "$record" ]] || die "record is not a file: $record" 1
case "$dialect" in
  likec4 | c4-plantuml | none) ;;
  *) die "--dialect must be likec4, c4-plantuml, or none, got: $dialect" 2 ;;
esac

md="$out/deployment.md"
mkdir -p "$out"

set +e
summary="$(
  awk -v dialect="$dialect" -v env_filter="$env_filter" -v diff_a="$diff_a" -v diff_b="$diff_b" -v md="$md" \
    -f "${SCRIPT_DIR%/*/*/*}/lib/redact-connection.awk" -f "$SCRIPT_DIR/deployment-record.awk" \
    -f "$SCRIPT_DIR/deployment-diagram.awk" -f "$SCRIPT_DIR/render-deployment.awk" "$record"
)"
rc=$?
set -e
if [[ $rc -ne 0 && $rc -ne 3 ]]; then
  rm -f "$md"
  exit "$rc"
fi
printf '%s\n' "$summary"
exit "$rc"
