#!/usr/bin/env bash
# Exit codes:
#   0  the artifacts were written; their paths are on stdout
#   2  usage error, rejected argument, or a missing prerequisite

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

PROG="assemble.sh"

die() {
  printf '%s: %s\n' "$PROG" "$1" >&2
  exit 2
}

usage() {
  cat <<'EOF'
assemble.sh — §7 assembly and the report.md rendering for audit-pass.

  assemble.sh assemble --run-dir <dir> [--out-dir <dir>] [--meta <json-file>]
  assemble.sh render   --findings <path> [--out <path>]
  assemble.sh epoch    --run-dir <dir>

assemble reads the highest-epoch findings.partial.<epoch>.jsonl, takes per lane
the highest-ordinal attempt carrying a terminating record, and writes
findings.json plus report.md. render re-renders report.md from an existing
findings.json. epoch prints the highest epoch present.
EOF
}

require_python() {
  command -v python3 >/dev/null 2>&1 ||
    die "python3 is required for assembly; without it the run performs §7's selection itself"
}

highest_epoch() {
  local run_dir="$1" f base ep best=""
  for f in "$run_dir"/findings.partial.*.jsonl; do
    [[ -e "$f" ]] || continue
    base="${f##*/}"
    ep="${base#findings.partial.}"
    ep="${ep%.jsonl}"
    [[ "$ep" =~ ^[0-9]+$ ]] || continue
    if [[ -z "$best" || "$ep" -gt "$best" ]]; then
      best="$ep"
    fi
  done
  printf '%s' "$best"
}

require_run_dir() {
  [[ -n "$1" ]] || die "--run-dir is required"
  [[ -d "$1" ]] || die "--run-dir is not a directory: $1"
}

require_epoch() {
  EPOCH="$(highest_epoch "$1")"
  [[ -n "$EPOCH" ]] || die "no findings.partial.<epoch>.jsonl under $1"
}

cmd_epoch() {
  local run_dir=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --run-dir) run_dir="${2-}" ;;
      *) die "unknown argument: $1" ;;
    esac
    [[ $# -ge 2 ]] || die "$1 needs a value"
    shift 2
  done
  require_run_dir "$run_dir"
  require_epoch "$run_dir"
  printf '%s\n' "$EPOCH"
}

cmd_assemble() {
  local run_dir="" out_dir="" meta=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --run-dir) run_dir="${2-}" ;;
      --out-dir) out_dir="${2-}" ;;
      --meta) meta="${2-}" ;;
      *) die "unknown argument: $1" ;;
    esac
    [[ $# -ge 2 ]] || die "$1 needs a value"
    shift 2
  done
  require_run_dir "$run_dir"
  [[ -z "$meta" || -r "$meta" ]] || die "--meta is not readable: $meta"
  require_python
  require_epoch "$run_dir"

  [[ -n "$out_dir" ]] || out_dir="$run_dir"
  mkdir -p "$out_dir" || die "could not create --out-dir: $out_dir"

  AP_PARTIAL="$run_dir/findings.partial.$EPOCH.jsonl" AP_EPOCH="$EPOCH" AP_META="$meta" \
    AP_OUT="$out_dir" python3 -I "$SCRIPT_DIR/assemble_findings.py" || die "assembly failed"

  render_report "$out_dir/findings.json" "$out_dir/report.md"
  printf '%s\n' "$out_dir/report.md"
}

render_report() {
  require_python
  AP_FINDINGS="$1" AP_REPORT="$2" python3 -I "$SCRIPT_DIR/render_report.py" || die "rendering failed"
}

cmd_render() {
  local findings="" out=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --findings) findings="${2-}" ;;
      --out) out="${2-}" ;;
      *) die "unknown argument: $1" ;;
    esac
    [[ $# -ge 2 ]] || die "$1 needs a value"
    shift 2
  done
  [[ -n "$findings" ]] || die "--findings is required"
  [[ -r "$findings" ]] || die "--findings is not readable: $findings"
  [[ -n "$out" ]] || out="$(dirname "$findings")/report.md"

  render_report "$findings" "$out"
  printf '%s\n' "$out"
}

main() {
  [[ $# -ge 1 ]] || {
    usage >&2
    exit 2
  }
  local cmd="$1"
  shift
  case "$cmd" in
    assemble) cmd_assemble "$@" ;;
    render) cmd_render "$@" ;;
    epoch) cmd_epoch "$@" ;;
    --help | -h | help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      exit 2
      ;;
  esac
}

main "$@"
