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
    sha256sum | cut -d' ' -f1
  else
    shasum -a 256 | cut -d' ' -f1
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
    FI_RECORD="$record" FI_APPEND="$append" python3 -I - <<'PY'
import hashlib
import json
import os
import re
import sys

US = "\x1f"
# The anchor grammar in full. `startswith("e:")` alone accepts `e:garbage`, whose
# id then derives from a string no anchor version can produce, leaving an invalid
# unstable identity in an append-only artifact. `s:` is content-free and exact:
# no suffix, so a whole-surface finding cannot be retired by editing one line.
ANCHOR_RE = re.compile(r"^(?:s:|e:[0-9a-f]{12}:[0-9a-f]{8})\Z")
# The claim-id grammar a claim holding whitespace must open with, as the audit
# engine's ids do: missing-pattern, deprecated-key, url-malformed.
CLAIM_ID_RE = re.compile(r"^[a-z0-9][A-Za-z0-9._/-]*\Z")
# The audit engine's claim ids that bind a value copied from an audited file. The
# engine copies the value as it is, so after one of these it may start with a
# space; audit-engine.test.sh fails when the engine gains an id it does not know.
VALUE_CLAIM_IDS = frozenset(
    """
    availableModels-wildcard-mix bare-env-reference cache-vs-loaded
    command-missing dependency-disabled disableDeepLinkRegistration
    duplicate-hook effortLevel hook-path-missing hook-path-unreadable
    manifest-hook-not-inventoried millisecond-timeout missing-command
    not-on-env-vars-page orphan-disabled orphan-enabled orphan-nonboolean
    possible-rename removed skill-override-plugin suppression-age
    unanchored-regex-matcher undocumented-hook-event undocumented-key
    unknown-marketplace unknown-server unlisted-server unquoted-placeholder
    url-malformed
    """.split()
)
# The one engine check whose claim id is not fixed: it is the setting's own key,
# and the keys come from the live settings page.
SETTING_VALUE_CHECK = "harness-config/audit/H/enum-value"
MAX_DEPTH = 32
raw = os.environ["FI_RECORD"]


def reject(msg):
    print("invalid: " + msg)
    sys.exit(4)


def named(value):
    """Text that prints as something: not empty, blank or all invisible."""
    return isinstance(value, str) and any(c.isprintable() and not c.isspace() for c in value)


def either(obj, name, other):
    """The value under `name` or its other accepted spelling. The audit engine
    writes `anchor/v1` and `finding_id`; a lane may write `anchor` and
    `finding_id/v1`. A row holding both with different values is refused."""
    if name in obj and other in obj and obj[name] != obj[other]:
        reject("%s and %s disagree: %r vs %r" % (name, other, obj[name], obj[other]))
    return obj[name] if name in obj else obj.get(other)


if set("\r\n") & set(raw.strip("\r\n")):
    reject("a record must be a single line")
try:
    rec = json.loads(raw)
except Exception as exc:  # a parse failure is the record's defect, not ours
    reject("not well-formed JSON: %s" % exc)
if not isinstance(rec, dict):
    reject("a record must be a JSON object")

# Assembly indents every level, so a deep row costs it memory by the square of its depth.
level = [rec]
for _ in range(MAX_DEPTH):
    level = [v for c in level if isinstance(c, (dict, list)) for v in (c.values() if isinstance(c, dict) else c)]
if any(isinstance(v, (dict, list)) for v in level):
    reject("a record must not nest more than %d levels" % MAX_DEPTH)

kind = rec.get("record")
if kind not in ("start", "finding", "note", "supersession", "terminator"):
    # Assembly reads a row by its kind and skips any other, so a row without one
    # would be appended here and then missing from the report.
    reject("record must be start, finding, note, supersession or terminator: %r" % kind)
if os.environ["FI_APPEND"] == "1" and kind != "supersession":
    # Assembly keeps the rows of one attempt per lane and drops a row with no
    # attempt. It reads other shapes too, but every writer uses this one, so the
    # guard takes no other.
    att = rec.get("attempt")
    lane, ordinal = (att.get("lane"), att.get("ordinal")) if isinstance(att, dict) else (None, None)
    if not named(lane) or type(ordinal) is not int or ordinal < 1:
        reject("a %s needs attempt: {lane, ordinal}, the ordinal 1 or more" % kind)
if kind in ("finding", "note"):
    # The report groups and counts rows by these.
    for name in ("lane", "severity"):
        if name in rec and not named(rec[name]):
            reject("%s must be a non-empty string: %r" % (name, rec[name]))
if kind == "finding" and rec.get("tier", "judged") not in ("derived", "judged", "delegated"):
    reject("tier must be derived, judged or delegated: %r" % (rec["tier"],))
