#!/usr/bin/env bash
# Exit: 0 on a clean run (with findings or none), 2 on usage or input error.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ ! -r "$SCRIPT_DIR/lib.sh" ]]; then
  echo "check-stamps.sh: cannot read $SCRIPT_DIR/lib.sh" >&2
  for arg in "$@"; do
    if [[ "$arg" == "--show-config" ]]; then
      echo "detector unavailable"
      exit 0
    fi
  done
  exit 2
fi
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

FILES=()
PATHS_FILE=""
EXPIRY_OVERRIDE=""
TRIGGER_LESS_FLAG=0
AS_OF=""
SHOW_CONFIG=0
REPO_ARG=""
JSON=0
HANDOFF_SCRIPT="skills/audit/scripts/check-stamps.sh"

usage() {
  cat <<'EOF'
check-stamps.sh — flag expired verification stamps; decline what does not parse.

Usage:
  check-stamps.sh [files...] [--paths-file F] [--expiry-days N]
                  [--trigger-less] [--as-of YYYY-MM-DD] [--show-config]
                  [--repo DIR] [--json] [--unattended]

  files...        markdown to check (default: tracked markdown in this repo;
                  the audit flow supplies list-corpus.sh's output instead)
  --paths-file F  read the file list from F, one path per line
  --expiry-days N override the configured window (default 180)
  --trigger-less  also flag dated stamps whose surface states no recheck
                  trigger; off unless this flag or config enables it
  --as-of DATE    the reference date (default: today), so a run is reproducible
  --show-config   print the effective config per layer, then exit

  Read-only flags (docs/contracts/candidate-handoff/README.md):
  --repo DIR      read root: its tracked markdown is the default corpus, its
                  config applies, and relative files resolve against it
  --json          print one candidate-handoff/v1 envelope instead: one
                  candidate per finding, unparsed stamps as gaps[]
  --unattended    strictly read-only, never prompts (git optional locks and
                  prompts off)

Output: JSON on stdout — {as_of, expiry_days, trigger_less_check, findings,
declined, counts}, or with --json the envelope. Diagnostics go to stderr.
With --json, a missing git, a read root outside git and an empty corpus are
gaps[] in an envelope that exits 0; --json with --show-config is exit 2.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --paths-file)
      require_opt_value "check-stamps.sh" "$@"
      PATHS_FILE="$2"
      shift 2
      ;;
    --expiry-days)
      require_opt_value "check-stamps.sh" "$@"
      EXPIRY_OVERRIDE="$2"
      shift 2
      ;;
    --as-of)
      require_opt_value "check-stamps.sh" "$@"
      AS_OF="$2"
      shift 2
      ;;
    --trigger-less)
      TRIGGER_LESS_FLAG=1
      shift
      ;;
    --show-config)
      SHOW_CONFIG=1
      shift
      ;;
    --repo)
      require_opt_value "check-stamps.sh" "$@"
      REPO_ARG="$2"
      shift 2
      ;;
    --json)
      JSON=1
      shift
      ;;
    --unattended)
      export GIT_OPTIONAL_LOCKS=0 GIT_TERMINAL_PROMPT=0
      shift
      ;;
    --help | -h)
      usage
      exit 0
      ;;
    -*)
      echo "check-stamps.sh: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
    *)
      FILES+=("$1")
      shift
      ;;
  esac
done

if [[ -n "$EXPIRY_OVERRIDE" && ! "$EXPIRY_OVERRIDE" =~ ^[0-9]+$ ]]; then
  echo "check-stamps.sh: --expiry-days takes a whole number of days" >&2
  exit 2
