# shellcheck shell=bash

_CFG_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_CFG_LIB="${_CFG_LIB%/*/*/*}/lib"

# shellcheck source=plugins/attribution/lib/config-root.sh
source "$_CFG_LIB/config-root.sh"
# shellcheck source=plugins/attribution/lib/opt-value.sh
source "$_CFG_LIB/opt-value.sh"

json_str_to() {
  local -n _js_dest="$1"
  local _js="$2" _js_code _js_hex _js_char
  _js="${_js//\\/\\\\}"
  _js="${_js//\"/\\\"}"
  _js="${_js//$'\t'/\\t}"
  _js="${_js//$'\r'/\\r}"
  _js="${_js//$'\n'/\\n}"
  if [[ "$_js" == *[[:cntrl:]]* ]]; then
    for _js_code in {1..31}; do
      printf -v _js_hex '%02x' "$_js_code"
      printf -v _js_char '%b' "\\x$_js_hex"
      _js="${_js//"$_js_char"/\\u00$_js_hex}"
    done
  fi
  # shellcheck disable=SC2034  # nameref: writes the caller's variable
  _js_dest="\"$_js\""
}

json_str() {
  local quoted
  json_str_to quoted "$1"
  printf '%s' "$quoted"
}

dir_of() {
  local p="$1"
  while [[ "$p" == */ && "$p" != / ]]; do p="${p%/}"; done
  if [[ "$p" != */* ]]; then
    REPLY="."
    return
  fi
  p="${p%/*}"
  while [[ "$p" == */ ]]; do p="${p%/}"; done
  REPLY="${p:-/}"
}

CFG_USER_CONFIG_KEYS=(budgets.searches_per_candidate budgets.fetches_per_candidate
  budgets.corpus_fetch_ceiling judge_samples accuracy.nomination_passes
  accuracy.judge_lens_diversity accuracy.review_agents accuracy.deep_research_on_exhaustion)
declare -A CFG_USER_CONFIG=()

cfg_user_config() {
  local key="${1%%=*}" value="${1#*=}" known
  [[ "$1" == *=* ]] || return 1
  for known in "${CFG_USER_CONFIG_KEYS[@]}"; do
    [[ "$key" == "$known" ]] || continue
    [[ -z "$value" || "$value" == *"\${user_config."* ]] || CFG_USER_CONFIG["$key"]="$value"
    return 0
  done
  return 1
}

cfg_layers_init() {
  local config_root="$1" home="docs/conventions" resolved name
  CFG_LAYERS=()
  [[ "${#CFG_USER_CONFIG[@]}" -eq 0 ]] || CFG_LAYERS+=(userConfig)
  if [[ "$(config_root_classify "$config_root")" == repo ]]; then
    if resolved="$(bash "$_CFG_LIB/resolve-convention-home.sh" --root "$config_root" 2>/dev/null)" && [[ -n "$resolved" ]]; then
      home="$resolved"
    fi
    for name in attribution attribution.local; do
      cfg_layer_add "$config_root/$home/$name.yaml"
    done
  fi
}

cfg_layer_add() {
  local path="$1" layer
  [[ -f "$path" ]] || return 0
  for layer in ${CFG_LAYERS[@]+"${CFG_LAYERS[@]}"}; do
    [[ "$layer" != userConfig ]] || continue
    config_root_paths_same "$layer" "$path" && return 0
  done
  if ! bash "$_CFG_LIB/parse-concern-value.sh" --strict "$path" __probe__ >/dev/null 2>&1; then
    echo "attribution: $path does not parse (quote a value that starts with *, & or !); its settings are not read" >&2
    return 0
  fi
  CFG_LAYERS+=("$path")
}

# shellcheck disable=SC2034  # read by the sourcing script
CFG_SOURCE=""

