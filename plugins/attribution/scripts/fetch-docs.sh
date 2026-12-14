#!/usr/bin/env bash
# GENERATED from lib/fetch-docs.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# Exit codes:
#   0  the manifest was written (pages may be unread; read the manifest)
#   2  fatal (bad arguments, unknown profile, jq missing, manifest not writable)

set -uo pipefail

PROFILES="anthropic, platform, generic"

usage() {
  cat <<EOF
fetch-docs.sh: fetch a publisher's docs pages verbatim and write a manifest.

Usage:
  fetch-docs.sh --out <dir> [--manifest <file>] [--profile <name>] [--index-url <url>] [--follow <depth>]
                [--max-page-bytes <n>] [--cache [--max-age <seconds>] [--cache-dir <dir>]] [--public-only]
                [--expect <marker>] [--render-fallback] [--max-retry-wait <seconds>]
                (--discover | [--mode full|search] <slug|url>...)

  --out <dir>        directory for the page files (<slug>.md) and the index (llms.txt)
  --manifest <file>  manifest path (default: <dir>/manifest.json)
  --profile <name>   publisher profile (default: anthropic; known: $PROFILES)
  --index-url <url>  docs index (default: the profile's; its origin is the allowed origin)
  --discover         request every page the index links under the profile's path prefix
  --mode <m>         how the caller will use the pages that follow: full (default) or search
  --follow <depth>   reserved for link-following; accepted, default 0, acted on by no caller
  --max-page-bytes <n>  a body over <n> bytes is unread too-large (default: the docs cache's
                     max_page_bytes, 10485760 unless configured)
  --cache            read through the docs cache and store what is fetched
  --max-age <s>      serve a cached entry validated at most <s> seconds ago (default: the
                     docs cache's ttl_seconds, 86400 unless configured); 0 always asks the server
  --cache-dir <dir>  cache directory (default: the docs cache's cache_dir)
                     These defaults, and cache_enabled, resolve from DOCS_CACHE_* and the machine
                     file; docs-cache.sh config prints them with their layer.
  --public-only      connect only to a global address the host was checked to resolve to
  --expect <marker>  generic profile only: a read page lacking <marker> is unread no-content
  --render-fallback  generic profile only: when docs-cache renderer is firecrawl, render
                     fetch-failed, http-403, http-429, unexpected-content-type or no-content
                     pages via firecrawl scrape and cache as format rendered
  --max-retry-wait <s>  wait at most <s> seconds in all, over the whole run, before asking again
                     (default: no such limit); for a caller that stops this script after a set time
  <slug|url>         a page slug (settings-reference) or an origin URL the index lists
                     (its raw suffix optional, a #fragment ignored);
                     for --profile generic, any https URL (its slug is host/path); X's
                     logged-out shell for an x.com or twitter.com page is unread login-wall,
                     not a read page

A 429, or a 503 with Retry-After, is asked again at most 3 times per page, waiting the time
Retry-After gives or, without a usable one, a jittered backoff of up to 1, 2 and 4 s. The script
gives up when the retries are used, or at once when the wait is over 60 s or over what
--max-retry-wait leaves; that URL is then not asked again in the run, and later requests to that
origin are not repeated. An HTML page already read never waits for its markdown copy. The page's
record keeps the raw header as retry_after, the one with the longest wait when the script gave up on
several of its URLs, and the seconds waited as retry_wait_seconds.

Exit: 0 manifest written; 2 fatal (including an unknown profile).
EOF
}

die() {
  echo "ERROR: $1" >&2
  exit 2
}

PROFILE=anthropic
INDEX_URL=""
OUT=""
MANIFEST=""
DISCOVER=0
RETRY_AFTER_CAP_S=60
RETRY_MAX=3
MAX_RETRY_WAIT=""
RUN_RETRY_MS=0
MODE=full
CACHE=0
MAX_AGE=""
MAX_PAGE=""
CACHE_DIR=""
PUBLIC_ONLY=0
EXPECT=""
RENDER_FALLBACK=0
RENDER_SEQ=0
TARGETS=()
TARGET_MODES=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --out | --manifest | --profile | --index-url | --follow | --mode | --max-age | --max-page-bytes | --cache-dir | --expect | --max-retry-wait)
      [[ $# -ge 2 ]] || die "$1 needs a value"
      case "$1" in
        --out) OUT="$2" ;;
        --manifest) MANIFEST="$2" ;;
        --profile) PROFILE="$2" ;;
        --index-url) INDEX_URL="$2" ;;
        --follow) [[ "$2" =~ ^[0-9]+$ ]] || die "--follow needs a non-negative integer" ;;
        --mode)
          [[ "$2" == full || "$2" == search ]] || die "--mode is full or search"
          MODE="$2"
          ;;
        --max-age)
          [[ "$2" =~ ^(0|[1-9][0-9]{0,17})$ ]] || die "--max-age needs a non-negative integer"
          MAX_AGE="$2"
          ;;
        --max-page-bytes)
          [[ "$2" =~ ^[1-9][0-9]{0,17}$ ]] || die "--max-page-bytes needs a positive integer"
          MAX_PAGE="$2"
          ;;
        --max-retry-wait)
          [[ "$2" =~ ^(0|[1-9][0-9]{0,8})$ ]] || die "--max-retry-wait needs a non-negative integer"
          MAX_RETRY_WAIT="$2"
          ;;
        --cache-dir)
          [[ -n "$2" ]] || die "--cache-dir needs a value"
          CACHE_DIR="$2"
          ;;
        --expect)
          [[ -n "$2" ]] || die "--expect needs a value"
          EXPECT="$2"
          ;;
        *) die "unreachable" ;;
      esac
      shift 2
      ;;
    --discover)
      DISCOVER=1
      shift
      ;;
    --cache)
      CACHE=1
      shift
      ;;
    --public-only)
      PUBLIC_ONLY=1
      shift
      ;;
    --render-fallback)
      RENDER_FALLBACK=1
      shift
      ;;
    -*) die "unknown argument: $1" ;;
    *)
      TARGETS+=("$1")
      TARGET_MODES+=("$MODE")
      shift
      ;;
  esac