fi
if [[ -n "$AS_OF" && ! "$AS_OF" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
  echo "check-stamps.sh: --as-of takes an ISO 8601 date (YYYY-MM-DD)" >&2
  exit 2
fi
if [[ "$JSON" -eq 1 && "$SHOW_CONFIG" -eq 1 ]]; then
  echo "check-stamps.sh: --json prints a run's envelope; it does not combine with --show-config" >&2
  exit 2
fi
[[ -n "$AS_OF" ]] || AS_OF="$(date +%Y-%m-%d)"

now_ms() {
  local ms
  ms="$(date +%s%3N 2>/dev/null)"
  if [[ "$ms" =~ ^[0-9]+$ ]]; then
    printf '%s' "$ms"
  else
    printf '%s000' "$(date +%s)"
  fi
}
START_MS="$(now_ms)"

if [[ -n "$REPO_ARG" ]]; then
  if [[ ! -d "$REPO_ARG" ]]; then
    echo "check-stamps.sh: --repo is not a directory: $REPO_ARG" >&2
    exit 2
  fi
  [[ -n "$PATHS_FILE" && "$PATHS_FILE" != /* ]] && PATHS_FILE="$PWD/$PATHS_FILE"
  if ! REPO_ROOT="$(cd "$REPO_ARG" && pwd -P)" || ! cd "$REPO_ROOT"; then
    echo "check-stamps.sh: --repo cannot be entered: $REPO_ARG" >&2
    exit 2
  fi
  CONFIG_ROOT="$REPO_ROOT"
else
  REPO_ROOT="$(git -c core.fsmonitor= rev-parse --show-toplevel 2>/dev/null || pwd)"
  CONFIG_ROOT="${CLAUDE_PROJECT_DIR:-$REPO_ROOT}"
fi

repo_identity() {
  local url
  url="$(git -c core.fsmonitor= -C "$1" remote get-url origin 2>/dev/null | tr -d '\r')"
  url="${url%.git}"
  # Only the path of an origin URL is printed: the host, and any userinfo
  # (a token or password) before it, never reach the envelope. A URL with a
  # scheme but no path, or any other form carrying an "@", falls back to the
  # read root's absolute path.
  if [[ "$url" =~ ^[A-Za-z][A-Za-z0-9+.-]*://[^/]*/(.+)$ ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
  elif [[ "$url" =~ ^[^@/]+@[^:/]+:(.+)$ ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
  elif [[ -n "$url" && "$url" != *://* && "$url" != *@* ]]; then
    printf '%s' "$url"
  else
    printf '%s' "$1"
  fi
}

print_envelope() {
  local e=$(($(now_ms) - START_MS))
  ((e >= 0)) || e=0
  printf '{"schema_version":"candidate-handoff/v1","producer":{"plugin":"attribution","skill":"audit","script":"%s"},"repo":%s,"status":"%s","elapsed_ms":%s,"candidates":[%s],"gaps":[%s]}\n' \
    "$HANDOFF_SCRIPT" "$(json_str "$(repo_identity "$REPO_ROOT")")" "$1" "$e" "$2" "$3"
}

gap_json() {
  printf '{"code":"%s","surface":%s,"detail":%s}' "$1" "$(json_str "$2")" "$(json_str "$3")"
}

corpus_fails() {
  echo "check-stamps.sh: $3" >&2
  if [[ "$JSON" -eq 1 ]]; then
    print_envelope gap "" "$(gap_json "$1" "$2" "$3")"
    exit 0
  fi
}

cfg_layers_init "$CONFIG_ROOT"

DEFAULT_EXPIRY_DAYS=180
EXPIRY_DAYS="" TRIGGER_LESS=""
cfg_scalar EXPIRY_DAYS stamp_expiry_days
EXPIRY_FROM="$CFG_SOURCE"
if [[ ! "$EXPIRY_DAYS" =~ ^[0-9]+$ ]]; then
  EXPIRY_DAYS="$DEFAULT_EXPIRY_DAYS"
  EXPIRY_FROM=""
fi
if [[ -n "$EXPIRY_OVERRIDE" ]]; then
  EXPIRY_DAYS="$EXPIRY_OVERRIDE"
  EXPIRY_FROM="--expiry-days"
fi

cfg_scalar TRIGGER_LESS trigger_less_stamp_check
TRIGGER_LESS_FROM="$CFG_SOURCE"
if [[ "$TRIGGER_LESS" != "true" && "$TRIGGER_LESS" != "false" ]]; then
  TRIGGER_LESS_FROM=""
fi
if [[ "$TRIGGER_LESS_FLAG" -eq 1 ]]; then
  TRIGGER_LESS_CHECK=1
  TRIGGER_LESS_FROM="--trigger-less"
elif [[ "$TRIGGER_LESS" == "true" ]]; then
  TRIGGER_LESS_CHECK=1
else
  TRIGGER_LESS_CHECK=0
fi
TRIGGER_LESS_BOOL=false
[[ "$TRIGGER_LESS_CHECK" -eq 1 ]] && TRIGGER_LESS_BOOL=true

if [[ "$SHOW_CONFIG" -eq 1 ]]; then
  cfg_layers_print
  echo "Effective: stamp_expiry_days=$EXPIRY_DAYS $(cfg_from_label "$EXPIRY_FROM")"
  echo "Effective: trigger_less_stamp_check=$TRIGGER_LESS_BOOL $(cfg_from_label "$TRIGGER_LESS_FROM")"
  echo "Effective: as_of=$AS_OF"
  exit 0
fi

if [[ -n "$PATHS_FILE" ]]; then
  if [[ ! -r "$PATHS_FILE" ]]; then
    echo "check-stamps.sh: cannot read --paths-file: $PATHS_FILE" >&2
    exit 2
  fi
  while IFS= read -r line; do
    [[ -n "$line" ]] && FILES+=("$line")
  done <"$PATHS_FILE"
fi

if [[ "${#FILES[@]}" -eq 0 ]]; then
  if [[ "$JSON" -eq 1 ]]; then
    command -v git >/dev/null 2>&1 ||
      corpus_fails tool-missing git "git is not on PATH, so the tracked markdown under $REPO_ROOT cannot be listed"
    [[ "$(git -c core.fsmonitor= -C "$REPO_ROOT" rev-parse --is-inside-work-tree 2>/dev/null)" == true ]] ||
      corpus_fails not-a-repository git "$REPO_ROOT is not inside a git work tree, so no tracked markdown can be listed"
  fi
  while IFS= read -r line; do
    [[ -n "$line" ]] && FILES+=("$REPO_ROOT/$line")
  done < <(git -c core.fsmonitor= -C "$REPO_ROOT" -c core.quotePath=false ls-files -- '*.md' 2>/dev/null)
fi

for f in ${FILES[@]+"${FILES[@]}"}; do
  if [[ ! -f "$f" ]]; then
    echo "check-stamps.sh: not a readable file: $f" >&2
    exit 2
  fi
done

if [[ "${#FILES[@]}" -eq 0 ]]; then
  corpus_fails no-markdown "$REPO_ROOT" "no files to check under $REPO_ROOT; this is an empty corpus, not a clean tree"
fi

RECORDS="$(LC_ALL=C awk \
  -v as_of="$AS_OF" -v window="$EXPIRY_DAYS" '
function days_from_civil(y, m, d,   era, yoe, doy, doe) {
  if (m <= 2) y -= 1
  era = int((y >= 0 ? y : y - 399) / 400)
  yoe = y - era * 400
  doy = int((153 * (m + (m > 2 ? -3 : 9)) + 2) / 5) + d - 1
  doe = yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy
  return era * 146097 + doe - 719468
}

function valid_date(y, m, d,   md) {
  if (m < 1 || m > 12 || d < 1) return 0
  md = 31
  if (m == 4 || m == 6 || m == 9 || m == 11) md = 30
  if (m == 2) md = ((y % 4 == 0 && y % 100 != 0) || y % 400 == 0) ? 29 : 28
  return d <= md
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

function tsv(s) {
  gsub(/[\t\r]/, " ", s)
  return s
}

function flush(   i) {
  if (current == "") return
  for (i = 1; i <= n_par; i++)
    printf("P\t%s\t%d\t%s\t%d\t%d\n", current, p_line[i], p_date[i], p_days[i], has_trigger)
  for (i = 1; i <= n_dec; i++)
    printf("D\t%s\t%d\t%s\t%s\n", current, d_line[i], d_reason[i], d_text[i])
}

function reset(name) {
  current = name
  n_par = 0; n_dec = 0; has_trigger = 0
  delete p_line; delete p_date; delete p_days
  delete d_line; delete d_reason; delete d_text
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
# Both scripts carry this rule, so the cross-script agreement the suites assert is
# blind to a defect they share: the two agree, on the wrong count. Both suites
# therefore pin the count itself as well as the agreement.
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
# a stamp. A year after the --as-of year is prose ("holds through 2077"), since
# no stamp is dated in the future, and so is any number after it. On a match
# RSTART is the offset of the year and RLENGTH is 4, or 7 when "-MM" follows, so
# the classifier can tell "2026-07" from "2026". A false return leaves RSTART =
# 0 and RLENGTH = -1. extract-breadcrumbs.sh carries the same test without the
# "-MM" extension or the as-of bound, which it has no reference date for.
function year_form(w,   off, s, pre, post) {
  off = 0
  while (match(substr(w, off + 1), /(19|20)[0-9][0-9]/)) {
    s = off + RSTART
    if (substr(w, 1, s - 1) ~ /[0-9]/) break
    pre = (s > 1) ? substr(w, s - 1, 1) : ""
    post = substr(w, s + 4, 1)
    if (pre !~ /[0-9a-z_]/ && post !~ /[0-9a-z_]/) {
      if (substr(w, s, 4) + 0 > max_year) break
      RSTART = s; RLENGTH = 4
      if (substr(w, s + 4, 3) ~ /^-[0-9][0-9]/ && substr(w, s + 7, 1) !~ /[0-9]/) RLENGTH = 7
      return 1
    }
    off = s
  }
  RSTART = 0; RLENGTH = -1
  return 0
}

# The stamp keyword list, the month list and may_form() are shared with
# extract-breadcrumbs.sh so the inventory and the check agree on which lines
# are candidates: change one, change the other.
#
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

function keyword_window(line,   low, pos, wlen) {
  low = tolower(line)
  pos = 0
  while ((pos = next_keyword(low, pos)) > 0) {
    wlen = kwlen
    # The window is a distance from the keyword, not a cut through the text: a
    # date that STARTS inside it is read whole. So slice wlen plus 9 characters,
    # one short of the 10-character ISO date, and require each match to begin at
    # or before wlen. Each test returns the window cut at the end of its own
    # match, so the caller classifies on that match, never on one in the slack.
    # win_orig is the same span of the original line (tolower() keeps length),
    # read by may_form() for the capital May.
    win = substr(low, pos, wlen + 9)
    win_orig = substr(line, pos, wlen + 9)
    if (bmatch(win, ISO_RE, ISO_EDGE) && RSTART <= wlen) return substr(win, 1, RSTART + RLENGTH - 1)
    if (bmatch(win, SLASH_RE, SLASH_EDGE) && RSTART <= wlen) return substr(win, 1, RSTART + RLENGTH - 1)
    if (bmatch(win, MONTH_RE, WORD_EDGE) && RSTART <= wlen) return substr(win, 1, RSTART + RLENGTH - 1)
    # may_form() leaves RSTART on the leftmost of its two signals. Its digit
    # half is unbounded in length, so a contrived "may" + 10 or more
    # non-letters + year starting at exactly wlen outruns the slack; no corpus
    # line has that form.
    if (may_form(win, win_orig) && RSTART <= wlen) return substr(win, 1, RSTART + RLENGTH - 1)
    if (bmatch(win, ABBR_RE, WORD_EDGE) && RSTART <= wlen) return substr(win, 1, RSTART + RLENGTH - 1)
    if (year_form(win) && RSTART <= wlen) return substr(win, 1, RSTART + RLENGTH - 1)
  }
  return ""
}

# stamp_iso(line): the date of the stamp on a line that may carry several. Every
# valid ISO date starting inside the window of any stamp keyword is read, and the
# latest one on or before --as-of wins: "Verified the 2025-01-01 fix; as of
# 2026-08-01 current" is stamped 2026-08-01, and the future deadline in
# "Verified 2026-01-01 that the 2027-06-01 deadline holds" cannot hide an
# expired stamp. A line whose every valid date is in the future takes the
# latest of those, which never expires. "" when the line has no valid date.
function stamp_iso(line,   low, pos, w, off, s, d, p, best, future) {
  low = tolower(line)
  pos = 0; best = ""; future = ""
  while ((pos = next_keyword(low, pos)) > 0) {
    w = substr(low, pos, kwlen + 9)
    off = 0
    while (bmatch(substr(w, off + 1), ISO_RE, ISO_EDGE) && off + RSTART <= kwlen) {
      s = off + RSTART
      # bmatch() accepts a date at the start of the substring, but past the
      # first pass that start is mid-window: the character before it in w
      # must still be an edge, so "2026-01-012026-02-01" yields one date.
      if (s > 1 && substr(w, s - 1, 1) !~ ("^" ISO_EDGE "$")) { off = s; continue }
      d = substr(w, s, 10)
      split(d, p, "-")
      if (valid_date(p[1] + 0, p[2] + 0, p[3] + 0)) {
        if (d <= as_of) { if (d > best) best = d }
        else if (d > future) future = d
      }
      off = s + 9
    }
  }
  return (best != "") ? best : future
}

BEGIN {
  split(as_of, a, "-")
  today = days_from_civil(a[1] + 0, a[2] + 0, a[3] + 0)
  max_year = a[1] + 0
  # Every date token starts a word: an edge class names what may sit before it.
  ISO_RE = "[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]"
  ISO_EDGE = "[^0-9a-z_]"
  SLASH_RE = "[0-9]+/[0-9]+/[0-9]+"
  SLASH_EDGE = "[^0-9a-z_/]"
  MONTH_RE = "(january|february|march|april|june|july|august|september|october|november|december)"
  ABBR_RE = "(jan|feb|mar|apr|jun|jul|aug|sep|oct|nov|dec)[^a-z]"
  WORD_EDGE = "[^a-z]"
  current = ""
}

FNR == 1 { flush(); reset(FILENAME) }

# A recheck trigger anywhere on the surface clears every stamp in it.
# Interval expressions ({0,4}) are avoided throughout this program: mawk panics
# on them at compile time, and the panic is silent enough that the scan just
# returns nothing. `[^a-z]*` carries the same intent portably.
tolower($0) ~ /((recheck|re-check|revisit|re-derivation|reopening|re-trigger)[^a-z]*trigger)|(trigger[^a-z]*(for|is|:))|(what would reopen)/ {
  has_trigger = 1
}

# The inline clause `recheck when <condition>` and the `Recheck:` label (bold or
# plain) also state a trigger, but only with a condition after them: a bare
# `recheck` does not.
tolower($0) ~ /recheck[ \t]+when[ \t]+[^ \t]|recheck\**:\**[ \t]*[^ \t*]/ {
  has_trigger = 1
}

{
  win = keyword_window($0)
  if (win == "") next

  iso = stamp_iso($0)
  if (iso != "") {
    split(iso, p, "-")
    n_par++
    p_line[n_par] = FNR
    p_date[n_par] = iso
    p_days[n_par] = today - days_from_civil(p[1] + 0, p[2] + 0, p[3] + 0) - window
    next
  }
  if (bmatch(win, ISO_RE, ISO_EDGE)) {
    n_dec++; d_line[n_dec] = FNR; d_reason[n_dec] = "invalid"; d_text[n_dec] = tsv($0)
    next
  }

  n_dec++
  d_line[n_dec] = FNR
  d_text[n_dec] = tsv($0)
  if (bmatch(win, SLASH_RE, SLASH_EDGE)) d_reason[n_dec] = "slash"
  else if (bmatch(win, MONTH_RE, WORD_EDGE)) d_reason[n_dec] = "month"
  # The same may_form() the window test used, on win_orig re-cut to the length
  # of the accepted window, so a capital May in the slack cannot relabel a
  # bare-year decline as a month.
  else if (may_form(win, substr(win_orig, 1, length(win)))) d_reason[n_dec] = "month"
  else if (bmatch(win, ABBR_RE, WORD_EDGE)) d_reason[n_dec] = "month"
  else if (win ~ /(19|20)[0-9][0-9]-[0-9][0-9]$/) d_reason[n_dec] = "yearmonth"
  else d_reason[n_dec] = "year"
}

END { flush() }
' ${FILES[@]+"${FILES[@]}"})"

reason_text() {
  case "$1" in
    month) printf 'unparsed stamp date: month name form, not ISO 8601 (YYYY-MM-DD)' ;;
    slash) printf 'unparsed stamp date: slash form, not ISO 8601 (YYYY-MM-DD)' ;;
    year) printf 'unparsed stamp date: bare year, no month or day' ;;
    yearmonth) printf 'unparsed stamp date: year and month only, no day' ;;
    invalid) printf 'unparsed stamp date: not a valid calendar date' ;;
    *) printf 'unparsed stamp date' ;;
  esac
}

FINDINGS=()
declare -A DECLINED_COUNT=()
declare -A DECLINED_EXAMPLES=()
parsed=0
declined=0

EXPIRED_RULE="attribution/audit/rule-stamp-expired"
TRIGGERLESS_RULE="attribution/audit/rule-trigger-less-stamp"

while IFS=$'\t' read -r kind file line c4 c5 c6; do
  [[ -n "$kind" ]] || continue
  case "$kind" in
    P)
      parsed=$((parsed + 1))
      if [[ "$c5" -gt 0 ]]; then
        FINDINGS+=("$EXPIRED_RULE"$'\t'"$file"$'\t'"$line"$'\t'"$c4"$'\t'"$c5")
      fi
      if [[ "$TRIGGER_LESS_CHECK" -eq 1 && "$c6" -eq 0 ]]; then
        FINDINGS+=("$TRIGGERLESS_RULE"$'\t'"$file"$'\t'"$line"$'\t'"$c4"$'\t')
      fi
      ;;
    D)
      declined=$((declined + 1))
      DECLINED_COUNT["$c4"]=$((${DECLINED_COUNT[$c4]:-0} + 1))
      if [[ "${DECLINED_COUNT[$c4]}" -le 5 ]]; then
        DECLINED_EXAMPLES["$c4"]="${DECLINED_EXAMPLES[$c4]:-}${file}"$'\t'"${line}"$'\t'"${c5}"$'\n'
      fi
      ;;
    *) ;;
  esac
