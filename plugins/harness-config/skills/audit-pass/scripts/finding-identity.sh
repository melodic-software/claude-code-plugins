#!/usr/bin/env bash
# Exit codes:
#   0  the derivation is on stdout, or the record passed the guard and (for
#      `guarded-append`) was appended; an empty --record-file appends nothing
#   2  usage error, rejected argument, or a missing prerequisite; from
#      `guarded-append` also an append that stopped partway, as stderr says
#   3  `guarded-append` only — FENCED, passed through from `partial append`. The
#      record is safe in the writer's own epoch file and the run is superseded.
#      Later rows of a --record-file may be missing, as stderr then says.
#   4  `validate-record` and `guarded-append` — the record VIOLATES §1 and was
#      NOT appended. Distinct from 2 so a caller can tell "you called me wrong"
#      from "the record is bad", which have different remedies.

set -uo pipefail

PROG="finding-identity.sh"
EXIT_FENCED=3
EXIT_INVALID_RECORD=4
# One argument holds at most 32 pages (MAX_ARG_STRLEN): https://man7.org/linux/man-pages/man2/execve.2.html
MAX_ROW_BYTES=130000
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APPENDER="${AUDIT_PASS_APPENDER:-$SCRIPT_DIR/run-state.sh}"

US=$'\x1f'

die() {
  printf '%s: %s\n' "$PROG" "$1" >&2
  exit 2
}

usage() {
  cat <<'EOF'
finding-identity.sh — anchor/v1, finding_id/v1, group/v1, and the emitter guard.

  finding-identity.sh normalize       --excerpt <text> | --excerpt-file <file> [--in-fence]
  finding-identity.sh anchor          --excerpt <text> [--heading-path <text>] [--in-fence]
  finding-identity.sh anchor          --excerpt-file <file> [--heading-path-file <file>] [--in-fence]
  finding-identity.sh anchor          --whole
  finding-identity.sh finding-id      --check <id> --claim <id> --site <surface>=<anchor> ...
  finding-identity.sh group-id        --check <id> --claim <id>
  finding-identity.sh validate-record --record <json-line>
  finding-identity.sh guarded-append  --run-dir <dir> --record <json-line> [--epoch <n>]
  finding-identity.sh guarded-append  --run-dir <dir> --record-file <jsonl> --epoch <n>

Text quoted from an audited file goes in with --excerpt-file, --heading-path-file or, on finding-id and group-id,
--claim-file, not typed into the command.
--record-file appends each line of the file, or nothing when any line is refused.
guarded-append also needs attempt: {lane, ordinal} on every row but a supersession; validate-record does not check it.
Exit 2 is a usage error, a row too long to append, or an append that failed. Exit 4 is the guard's verdict that the record violates
§1 and must not be appended. Exit 3 is FENCED, passed through from the append.
EOF
}

sha256_stdin() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum
  else
    shasum -a 256
  fi
}

read_text() {
  [[ -f "$2" && -r "$2" ]] || die "$1 is not a readable file: $2"
  printf -v "$3" '%s' "$(<"$2")"
}

sha256_string() { printf '%s' "$1" | sha256_stdin; }

require_sha256() {
  if ! command -v sha256sum >/dev/null 2>&1 && ! command -v shasum >/dev/null 2>&1; then
    die "no sha256 implementation found (need sha256sum or shasum)"
  fi
}

