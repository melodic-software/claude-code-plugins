# shellcheck shell=bash
set -uo pipefail

_sd="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/source-control/lib/base-file.sh
source "${_sd%/*/*/*}/lib/base-file.sh"
unset _sd

usage() {
  echo "read-evidence-layout: usage: read-evidence-layout.sh [--base <b> --default-branch <d> (- | --http-response)]" >&2
  exit 2
}

print_help() {
  cat <<'EOF'
Resolve the three settings the evidence step reads: evidence_inline_max_captures, the most
captures a change may have and still show them inline as a Before/After table;
evidence_record_fields, whether the comment carries the who, when and issues-found record; and
evidence_ocr_mpdecimate_hi, the mpdecimate hi threshold evidence-ocr.py samples video frames at.

Resolution, lowest first: the default (4; false; 256); the top-level key of
docs/conventions/source-control.yaml as the pull request's base branch holds it. No userConfig
level: all three are repository policy. Parsing is lib/yaml-subset.awk's.

Usage:
  read-evidence-layout.sh
      no repository level (no file read, or not a repository)
  read-evidence-layout.sh --base <b> --default-branch <d> -
      the file's text on stdin
  read-evidence-layout.sh --base <b> --default-branch <d> --http-response
      a `gh api -i` response on stdin: a 200 is read as the file, a 404 means no file

The repository level counts only when --base matches --default-branch: any other base is a
branch the PR's author may have pushed unreviewed. A base that does not match, a failed read, a
file that does not parse, or input holding a NUL byte leaves the repository level unread, with a
notice on stderr, and every key takes its default.

A capture threshold other than a whole number from 0 to 999, a switch other than true or false,
or an mpdecimate threshold other than a whole number from 1 to 9999, is not used: that key takes
its default, with a notice on stderr naming the level.

Output, three tab-separated lines:
  evidence_inline_max_captures  <n>             <level>
  evidence_record_fields        <true|false>    <level>
  evidence_ocr_mpdecimate_hi    <n>             <level>
where <level> is `repository (docs/conventions/source-control.yaml at <base>)`, `default`, or
`invalid value at <level> (fell back to <default>)`.

Exit 0, or 2 for a usage error. It has no #! line and runs through bash, so it needs no
executable bit.
EOF
}

notice() { printf 'read-evidence-layout: %s\n' "${1//[[:cntrl:]]/ }" >&2; }

mode="" base="" default="" has_base=0 has_default=0
while (($#)); do
  case "$1" in
    -h | --help)
      print_help
      exit 0
      ;;
    --base | --default-branch)
      (($# >= 2)) || usage
      if [[ "$1" == --base ]]; then base="$2" has_base=1; else default="$2" has_default=1; fi
      shift
      ;;
    - | --http-response)
      [[ -z "$mode" ]] || usage
      mode="$1"
      ;;
    *) usage ;;
  esac
  shift
done
if [[ -n "$mode" ]]; then
  ((has_base && has_default)) || usage
elif ((has_base || has_default)); then
  usage
fi

KEYS=(evidence_inline_max_captures evidence_record_fields evidence_ocr_mpdecimate_hi)
declare -A PATTERN=(
  [evidence_inline_max_captures]='^(0|[1-9][0-9]{0,2})$'
  [evidence_record_fields]='^(true|false)$'
  [evidence_ocr_mpdecimate_hi]='^[1-9][0-9]{0,3}$'
)
declare -A VALUE=(
  [evidence_inline_max_captures]=4
  [evidence_record_fields]=false
  [evidence_ocr_mpdecimate_hi]=256
)
declare -A LEVEL=()

pick() {
  local key="$1" value="$2" level="$3"
  if [[ "$value" =~ ${PATTERN[$key]} ]]; then
    VALUE[$key]="$value" LEVEL[$key]="$level"
  else
    notice "$key '$value' at $level is not valid; using ${VALUE[$key]}"
    LEVEL[$key]="invalid value at $level (fell back to ${VALUE[$key]})"
  fi
}

read_repo() {
  [[ -n "$base" ]] || {
    notice "the pull request's base branch could not be read; the repository level is unread"
    return
  }
  [[ -n "$default" ]] || {
    notice "the base repository's default branch could not be read; the repository level is unread"
    return
  }
  [[ "$base" == "$default" ]] || {
    notice "base $base is not the default branch $default; the repository level is unread"
    return
  }

  local level="repository (docs/conventions/source-control.yaml at $base)" k v
  base_file_load "$mode"
  [[ "$BASE_FILE_STATE" != absent ]] || return
  if [[ "$BASE_FILE_STATE" == failed ]] || ! base_file_records; then
    notice "$BASE_FILE_REASON; the repository level is unread"
    return
  fi
  local -A seen=()
  while IFS=$'\t' read -r k v; do
    case "$k" in
      evidence_inline_max_captures | evidence_record_fields | evidence_ocr_mpdecimate_hi) seen[$k]="$v" ;;
      evidence_inline_max_captures.* | evidence_record_fields.* | evidence_ocr_mpdecimate_hi.*) seen[${k%%.*}]="(not a single value)" ;;
      *) ;;
    esac
  done <<<"$BASE_FILE_RECORDS"
  for k in "${KEYS[@]}"; do
    [[ ! -v 'seen[$k]' ]] || pick "$k" "${seen[$k]}" "$level"
  done
}

[[ -z "$mode" ]] || read_repo

for key in "${KEYS[@]}"; do
  printf '%s\t%s\t%s\n' "$key" "${VALUE[$key]}" "${LEVEL[$key]:-default}"
done