if kind == "terminator":
    for name in ("skipped", "suppressed", "inventory"):
        if not isinstance(rec.get(name, []), list):
            reject("%s must be a list: %r" % (name, rec[name]))
try:
    json.dumps(rec, ensure_ascii=False, allow_nan=False).encode("utf-8")
except ValueError:
    reject("a record must hold valid Unicode text and finite numbers")
if kind != "finding":
    # Notes, start records, terminators and supersession records are validated
    # against their own shapes elsewhere. A note in particular carries a
    # `note_id` and NO identity block, and giving it one would put a tier that
    # is excluded from D(R) into the shape identity sets are built from.
    if kind == "note":
        if "identity" in rec:
            reject("a note carries no identity block")
        if not rec.get("note_id"):
            reject("a note requires a note_id")
    print("ok")
    sys.exit(0)

if "identity" not in rec or rec["identity"] is None:
    reject("a finding record requires an identity block; identity was absent or null")
identity = rec["identity"]
if not isinstance(identity, dict):
    reject("identity must be an object")

check = identity.get("check")
claim = identity.get("claim")
if not isinstance(check, str) or not check.strip():
    reject("identity.check is required")
if not isinstance(claim, str) or not claim.strip():
    reject("identity.claim is required")
# A claim is the check's canonical claim id plus bound parameters, never free
# prose. Prose is a rendering of the claim, never the claim itself. A claim with
# no whitespace keeps the length bound alone. One holding whitespace must be a
# claim id opening in lowercase, a ":", and a bound parameter starting right after it, as in
# a permission pattern like "missing-pattern:Bash(git push --force *)". Prose
# with a one-word lead ("Note: some prose", "note: some prose") fails that: its
# id is capitalized or its text after the ":" starts with a space, which only a
# claim id in VALUE_CLAIM_IDS or a claim of SETTING_VALUE_CHECK allows.
claim_id, sep, param = claim.strip().partition(":")
# A bound parameter is the audited value itself, which may be long or blank, so
# only the id is held short.
bound = bool(sep and CLAIM_ID_RE.match(claim_id))
prose = not claim_id or len(claim_id if bound else claim) > 200
if any(c.isspace() for c in claim.strip()):
    prose = (
        prose
        or not sep
        or not CLAIM_ID_RE.match(claim_id)
        or not param
        or (
            param[0].isspace()
            and claim_id not in VALUE_CLAIM_IDS
            and check != SETTING_VALUE_CHECK
        )
    )
if prose:
    reject("identity.claim looks like free prose rather than a claim id: %r" % claim)

sites = identity.get("sites")
if not isinstance(sites, list) or not sites:
    reject("identity.sites must be a non-empty array")
if len(sites) > 2:
    reject(
        "a finding carries one site, or two for a pairwise claim; %d sites means the "
        "lane did not split independently correctable occurrences" % len(sites)
    )

pairwise = bool(identity.get("pairwise", False))
if len(sites) == 2 and not pairwise:
    reject("two sites require identity.pairwise true; otherwise split them per site")
if len(sites) == 1 and pairwise:
    reject("identity.pairwise asserts a relation between two sites, but one site was given")

pairs = []
for site in sites:
    if not isinstance(site, dict):
        reject("each site must be an object with surface and anchor")
    surface = site.get("surface")
    anchor = either(site, "anchor/v1", "anchor")
    if not isinstance(surface, str) or not surface:
        reject("each site requires a surface")
    if not isinstance(anchor, str) or not anchor:
        reject("each site requires an anchor")
    if anchor.startswith("s:") and len(sites) == 2:
        reject("an s: anchor in a two-site finding is a hard error (1.6)")
    if not ANCHOR_RE.match(anchor):
        reject("an anchor is `s:` or `e:<12hex>:<8hex>`: %r" % anchor)
    pairs.append(surface + US + anchor)

body = US.join([check, claim] + sorted(pairs))
derived = hashlib.sha256(body.encode("utf-8")).hexdigest()[:16]

stored = either(rec, "finding_id/v1", "finding_id")
if not stored:
    reject("a finding record requires finding_id/v1")
if stored != derived:
    reject(
        "finding_id/v1 disagrees with its own constituents: stored %r, derived %s"
        % (stored, derived)
    )

group = rec.get("group")
if group is not None:
    gbody = check + US + claim
    gderived = "g:" + hashlib.sha256(gbody.encode("utf-8")).hexdigest()[:16]
    if group != gderived:
        reject("group disagrees with group/v1 over check and claim: %r vs %s" % (group, gderived))

print("ok")
PY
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