done

MD_CTYPE='^text/(markdown|x-markdown)'
MD_OR_TEXT_CTYPE='^text/(markdown|x-markdown|plain)'
HTML_CTYPE='^(text/html|application/xhtml\+xml)'

profile() {
  P_KIND=index P_DOCS_PATH="/docs/" P_SUFFIX=".md" P_FORMAT=markdown
  P_INDEX_CTYPE='^text/(plain|markdown)' P_PAGE_CTYPE="$MD_CTYPE"
  case "$1" in
    anthropic) P_INDEX_URL="https://code.claude.com/docs/llms.txt" ;;
    platform) P_INDEX_URL="https://platform.claude.com/llms.txt" ;;
    generic) P_KIND=url P_INDEX_URL="" ;;
    *) return 1 ;;
  esac
}
profile "$PROFILE" || die "unknown profile: $PROFILE (known: $PROFILES)"

[[ -n "$OUT" ]] || die "--out is required"
[[ $DISCOVER -eq 1 || ${#TARGETS[@]} -gt 0 ]] || die "name a page or pass --discover"
command -v jq >/dev/null 2>&1 || die "jq required"
ORIGIN=""
if [[ "$P_KIND" == index ]]; then
  INDEX_URL="${INDEX_URL:-${FETCH_DOCS_INDEX_URL:-$P_INDEX_URL}}"
  [[ "$INDEX_URL" =~ ^(https://[^/]+) ]] && ORIGIN="${BASH_REMATCH[1]}"
  [[ -n "$ORIGIN" ]] || die "--index-url must be an https URL"
  [[ -z "$EXPECT" ]] || die "--expect needs the generic profile"
  [[ $RENDER_FALLBACK -eq 0 ]] || die "--render-fallback needs the generic profile"
else
  [[ $DISCOVER -eq 0 ]] || die "--discover needs an indexed profile"
  [[ -z "$INDEX_URL" ]] || die "--index-url needs an indexed profile"
fi

FIXTURE_SET=0
[[ -n "${FETCH_DOCS_FIXTURE_DIR+x}" ]] && FIXTURE_SET=1
FIXTURE="${FETCH_DOCS_FIXTURE_DIR:-}"
CURL_MISSING=0
if [[ $FIXTURE_SET -eq 0 ]] && ! command -v curl >/dev/null 2>&1; then CURL_MISSING=1; fi
CACHE_DISABLED=""
HERE="$(dirname "${BASH_SOURCE[0]}")"
DOCS_CACHE="$HERE/docs-cache.sh"
[[ -f "$DOCS_CACHE" ]] || die "docs-cache.sh not found beside fetch-docs.sh"
# shellcheck source=docs-cache.sh
. "$DOCS_CACHE"
FETCH_DOCS_GENERIC="$HERE/fetch-docs-generic.sh"
[[ -f "$FETCH_DOCS_GENERIC" ]] || die "fetch-docs-generic.sh not found beside fetch-docs.sh"
# shellcheck source=fetch-docs-generic.sh
. "$FETCH_DOCS_GENERIC"
dc_config cache_dir="$CACHE_DIR" ttl_seconds="$MAX_AGE" max_page_bytes="$MAX_PAGE"
dc_config_warn
MAX_PAGE="$DC_CFG_max_page_bytes"
if [[ $CACHE -eq 1 ]]; then
  if [[ "$DC_CFG_cache_enabled" == false ]]; then
    CACHE=0 CACHE_DISABLED="$DC_LAYER_cache_enabled"
  else
    [[ $FIXTURE_SET -eq 0 || "$DC_LAYER_cache_dir" == flag || "$DC_LAYER_cache_dir" == env ]] ||
      die "--cache with FETCH_DOCS_FIXTURE_DIR needs --cache-dir or DOCS_CACHE_DIR"
    MAX_AGE="$DC_CFG_ttl_seconds"
  fi
fi
MAX_AGE="${MAX_AGE:-0}"
CONVERTER="${FETCH_DOCS_HTML2MD:-$HERE/html2md.py}"

mkdir -p "$OUT" || die "cannot create $OUT"
MANIFEST="${MANIFEST:-$OUT/manifest.json}"
mkdir -p "$(dirname "$MANIFEST")" || die "cannot create the manifest directory"
WORK="$(mktemp -d)" || die "could not create a temp directory"
INDEX_REC="$WORK/index.json"
PAGE_RECS="$WORK/pages.jsonl"
: >"$PAGE_RECS"
trap 'rm -rf "$WORK"' EXIT

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum <"$1" | cut -d' ' -f1; else shasum -a 256 <"$1" | cut -d' ' -f1; fi
}

with_timeout() {
  local s="$1"
  shift
  if command -v timeout >/dev/null 2>&1; then timeout "$s" "$@"; else "$@"; fi
}

reset_g() {
  G_SOURCE="" G_STATE=unread G_REASON="" G_STATUS="" G_CTYPE="" G_AT="" G_VALIDATED="" G_AGE="" G_KEY=""
  G_FORMAT="" G_TITLE="" G_QUAR="" G_VALIDATORS="" G_TITLE_HINT="" G_STALE="" G_DATE="" G_CACHE_ERR=""
  G_RETRY_AFTER="" G_RETRY_MS="" G_RETRIES=0 G_HELD="" G_IN_HAND=""
}

# shellcheck disable=SC2016 # Python source, not shell
PIN_PY='
import ipaddress, os, socket, sys
host = sys.argv[1]
stub = os.environ.get("FETCH_DOCS_ADDRESSES")
try:
    if stub is not None:
        found = [a for e in stub.split() if e.partition("=")[0] == host for a in e.partition("=")[2].split(",")]
    else:
        found = [i[4][0] for i in socket.getaddrinfo(host, 443, proto=socket.IPPROTO_TCP)]
    ips = [ipaddress.ip_address(a.split("%")[0]) for a in found]
except (OSError, ValueError, UnicodeError):
    sys.exit(4)
if not ips:
    sys.exit(4)
out = []
for ip in ips:
    if ip.version == 6 and ip.ipv4_mapped:
        ip = ip.ipv4_mapped
    if not ip.is_global or ip.is_multicast:
        sys.exit(3)
    a = str(ip) if ip.version == 4 else "[" + str(ip) + "]"
    if a not in out:
        out.append(a)
print(",".join(out))
'
# shellcheck disable=SC2034 # read and written by name in map_get and map_put
PINS_K=() PINS_V=() SPENT_K=() SPENT_V=() HELD_K=() HELD_V=()

pin() {
  local rc=0 v
  [[ -n "$1" ]] || return 6
  if ! map_get PINS "$1" v; then
    v=96
    if resolve_python; then
      v="$(with_timeout 30 "$PY" -I -c "$PIN_PY" "$1" 2>/dev/null </dev/null)" || rc=$?
      case "$rc" in
        0) v="${v%%,*}" v="${v%$'\r'}" ;;
        3) v=97 ;;
        *) v=6 ;;
      esac
    fi
    map_put PINS "$1" "$v"
  fi
  PIN="$v"
  [[ "$PIN" =~ ^[0-9]+$ ]] || return 0
  return "$PIN"
}

http_get() {
  local hdr="$2.hdr" meta args=() line low date="" after=""
  [[ -z "$3" ]] || args+=(-H "Accept: $3")
  [[ -z "$4" ]] || args+=(-H "If-None-Match: $4")
  [[ -z "$5" ]] || args+=(-H "If-Modified-Since: $5")
  rm -f "$2" "$hdr"
  H_STATUS="" H_EFF="" H_CTYPE="" H_CTYPE_LC="" H_ETAG="" H_LM="" H_DATE="" H_RETRY_AFTER=""
  if [[ $PUBLIC_ONLY -eq 1 ]]; then
    url_parts "$1" || {
      H_RC=1
      return
    }
    [[ "${U_ORIGIN#https://}" =~ ^([^:]+)(:[0-9]+)?$ ]]
    pin "${BASH_REMATCH[1]:-}" || {
      H_RC=$?
      return
    }
    args+=(--noproxy '*' --connect-to "::$PIN:")
  fi
  meta="$(curl -q -sSL --proto =https --proto-redir =https --max-redirs 5 --connect-timeout 15 --max-time 120 \
    --max-filesize "$MAX_PAGE" ${args[@]+"${args[@]}"} -D "$hdr" -w '%{http_code} %{url_effective} %{content_type}' \
    -o "$2" "$1" 2>/dev/null)"
  H_RC=$?
  if [[ -f "$2" && $(wc -c <"$2") -gt $MAX_PAGE ]]; then H_RC=63; fi
  [[ $H_RC -ne 63 ]] || rm -f "$2"
  read -r H_STATUS H_EFF H_CTYPE <<<"$meta"
  [[ "$H_STATUS" =~ ^[0-9]+$ ]] || H_STATUS=""
  dc_lower H_CTYPE_LC "$H_CTYPE"
  if [[ -f "$hdr" ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
      line="${line%$'\r'}"
      dc_lower low "$line"
      case "$low" in
        http/*) H_ETAG="" H_LM="" date="" after="" ;;
        etag:*) H_ETAG="$(trim "${line#*:}")" ;;
        last-modified:*) H_LM="$(trim "${line#*:}")" ;;
        date:*) date="$(trim "${line#*:}")" ;;
        retry-after:*) after="$(trim "${line#*:}")" ;;
        *) ;;
      esac
    done <"$hdr"
    rm -f "$hdr"
  fi
  [[ "$H_LM" != "$date" ]] || H_LM=""
  H_DATE="$date" H_RETRY_AFTER="$after"
}

retry_after_wait() {
  local _ra_s _ra_ref
  if [[ "$H_RETRY_AFTER" =~ ^[0-9]+$ ]]; then
    _ra_s=999999999
    [[ ${#H_RETRY_AFTER} -gt 9 ]] || _ra_s=$((10#$H_RETRY_AFTER))
  elif dc_http_date_epoch _ra_s "$H_RETRY_AFTER"; then
    if ! dc_http_date_epoch _ra_ref "$H_DATE"; then
      dc_now
      _ra_ref="$DC_NOW"
    fi
    _ra_s=$((_ra_s > _ra_ref ? _ra_s - _ra_ref : 0))
  else
    return 1
  fi
  printf -v "$1" '%d' "$_ra_s"
}

# request_key <out_var> <url>: the URL as the server sees it, so each spelling of one URL shares one record.
request_key() {
  local _rk_u="${2%%#*}" _rk_o _rk_p
  if [[ "$_rk_u" =~ ^([A-Za-z]+://[^/?]+)(.*)$ ]]; then
    _rk_p="${BASH_REMATCH[2]}"
    dc_lower _rk_o "${BASH_REMATCH[1]}"
    _rk_u="${_rk_o%:443}${_rk_p:-/}"
  fi
  printf -v "$1" '%s' "$_rk_u"
}

# G_HELD is the longest wait, in seconds, of the URLs the page's record has held; a shorter one never replaces its header.
note_retry_after() {
  if [[ -n "$2" && (-z "$G_HELD" || $1 -ge $G_HELD) ]]; then G_RETRY_AFTER="$2"; fi
}

raise_held() { [[ -n "$G_HELD" && $G_HELD -gt $1 ]] || G_HELD="$1"; }

hold() {
  map_put HELD "$1" "$H_STATUS $2 $H_RETRY_AFTER"
  raise_held "$2"
}

http_get_patient() {
  local key origin="" wait ms told parsed refused held after
  request_key key "$1"
  [[ ! "$key" =~ ^(https://[^/?]+) ]] || origin="${BASH_REMATCH[1]}"
  if map_get HELD "$key" held; then
    read -r held told after <<<"$held"
    note_retry_after "$told" "$after"
    raise_held "$told"
    H_RC=0 H_STATUS="$held" H_EFF="$1" H_CTYPE="" H_CTYPE_LC=""
    return 0
  fi
  while :; do
    http_get "$@"
    [[ $H_RC -eq 0 && ("$H_STATUS" == 429 || ("$H_STATUS" == 503 && -n "$H_RETRY_AFTER")) ]] || return 0
    told=0 parsed=0 refused=0
    if retry_after_wait wait; then told=$wait parsed=1; fi
    note_retry_after "$told" "$H_RETRY_AFTER"
    if [[ -n "$G_IN_HAND" ]]; then
      [[ $told -le $RETRY_AFTER_CAP_S ]] || hold "$key" "$told"
      return 0
    fi
    if [[ $parsed -eq 1 ]]; then
      ms=$((wait * 1000))
      [[ $wait -le $RETRY_AFTER_CAP_S ]] || refused=1
    else
      ms=$((500 * 2 ** G_RETRIES))
      ms=$((ms + RANDOM % (ms + 1)))
      printf -v wait '%d.%03d' $((ms / 1000)) $((ms % 1000))
    fi
    wait_fits "$ms" || refused=1
    if [[ $refused -eq 1 || $G_RETRIES -ge $RETRY_MAX ]] || map_get SPENT "$origin"; then
      hold "$key" "$told"
      map_get SPENT "$origin" || map_put SPENT "$origin" 1
      return 0
    fi
    G_RETRIES=$((G_RETRIES + 1))
    sleep "$wait"
    G_RETRY_MS=$((${G_RETRY_MS:-0} + ms))
    RUN_RETRY_MS=$((RUN_RETRY_MS + ms))
  done
}

wait_fits() { [[ -z "$MAX_RETRY_WAIT" || $((RUN_RETRY_MS + $1)) -le $((MAX_RETRY_WAIT * 1000)) ]]; }

failure_reason() {
  case "$H_RC" in
    63) printf too-large ;;
    97) printf private-address ;;
    96) printf address-unchecked ;;
    *) printf fetch-failed ;;
  esac
}

trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  printf '%s' "${s%"${s##*[![:space:]]}"}"
}

cache_candidate() {
  local url="$1" f
  C_REF="" C_EPOCH="" C_ISO="" C_DATE="" C_CTYPE="" C_CTYPE_LC="" C_FORMAT="" C_ACCEPT="" C_REQ_URL="" C_ETAG="" C_LM=""
  [[ $CACHE -eq 1 ]] || return 0
  shift
  for f in "$@"; do
    dc_lookup "$(dc_key "$url" "$f")" || continue
    [[ -n "$DC_VALIDATED_EPOCH" ]] || continue
    [[ -z "$C_REF" || $DC_VALIDATED_EPOCH -gt $C_EPOCH ]] || continue
    C_REF="$DC_REF" C_EPOCH="$DC_VALIDATED_EPOCH" C_ISO="$DC_VALIDATED" C_DATE="$DC_SERVER_DATE" C_CTYPE="$DC_CTYPE" C_FORMAT="$f"
    dc_lower C_CTYPE_LC "$C_CTYPE"
    C_ACCEPT="$DC_ACCEPT" C_REQ_URL="$DC_REQ_URL" C_ETAG="$DC_ETAG" C_LM="$DC_LM"
  done
}

serve_cached() {
  if ! { [[ -n "$C_EPOCH" ]] && dc_lookup "$C_REF" && cp "$DC_ENTRY/body" "$1"; }; then
    rm -f "$1"
    return 1
  fi
  G_SOURCE=cache G_STATE=read G_REASON="" G_STATUS="$2" G_CTYPE="$DC_CTYPE" G_AT="$DC_RETRIEVED"
  G_VALIDATED="$C_ISO" G_AGE=$((DC_NOW - C_EPOCH)) G_KEY="$DC_KEY"
  G_FORMAT="$DC_FORMAT" G_TITLE="$DC_TITLE" G_QUAR="$DC_QUARANTINED" G_DATE="$C_DATE"
}

settle_unread() {
  local url="$1" dest="$2" reason="$G_REASON" status="$G_STATUS" f
  shift 2
  [[ $CACHE -eq 1 && "$G_STATE" != read ]] || return 0
  case "$reason" in
    fetch-failed | http-5[0-9][0-9] | http-403 | http-429)
      if [[ "$reason" == http-403 || "$reason" == http-429 ]]; then
        [[ $RENDER_FALLBACK -eq 1 && "$DC_CFG_renderer" == firecrawl ]] || return 0
      fi
      [[ $MAX_AGE -gt 0 && -n "$C_REF" ]] || return 0
      ! removal_quarantined "${C_REF%-*}" || return 0
      serve_cached "$dest" "$status" || return 0
      G_STALE=1 G_REASON="$reason"
      ;;
    http-404 | http-410 | redirected-off-origin | redirected-off-path | not-in-index)
      for f in "$@"; do dc_quarantine_reason "$(dc_key "$url" "$f")" "$reason"; done
      ;;
    *) ;;
  esac
}

removal_quarantined() {
  local q="$DC_DIR/keys/${1:0:16}.quarantine"
  [[ -f "$q" ]] && jq -e '(.reason // "retitled") != "retitled"' "$q" >/dev/null 2>&1
}

serve_fresh() {
  local dest="$1" age re
  [[ $CACHE -eq 1 && $MAX_AGE -gt 0 && -n "$C_REF" ]] || return 1
  ! removal_quarantined "${C_REF%-*}" || return 1
  age=$((DC_NOW - C_EPOCH))
  [[ $age -ge 0 && $age -le $MAX_AGE ]] || return 1
  re="$MD_OR_TEXT_CTYPE"
  [[ "$C_FORMAT" != html-converted ]] || re="$HTML_CTYPE"
  [[ $FIXTURE_SET -eq 1 || "$C_CTYPE_LC" =~ $re ]] || return 1
  serve_cached "$dest" ""
}

request() {
  local inm="" ims=""
  if [[ -n "$C_REF" && "$C_ACCEPT" == "$1" && "$C_REQ_URL" == "$2" ]]; then inm="$C_ETAG" ims="$C_LM"; fi
  http_get_patient "$2" "$3" "$1" "$inm" "$ims"
  [[ $H_RC -eq 0 && "$H_STATUS" == 304 && -n "$inm$ims" ]] || return 1
  rm -f "$3"
  dc_confirm "$C_REF" "$(dc_validators "$1" "$2" "${H_ETAG:-$C_ETAG}" "${H_LM:-$C_LM}")" "$H_DATE" || return 1
  C_EPOCH="$DC_VALIDATED_EPOCH" C_ISO="$DC_VALIDATED" C_DATE="$DC_SERVER_DATE"
  [[ -n "$4" ]] || return 0
  serve_cached "$4" 304
}

store() {
  G_VALIDATED="$G_AT" G_AGE=0
  [[ $CACHE -eq 1 ]] || return 0
  if dc_put "$1" "$G_FORMAT" "$2" "$G_CTYPE" "$G_TITLE_HINT" "$G_VALIDATORS" "$G_DATE"; then
    G_AT="$DC_RETRIEVED" G_VALIDATED="$DC_VALIDATED" G_KEY="$DC_KEY" G_TITLE="$DC_TITLE" G_QUAR="$DC_QUARANTINED"
  else
    G_CACHE_ERR="${DC_ERR:-the store refused the write}"
    echo "WARNING: $1 was read but not cached in $DC_DIR: $G_CACHE_ERR" >&2
  fi
}

fixture_read() {
  G_SOURCE=fixture
  if [[ -s "$FIXTURE/$2" ]] && cp "$FIXTURE/$2" "$1"; then
    G_STATE=read G_FORMAT="$3"
    G_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  else
    G_REASON="fixture-missing"
  fi
}

get_doc() {
  local url="$1" dest="$2" ctype_re="$4"
  reset_g
  rm -f "$dest" "$dest.part"
  mkdir -p "$(dirname "$dest")"
  cache_candidate "$url" "$P_FORMAT"
  if [[ -n "$C_REF" && $FIXTURE_SET -eq 0 && ! "$C_CTYPE_LC" =~ $ctype_re ]]; then C_REF=""; fi
  serve_fresh "$dest" && return 0
  if [[ $FIXTURE_SET -eq 1 ]]; then
    fixture_read "$dest" "$3" "$P_FORMAT"
  else
    G_SOURCE=fetch
    if [[ $CURL_MISSING -eq 1 ]]; then
      G_REASON="curl-missing"
      return 0
    fi
    G_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    request "" "$url" "$dest.part" "$dest" && return 0
    G_STATUS="$H_STATUS" G_CTYPE="$H_CTYPE"
    if [[ $H_RC -ne 0 ]]; then
      G_REASON="$(failure_reason)"
    elif [[ "$H_EFF" != "$ORIGIN$P_DOCS_PATH"* && ("$url" != "$INDEX_URL" || "$H_EFF" != "$INDEX_URL") ]]; then
      G_REASON="redirected-off-origin"
    elif [[ ! "$H_STATUS" =~ ^2[0-9][0-9]$ ]]; then
      G_REASON="http-${H_STATUS:-unknown}"
    elif [[ ! "$H_CTYPE_LC" =~ $ctype_re ]]; then
      G_REASON="unexpected-content-type"
    elif [[ ! -s "$dest.part" ]]; then
      G_REASON="empty-body"
    elif mv "$dest.part" "$dest"; then
      G_STATE=read G_FORMAT="$P_FORMAT" G_VALIDATORS="$(dc_validators_or_none "" "$url")" G_DATE="$H_DATE"
    fi
    rm -f "$dest.part"
  fi
  if [[ "$G_STATE" != read ]]; then
    settle_unread "$url" "$dest" "$P_FORMAT"
    return 0
  fi
  store "$url" "$dest"
}

dc_validators_or_none() {
  [[ $CACHE -eq 1 ]] || return 0
  dc_validators "$1" "$2" "$H_ETAG" "$H_LM"
}

url_parts() {
  local u="${1%%#*}"
  [[ "$u" =~ ^([Hh][Tt][Tt][Pp][Ss]://[^/?]+)(.*)$ ]] || return 1
  U_PATH="${BASH_REMATCH[2]}" U_ORIGIN=""
  dc_lower U_ORIGIN "${BASH_REMATCH[1]}"
  [[ "$U_PATH" == "/" || "$U_PATH" != */ ]] || U_PATH="${U_PATH%/}"
  [[ -n "$U_PATH" ]] || U_PATH="/"
}

landed() {
  local o p
  url_parts "$1" || return 1
  o="$U_ORIGIN" p="$U_PATH"
  url_parts "$2" || {
    printf off-origin
    return 0
  }
  if [[ "$U_ORIGIN" != "$o" ]]; then
    printf off-origin
  elif [[ "$U_PATH" != "$p" ]]; then
    printf off-path
  else
    printf same
  fi
}

emit() {
  local sha="" bytes=0 lines=0 file=""
  if [[ "$G_STATE" == read ]]; then
    file="$4"
    sha="$(sha256_of "$file")"
    bytes="$(wc -c <"$file" | tr -d ' ')"
    lines="$(awk 'END { print NR }' "$file")"
  else
    G_FORMAT="" G_TITLE="" G_QUAR="" G_DATE=""
  fi
  jq -cn --arg slug "$1" --arg url "$2" --arg mode "$3" --arg source "$G_SOURCE" --arg at "$G_AT" --arg sha "$sha" \
    --arg status "$G_STATUS" --arg ctype "$G_CTYPE" --argjson bytes "$bytes" --argjson lines "$lines" --arg file "$file" \
    --arg state "$G_STATE" --arg reason "$G_REASON" --arg validated "$G_VALIDATED" --arg age "$G_AGE" --arg key "$G_KEY" \
    --arg format "$G_FORMAT" --arg title "$G_TITLE" --arg quar "$G_QUAR" --arg stale "$G_STALE" --arg sdate "$G_DATE" \
    --arg cerr "$G_CACHE_ERR" --arg after "$G_RETRY_AFTER" --arg waited "$G_RETRY_MS" \
    'def n: if . == "" then null else . end;
     {slug: $slug, url: ($url | n), mode: $mode, source: ($source | n), retrieved: ($at | n),
      validated: ($validated | n), age_seconds: ($age | n | if . == null then null else tonumber end),
      retry_after: ($after | n), retry_wait_seconds: ($waited | n | if . == null then null else tonumber / 1000 end),
      cache_key: ($key | n), sha256: ($sha | n),
      status: ($status | if . == "" then null else tonumber end), content_type: ($ctype | n), bytes: $bytes,
      lines: $lines, file: ($file | n), format: ($format | n), title: ($title | n),
      quarantined: (if $quar == "" then null else $quar == "1" end), stale: ($stale == "1"),
      server_date: ($sdate | n), cache_error: ($cerr | n), state: $state, reason: ($reason | n)}'
}

link_urls() {
  awk '{
    while (match($0, /\]\([^) \t]+\)/)) {
      print substr($0, RSTART + 2, RLENGTH - 3)
      $0 = substr($0, RSTART + RLENGTH)
    }
  }' "$1"
}