normalize_v1() {
  local text="$1" in_fence="$2"

  if [[ "$in_fence" -eq 0 ]]; then
    while [[ "$text" == *"<!--"*"-->"* ]]; do
      local head tail
      head="${text%%<!--*}"
      tail="${text#*<!--}"
      tail="${tail#*-->}"
      text="${head}${tail}"
    done
  fi

  text="$(printf '%s' "$text" | tr '\t\n\v\f\r' '     ' | tr -s ' ')"
  text="${text#"${text%%[![:space:]]*}"}"
  text="${text%"${text##*[![:space:]]}"}"

  local changed=1
  while [[ "$changed" -eq 1 ]]; do
    changed=0
    local marker
    for marker in '***' '___' '**' '__' '*' '_'; do
      local n=${#marker}
      if [[ ${#text} -gt $((2 * n)) && "${text:0:n}" == "$marker" && "${text: -n}" == "$marker" ]]; then
        text="${text:n:${#text}-2*n}"
        changed=1
        break
      fi
    done
  done

  printf '%s' "$text"
}

cmd_normalize() {
  local excerpt="" in_fence=0 have=0 arg
  while [[ $# -gt 0 ]]; do
    arg="$1"
    case "$arg" in
      --excerpt)
        [[ $# -ge 2 ]] || die "--excerpt needs a value"
        excerpt="$2"
        have=1
        shift 2
        ;;
      --excerpt-file)
        [[ $# -ge 2 ]] || die "--excerpt-file needs a value"
        read_text "$1" "$2" excerpt
        have=1
        shift 2
        ;;
      --in-fence)
        in_fence=1
        shift
        ;;
      *) die "unknown argument: $arg" ;;
    esac
  done
  [[ "$have" -eq 1 ]] || die "--excerpt is required"
  normalize_v1 "$excerpt" "$in_fence"
  printf '\n'
}

cmd_anchor() {
  local excerpt="" heading="" whole=0 in_fence=0 have=0 arg
  while [[ $# -gt 0 ]]; do
    arg="$1"
    case "$arg" in
      --excerpt)
        [[ $# -ge 2 ]] || die "--excerpt needs a value"
        excerpt="$2"
        have=1
        shift 2
        ;;
      --excerpt-file)
        [[ $# -ge 2 ]] || die "--excerpt-file needs a value"
        read_text "$1" "$2" excerpt
        have=1
        shift 2
        ;;
      --heading-path)
        [[ $# -ge 2 ]] || die "--heading-path needs a value"
        heading="$2"
        shift 2
        ;;
      --heading-path-file)
        [[ $# -ge 2 ]] || die "--heading-path-file needs a value"
        read_text "$1" "$2" heading
        shift 2
        ;;
      --whole)
        whole=1
        shift
        ;;
      --in-fence)
        in_fence=1
        shift
        ;;
      *) die "unknown argument: $arg" ;;
    esac
  done

  if [[ "$whole" -eq 1 ]]; then
    [[ "$have" -eq 0 ]] || die "--whole takes no --excerpt: a whole-surface anchor is content-free"
    printf 's:\n'
    return 0
  fi

  [[ "$have" -eq 1 ]] || die "--excerpt is required unless --whole"
  require_sha256

  local normalized excerpt_hash disc
  normalized="$(normalize_v1 "$excerpt" "$in_fence")"
  excerpt_hash="$(sha256_string "$normalized")"
  excerpt_hash="${excerpt_hash:0:12}"

  if [[ -z "$heading" ]]; then
    disc="$(printf '\x00' | sha256_stdin)"
  else
    disc="$(sha256_string "$(normalize_v1 "$heading" 0)")"
  fi
  disc="${disc:0:8}"

  printf 'e:%s:%s\n' "$excerpt_hash" "$disc"
}

sorted_site_fields() {
  local site
  for site in "$@"; do
    printf '%s%s%s\n' "${site%%=*}" "$US" "${site#*=}"
  done | LC_ALL=C sort
}

cmd_finding_id() {
  local check="" claim="" sites=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --check) check="${2-}" ;;
      --claim) claim="${2-}" ;;
      --claim-file) read_text "$1" "${2-}" claim ;;
      --site) sites+=("${2-}") ;;
      *) die "unknown argument: $1" ;;
    esac
    [[ $# -ge 2 ]] || die "$1 needs a value"
    shift 2
  done
  [[ -n "$check" ]] || die "--check is required"
  [[ -n "$claim" ]] || die "--claim is required"
  [[ ${#sites[@]} -ge 1 ]] || die "at least one --site is required"
  require_sha256

  local site surface anchor
  for site in "${sites[@]}"; do
    surface="${site%%=*}"
    anchor="${site#*=}"
    [[ "$surface" != "$site" ]] || die "--site must be <surface>=<anchor>: $site"
    [[ -n "$surface" ]] || die "--site has an empty surface: $site"
    [[ -n "$anchor" ]] || die "--site has an empty anchor: $site"
  done

  local body line
  body="${check}${US}${claim}"
  while IFS= read -r line; do
    body="${body}${US}${line}"
  done < <(sorted_site_fields "${sites[@]}")

  local full
  full="$(sha256_string "$body")"
  printf '%s\n' "${full:0:16}"
}

cmd_group_id() {
  local check="" claim=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --check) check="${2-}" ;;
      --claim) claim="${2-}" ;;
      --claim-file) read_text "$1" "${2-}" claim ;;
      *) die "unknown argument: $1" ;;
    esac
    [[ $# -ge 2 ]] || die "$1 needs a value"
    shift 2
  done
  [[ -n "$check" ]] || die "--check is required"
  [[ -n "$claim" ]] || die "--claim is required"
  require_sha256

  local full
  full="$(sha256_string "${check}${US}${claim}")"
  printf 'g:%s\n' "${full:0:16}"
}

cmd_validate_record() {
  local record="" have=0 append=0
  if [[ "${1:-}" == --for-append ]]; then
    append=1
    shift
  fi
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --record)
        record="${2-}"
        have=1
        ;;
      *) die "unknown argument: $1" ;;
    esac
    [[ $# -ge 2 ]] || die "$1 needs a value"
    shift 2
  done
  [[ "$have" -eq 1 ]] || die "--record is required"
  command -v python3 >/dev/null 2>&1 ||
    die "validate-record needs python3 for a definitive JSON parse"
  require_sha256

  local out rc=0
  out=$(
    FI_RECORD="$record" FI_APPEND="$append" python3 -I "$SCRIPT_DIR/validate_record.py"
  ) || rc=$?

  if [[ "$rc" -eq 4 ]]; then
    printf '%s: %s%s\n' "$PROG" "${ROW_LABEL-}" "$out" >&2
    exit "$EXIT_INVALID_RECORD"
  fi
  if [[ "$rc" -ne 0 ]]; then
    die "${ROW_LABEL-}validate-record failed to run: $out"
  fi
  printf '%s\n' "$out"
}

byte_count() {
  local LC_ALL=C
  printf '%s' "${#1}"
}

cmd_guarded_append() {
  local record="" record_file="" have=0 epoch="" forward=() records=() arg rc=0 fenced=0 done_rows=0 bytes
  while [[ $# -gt 0 ]]; do
    arg="$1"
    case "$arg" in
      --record)
        [[ $# -ge 2 ]] || die "--record needs a value"
        record="$2"
        have=1
        shift 2
        ;;
      --record-file)
        [[ $# -ge 2 ]] || die "--record-file needs a value"
        record_file="$2"
        shift 2
        ;;
      --run-dir | --epoch)
        [[ $# -ge 2 ]] || die "$arg needs a value"
        [[ "$arg" != --epoch ]] || epoch="$2"
        forward+=("$arg" "$2")
        shift 2
        ;;
      *) die "unknown argument: $arg" ;;
    esac
  done
  if [[ -n "$record_file" ]]; then
    [[ "$have" -eq 0 ]] || die "give --record or --record-file, not both"
    [[ -n "$epoch" ]] || die "--record-file needs --epoch, so every row goes to one epoch's file"
    [[ -r "$record_file" && ! -d "$record_file" ]] || die "--record-file is not a readable file: $record_file"
    while read -r record || [[ -n "$record" ]]; do
      record="${record%"${record##*[![:space:]]}"}"
      [[ -n "$record" ]] || continue
      records+=("$record")
      bytes="$(byte_count "$record")"
      [[ "$bytes" -le "$MAX_ROW_BYTES" ]] ||
        die "record ${#records[@]} is $bytes bytes, over the $MAX_ROW_BYTES one command can carry; nothing was appended"
    done <"$record_file"
    if [[ ${#records[@]} -eq 0 ]]; then
      printf '%s: --record-file holds no record, so nothing was appended: %s\n' "$PROG" "$record_file" >&2
      return 0
    fi
  else
    [[ "$have" -eq 1 ]] || die "--record or --record-file is required"
    records=("$record")
  fi

  local ROW_LABEL="" row=0
  for record in "${records[@]}"; do
    row=$((row + 1))
    [[ -z "$record_file" ]] || ROW_LABEL="record $row of ${#records[@]}: "
    cmd_validate_record --for-append --record "$record" >/dev/null
  done
  [[ -r "$APPENDER" ]] || die "the appender is not readable: $APPENDER"

  for record in "${records[@]}"; do
    rc=0
    bash "$APPENDER" partial append ${forward[@]+"${forward[@]}"} --record "$record" || rc=$?
    if [[ "$rc" -eq "$EXIT_FENCED" ]]; then
      fenced=1
    elif [[ "$rc" -ne 0 ]]; then
      if [[ "$fenced" -eq 1 ]]; then
        printf '%s: this run is superseded; appended %s of %s records; stop, and do not run the lane again\n' \
          "$PROG" "$done_rows" "${#records[@]}" >&2
      elif [[ "$done_rows" -gt 0 ]]; then
        printf '%s: appended %s of %s records; rerun the lane under the next attempt ordinal\n' \
          "$PROG" "$done_rows" "${#records[@]}" >&2
      else
        printf '%s: nothing was appended; fix the cause above and run the same command again\n' "$PROG" >&2
      fi
      break
    fi
    done_rows=$((done_rows + 1))
  done
  [[ "$fenced" -eq 0 ]] || return "$EXIT_FENCED"
  return "$rc"
}

main() {
  [[ $# -ge 1 ]] || {
    usage >&2
    exit 2
  }
  local cmd="$1"
  shift
  case "$cmd" in
    normalize) cmd_normalize "$@" ;;
    anchor) cmd_anchor "$@" ;;
    finding-id) cmd_finding_id "$@" ;;
    group-id) cmd_group_id "$@" ;;
    validate-record) cmd_validate_record "$@" ;;
    guarded-append) cmd_guarded_append "$@" ;;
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