cfg_scalar() {
  local -n _cfg_dest="$1"
  local _cfg_key="$2" _cfg_ere="${3:-}" _cfg_layer _cfg_v _cfg_out="${4:-}" _cfg_src=""
  for _cfg_layer in ${CFG_LAYERS[@]+"${CFG_LAYERS[@]}"}; do
    if [[ "$_cfg_layer" == userConfig ]]; then
      _cfg_v="${CFG_USER_CONFIG[$_cfg_key]-}"
    else
      _cfg_v="$(bash "$_CFG_LIB/parse-concern-value.sh" --strict "$_cfg_layer" "$_cfg_key" 2>/dev/null)" || continue
    fi
    _cfg_v="${_cfg_v//$'\r'/}"
    [[ -n "$_cfg_v" ]] || continue
    [[ -z "$_cfg_ere" || "$_cfg_v" =~ $_cfg_ere ]] || continue
    _cfg_out="$_cfg_v"
    _cfg_src="$_cfg_layer"
  done
  CFG_SOURCE="$_cfg_src"
  # shellcheck disable=SC2034  # nameref: writes the caller's variable
  _cfg_dest="$_cfg_out"
}

cfg_list() {
  local -n _cfg_arr="$1"
  local _cfg_key="$2" _cfg_layer _cfg_v _cfg_src="" _cfg_bom=$'\xEF\xBB\xBF'
  for _cfg_layer in ${CFG_LAYERS[@]+"${CFG_LAYERS[@]}"}; do
    [[ "$_cfg_layer" != userConfig ]] || continue
    grep -Eq "^(${_cfg_bom})?[\"']?${_cfg_key}[\"']?[[:space:]]*:" "$_cfg_layer" 2>/dev/null || continue
    _cfg_v="$(bash "$_CFG_LIB/parse-concern-value.sh" --strict --list "$_cfg_layer" "$_cfg_key" 2>/dev/null)" || continue
    _cfg_v="${_cfg_v//$'\r'/}"
    _cfg_src="$_cfg_layer"
    if [[ -n "${_cfg_v//[[:space:]]/}" ]]; then
      mapfile -t _cfg_arr <<<"$_cfg_v"
    else
      # shellcheck disable=SC2034  # nameref: clears the caller's array
      _cfg_arr=()
    fi
  done
  # shellcheck disable=SC2034  # read by the sourcing script
  CFG_SOURCE="$_cfg_src"
}

cfg_from_label() {
  if [[ -z "$1" ]]; then
    printf '(bundled default)'
  else
    printf '(from %s)' "$1"
  fi
}

cfg_layers_print() {
  local layer
  echo "Config layers (later refines earlier):"
  if [[ "${#CFG_LAYERS[@]}" -eq 0 ]]; then
    echo "  (none; bundled defaults)"
  else
    for layer in "${CFG_LAYERS[@]}"; do echo "  $layer"; done
  fi
}

# and the expiry check agree. A program that uses it calls stamp_init() in BEGIN.
# shellcheck disable=SC2016,SC2034  # awk text, read by the sourcing script
STAMP_AWK='
function stamp_init() {
  # Every date token starts a word: an edge class names what may sit before it.
  ISO_RE = "[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]"
  ISO_EDGE = "[^0-9a-z_]"
  SLASH_RE = "[0-9]+/[0-9]+/[0-9]+"
  SLASH_EDGE = "[^0-9a-z_/]"
  MONTH_RE = "(january|february|march|april|june|july|august|september|october|november|december)"
  ABBR_RE = "(jan|feb|mar|apr|jun|jul|aug|sep|oct|nov|dec)[^a-z]"
  WORD_EDGE = "[^a-z]"
}

function guard_operands(   i) {
  for (i = 1; i < ARGC; i++) {
    if (ARGV[i] !~ /^(\.\/\/)*[A-Za-z_][A-Za-z0-9_:]*=/) continue
    guarded[".//" ARGV[i]] = ARGV[i]
    ARGV[i] = ".//" ARGV[i]
  }
}
function operand_name(name) {
  return (name in guarded) ? guarded[name] : name
}