index_link() {
  link_urls "$OUT/llms.txt" | awk -v a="${P_DOCS_PATH}en/$1${P_SUFFIX}" -v b="${P_DOCS_PATH}$1${P_SUFFIX}" '{ p = $0; sub(/^([A-Za-z][A-Za-z0-9+.-]*:)?\/\/[^\/]+/, "", p) } p == a || p == b { print; exit }'
}

slug_of() {
  local s="${1#"$ORIGIN$P_DOCS_PATH"}"
  s="${s#en/}"
  printf '%s' "${s%"$P_SUFFIX"}"
}

slug_ok() {
  local LC_ALL=C re='^[a-z0-9_-]+(/[a-z0-9_-]+)*$'
  [[ "$1" =~ $re ]]
}

# A map is two indexed arrays, <name>_K and <name>_V: associative arrays need bash 4.0:
# https://tiswww.case.edu/php/chet/bash/NEWS
map_get() {
  local _mg_i _mg_n _mg_k
  eval "_mg_n=\${#$1_K[@]}"
  for ((_mg_i = 0; _mg_i < _mg_n; _mg_i++)); do
    _mg_k="$1_K[$_mg_i]"
    [[ "${!_mg_k}" == "$2" ]] || continue
    _mg_k="$1_V[$_mg_i]"
    [[ -z "${3:-}" ]] || printf -v "$3" '%s' "${!_mg_k}"
    return 0
  done
  return 1
}
map_put() { eval "$1_K+=(\"\$2\") $1_V+=(\"\$3\")"; }