done <<<"$RECORDS"

rel_path() {
  local abs="$1" rel
  [[ "$abs" == /* ]] || abs="$PWD/$abs"
  rel="${abs#"$REPO_ROOT"/}"
  [[ "$rel" != "$abs" && "$rel" != *\\* && ! "$rel" =~ (^|/)\.\.?(/|$) ]] && printf '%s' "$rel"
}

if [[ "$JSON" -eq 1 ]]; then
  CONFIDENCE="medium-low"
  candidates=""
  for entry in ${FINDINGS[@]+"${FINDINGS[@]}"}; do
    IFS=$'\t' read -r rule file line stamp_date days_over <<<"$entry"
    slug="${rule##*/}"
    rel="$(rel_path "$file")"
    if [[ -n "$rel" ]]; then
      loc="{\"path\":$(json_str "$rel"),\"line\":$line}"
    else
      loc='{"path":"."}'
      rel="$file"
    fi
    if [[ -n "$days_over" ]]; then
      summary="$rel:$line carries a verification stamp dated $stamp_date, $days_over days past its $EXPIRY_DAYS-day window"
      evidence="stamp date $stamp_date; as of $AS_OF it is $days_over days past the $EXPIRY_DAYS-day expiry window"
      metrics="\"days_over\":$days_over"
    else
      summary="$rel:$line carries a verification stamp dated $stamp_date and its file states no recheck trigger"
      evidence="stamp date $stamp_date; no recheck trigger stated anywhere in the file"
      metrics=""
    fi
    candidates+="${candidates:+,}{\"id\":$(json_str "$slug:$rel:$line"),\"dimension\":\"$slug\",\"summary\":$(json_str "$summary"),\"locations\":[$loc],\"evidence\":$(json_str "$evidence"),\"rung\":3,\"confidence\":\"$CONFIDENCE\",\"metrics\":{\"rule\":$(json_str "$rule"),\"stamp_date\":$(json_str "$stamp_date"),\"as_of\":$(json_str "$AS_OF"),\"window_days\":$EXPIRY_DAYS${metrics:+,$metrics}},\"size_hint\":\"S\",\"human_gated\":false}"
  done
  gaps=""
  for key in month slash year yearmonth invalid; do
    [[ -n "${DECLINED_COUNT[$key]:-}" ]] || continue
    where=""
    while IFS=$'\t' read -r ef el _; do
      [[ -n "$ef" ]] || continue
      rel="$(rel_path "$ef")"
      where+="${where:+, }${rel:-$ef}:$el"
    done <<<"${DECLINED_EXAMPLES[$key]:-}"
    gaps+="${gaps:+,}$(gap_json unparsed-stamp-date "stamp date form: $key" \
      "${DECLINED_COUNT[$key]} stamp(s) not expiry-checked: $(reason_text "$key"); first at $where")"
  done
  print_envelope "$([[ -n "$gaps" ]] && echo partial || echo ok)" "$candidates" "$gaps"
  exit 0
fi

printf '{\n'
printf '  "as_of": %s,\n' "$(json_str "$AS_OF")"
printf '  "expiry_days": %s,\n' "$EXPIRY_DAYS"
printf '  "trigger_less_check": %s,\n' "$TRIGGER_LESS_BOOL"

printf '  "findings": ['
first=1
for entry in ${FINDINGS[@]+"${FINDINGS[@]}"}; do
  IFS=$'\t' read -r rule file line stamp_date days_over <<<"$entry"
  [[ "$first" -eq 1 ]] && printf '\n' || printf ',\n'
  first=0
  printf '    {"rule": %s, "file": %s, "line": %s, "stamp_date": %s, "window_days": %s' \
    "$(json_str "$rule")" "$(json_str "$file")" "$line" "$(json_str "$stamp_date")" "$EXPIRY_DAYS"
  if [[ -n "$days_over" ]]; then
    printf ', "days_over": %s' "$days_over"
  fi
  printf '}'
done
[[ "$first" -eq 1 ]] || printf '\n  '
printf '],\n'

printf '  "declined": ['
first=1
for key in month slash year yearmonth invalid; do
  [[ -n "${DECLINED_COUNT[$key]:-}" ]] || continue
  [[ "$first" -eq 1 ]] && printf '\n' || printf ',\n'
  first=0
  printf '    {"reason": %s, "count": %s, "examples": [' \
    "$(json_str "$(reason_text "$key")")" "${DECLINED_COUNT[$key]}"
  ex_first=1
  while IFS=$'\t' read -r ef el et; do
    [[ -n "$ef" ]] || continue
    [[ "$ex_first" -eq 1 ]] || printf ', '
    ex_first=0
    printf '{"file": %s, "line": %s, "text": %s}' \
      "$(json_str "$ef")" "$el" "$(json_str "$et")"
  done <<<"${DECLINED_EXAMPLES[$key]:-}"
  printf ']}'
done
[[ "$first" -eq 1 ]] || printf '\n  '
printf '],\n'

printf '  "counts": {"files": %s, "candidates": %s, "parsed": %s, "declined": %s, "findings": %s}\n' \
  "${#FILES[@]}" "$((parsed + declined))" "$parsed" "$declined" "${#FINDINGS[@]}"
printf '}\n'