# bmatch(s, re, edge): match(s, re), but only where re starts a word: at the
# start of s or after a character in the class edge, so "march" in "unmarched"
# and "dec" in "codec" are not months. On a match RSTART and RLENGTH describe
# re alone, never the boundary character before it; each edge class excludes
# every character re can start with, which is what lets the two be told apart.
function bmatch(s, re, edge) {
  if (!match(s, "(^|" edge ")" re)) return 0
  if (substr(s, RSTART, 1) ~ ("^" edge "$")) { RSTART++; RLENGTH-- }
  return 1
}

# may_form(w, worig): does this window carry the MONTH May rather than the
# ordinary English modal? "w" is the lowered window and "worig" the same span of
# the original line, which is where the discriminating signal lives.
#
# Two signals separate the two words, and either one alone is enough:
#
#   A digit beside it. Every date form carries one ("may 2026", "may 17",
#   "17 may") and the modal does not. Case-blind, so it is what an ALL-CAPS
#   heading falls back on.
#
#   A capital M on the original line. In edited prose the month is capitalized
#   and the modal is not, and the rest of the scan works from a lowered copy
#   that throws that signal away. This is what admits a digitless month date,
#   "Verified this May", as a digitless "Verified in June" is admitted.
#
# Known costs: a capitalized modal opening a sentence or a markdown table cell
# ("May the build stay green") reads as a month, and ALL-CAPS defeats case, so a
# digitless ALL-CAPS May date stays invisible.
#
# The two signals share ONE RSTART, and the caller reads it to decide whether
# the match began inside the window or out in the 9 characters of slack. So both
# are evaluated and the LEFTMOST wins, with RSTART and RLENGTH left describing
# that match — never the one this function passed over.
#
# A false return leaves RSTART = 0 and RLENGTH = -1, the values awk itself sets
# after a failed match, so a caller cannot read a stale offset off a window this
# function rejected.
function may_form(w, worig,   ds, dl, cs, cl) {
  ds = 0; dl = 0
  # A leading boundary on the month-first form, so "dismay: 3" is not a date.
  # The match then starts on the boundary character, which is skipped.
  if (match(w, /(^|[^a-z])may[^a-z]*[0-9]|[0-9][^a-z]*may/)) {
    ds = RSTART; dl = RLENGTH
    if (substr(w, ds, 1) !~ /[a-z0-9]/) { ds++; dl-- }
  }
  # No leading boundary, matching the abbreviation rule below: a capital M after
  # a letter is not a word anyone writes. The trailing one is load-bearing, or
  # "Maybe" opening a sentence reads as a date.
  cs = 0; cl = 0
  if (match(worig, /May([^a-z]|$)/)) { cs = RSTART; cl = RLENGTH }
  # w and worig are the same span cut at the same offsets, so the two offsets are
  # directly comparable. A tie keeps the digit match: it cuts the window after
  # the digit rather than before it, and "May 2026" ties on every line that
  # carries one.
  if (ds > 0 && (cs == 0 || ds <= cs)) { RSTART = ds; RLENGTH = dl; return 1 }
  if (cs > 0) { RSTART = cs; RLENGTH = cl; return 1 }
  RSTART = 0; RLENGTH = -1
  return 0
}

# year_form(w): does this window carry a bare year, or a year and month, as a
# date? A year is four digits standing alone: not inside a longer token
# ("SC2034", "20260901T100000Z", "Finder_2024"), and the first number after the
# keyword, so "verified real (item 9, 2025" is prose that mentions a year, not
# a stamp. A year after max_year is prose ("holds through 2077"), since no
# stamp is dated in the future, and so is any number after it; a caller with no
# reference date leaves max_year unset and keeps such a line. On a match RSTART
# is the offset of the year and RLENGTH is 4, or 7 when "-MM" follows, so the
# classifier can tell "2026-07" from "2026". A false return leaves RSTART = 0
# and RLENGTH = -1.
function year_form(w,   off, s, pre, post) {
  off = 0
  while (match(substr(w, off + 1), /(19|20)[0-9][0-9]/)) {
    s = off + RSTART
    if (substr(w, 1, s - 1) ~ /[0-9]/) break
    pre = (s > 1) ? substr(w, s - 1, 1) : ""
    post = substr(w, s + 4, 1)
    if (pre !~ /[0-9a-z_]/ && post !~ /[0-9a-z_]/) {
      if (max_year != "" && substr(w, s, 4) + 0 > max_year) break
      RSTART = s; RLENGTH = 4
      if (substr(w, s + 4, 3) ~ /^-[0-9][0-9]/ && substr(w, s + 7, 1) !~ /[0-9]/) RLENGTH = 7
      return 1
    }
    off = s
  }
  RSTART = 0; RLENGTH = -1
  return 0
}