# shellcheck disable=SC2034 # read and written by name in map_get and map_put
SEEN_K=() SEEN_V=() BUNDLES_K=() BUNDLES_V=()

if [[ "$P_KIND" == url ]]; then
  printf 'null\n' >"$INDEX_REC"
  for ((i = 0; i < ${#TARGETS[@]}; i++)); do
    t="${TARGETS[$i]}"
    m="${TARGET_MODES[$i]}"
    reset_g
    if ! slug="$(generic_slug "$t")"; then
      G_REASON="invalid-url"
      emit "$t" "" "$m" "" >>"$PAGE_RECS"
      continue
    fi
    if ! slug_ok "$slug"; then
      G_REASON="invalid-slug"
      emit "$t" "$t" "$m" "" >>"$PAGE_RECS"
      continue
    fi
    if map_get SEEN "$slug" seen; then
      [[ "$seen" != "${t%%#*}" ]] || continue
      G_REASON="slug-collision"
      emit "$slug" "$t" "$m" "" >>"$PAGE_RECS"
      continue
    fi
    map_put SEEN "$slug" "${t%%#*}"
    get_generic "$t" "$OUT/$slug.md" "$slug.md"
    emit "$slug" "$t" "$m" "$OUT/$slug.md" >>"$PAGE_RECS"
  done
else
  get_doc "$INDEX_URL" "$OUT/llms.txt" llms.txt "$P_INDEX_CTYPE"
  INDEX_STATE="$G_STATE"
  emit index "$INDEX_URL" "" "$OUT/llms.txt" >"$INDEX_REC"

  if [[ $DISCOVER -eq 1 && "$INDEX_STATE" == read ]]; then
    while IFS= read -r u; do
      [[ "$u" == "$ORIGIN$P_DOCS_PATH"*"$P_SUFFIX" ]] || continue
      TARGETS+=("$u")
      TARGET_MODES+=("$MODE")
    done < <(link_urls "$OUT/llms.txt")
  fi

  for ((i = 0; i < ${#TARGETS[@]}; i++)); do
    t="${TARGETS[$i]}"
    m="${TARGET_MODES[$i]}"
    want=""
    slug="${t%"$P_SUFFIX"}"
    if [[ "$t" == *://* ]]; then
      want="${t%%#*}"
      want="${want%%\?*}"
      want="${want%/}"
      [[ "$want" == *"$P_SUFFIX" ]] || want="$want$P_SUFFIX"
      slug="$(slug_of "$want")"
    fi
    ! map_get SEEN "$slug" || continue
    map_put SEEN "$slug" 1
    reset_g
    url=""
    if ! slug_ok "$slug"; then
      G_REASON="invalid-slug"
      emit "$t" "$want" "$m" "" >>"$PAGE_RECS"
      continue
    fi
    rm -f "$OUT/$slug.md"
    if [[ "$INDEX_STATE" != read ]]; then
      G_REASON="index-unread"
    else
      url="$(index_link "$slug")"
      if [[ -z "$url" || (-n "$want" && "$url" != "$want") ]]; then
        G_REASON="not-in-index"
        if [[ $CACHE -eq 1 && -z "$url" ]]; then
          for u in "$want" "$ORIGIN${P_DOCS_PATH}en/$slug$P_SUFFIX" "$ORIGIN$P_DOCS_PATH$slug$P_SUFFIX"; do
            [[ -z "$u" ]] || dc_quarantine_reason "$(dc_key "$u" "$P_FORMAT")" not-in-index
          done
        fi
        url=""
      elif [[ "$url" != "$ORIGIN$P_DOCS_PATH"* ]]; then
        G_REASON="off-origin"
      else
        get_doc "$url" "$OUT/$slug.md" "$slug.md" "$P_PAGE_CTYPE"
      fi
    fi
    emit "$slug" "$url" "$m" "$OUT/$slug.md" >>"$PAGE_RECS"
  done
fi

claude_bin="${FETCH_DOCS_CLAUDE_BIN-$(command -v claude 2>/dev/null || true)}"
claude_version=""
if [[ -n "$claude_bin" && -f "$claude_bin" ]]; then
  raw="$(with_timeout 30 "$claude_bin" --version 2>/dev/null </dev/null | head -n 1)"
  [[ "$raw" =~ ([0-9]+\.[0-9]+\.[0-9]+) ]] && claude_version="${BASH_REMATCH[1]}"
fi

jq -n --arg v "$claude_version" --slurpfile idx "$INDEX_REC" --slurpfile pages "$PAGE_RECS" --arg cd "$CACHE_DISABLED" \
  '{claude_version: $v, index: $idx[0], pages: $pages, cache_disabled: (if $cd == "" then null else $cd end)}' >"$MANIFEST.tmp" ||
  die "could not write $MANIFEST"
mv "$MANIFEST.tmp" "$MANIFEST" || die "could not write $MANIFEST"