# "read" is an ordinary English verb, so it gets a 30-character window rather
# than 60. That still admits the real forms ("read <ISO>", "read on <ISO>",
# "read of the page on <ISO>") while prose with a later year falls out.
#
# next_keyword(low, off): the offset just past the first stamp keyword in the
# lowered line after offset off, or 0 when none is left. Sets kwlen to the
# window length of that keyword.
function next_keyword(low, off,   pos, kw, s) {
  while (1) {
    if (!match(substr(low, off + 1), \
      /(^|[^a-z-])(verified|re-verified|docs-verified|last-verified|checked|confirmed|probed|measured|read|as[ -]of|current as of)([^a-z]|$)/))
      return 0
    pos = off + RSTART + RLENGTH - 1
    kw = substr(low, off + RSTART, RLENGTH)
    # "read" inside an identifier ("cache_read_input_tokens") is a name, not the verb.
    # Underscores that wrap the word alone ("_read_", Markdown emphasis) are not a name.
    s = off + RSTART
    if (kw ~ /_read|read_/ &&
        ((substr(kw, 1, 1) == "_" && s > 1 && substr(low, s - 1, 1) ~ /[a-z0-9]/) ||
         (substr(kw, length(kw), 1) == "_" && substr(low, pos + 1, 1) ~ /[a-z0-9]/))) {
      off = pos
      continue
    }
    kwlen = (kw ~ /read/) ? 30 : 60
    return pos
  }
}

# keyword_window(line): the window of the first keyword that has a date in it,
# cut at the end of that date, or "" when the line is not a stamp line.
function keyword_window(line,   low, pos, wlen) {
  low = tolower(line)
  pos = 0
  while ((pos = next_keyword(low, pos)) > 0) {
    wlen = kwlen
    # The window is a distance from the keyword, not a cut through the text: a
    # date that STARTS inside it is read whole. So slice wlen plus 9 characters,
    # one short of the 10-character ISO date, and require each match to begin at
    # or before wlen. win_orig is the same span of the original line (tolower()
    # keeps length), read by may_form() for the capital May.
    win = substr(low, pos, wlen + 9)
    win_orig = substr(line, pos, wlen + 9)
    # Every form below needs a digit or a month stem; without one, skip the costly tests.
    if (win !~ /[0-9]|jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec/) continue
    # The first accepted test leaves RSTART and RLENGTH on its own match, and the
    # window is cut there, so a caller never classifies on a match in the slack.
    # The digit half of may_form() is unbounded in length, so a contrived "may" +
    # 10 or more non-letters + year starting at exactly wlen outruns the slack.
    if ((bmatch(win, ISO_RE, ISO_EDGE) && RSTART <= wlen) ||
        (bmatch(win, SLASH_RE, SLASH_EDGE) && RSTART <= wlen) ||
        (bmatch(win, MONTH_RE, WORD_EDGE) && RSTART <= wlen) ||
        (may_form(win, win_orig) && RSTART <= wlen) ||
        (bmatch(win, ABBR_RE, WORD_EDGE) && RSTART <= wlen) ||
        (year_form(win) && RSTART <= wlen))
      return substr(win, 1, RSTART + RLENGTH - 1)
  }
  return ""
}
'
