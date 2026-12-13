#!/usr/bin/env bash
# Exit: 0 on a clean run, 2 on usage error or an unreadable input path.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

MODE=""
DIR=""
FILES=()

usage() {
  cat <<'EOF'
extract-breadcrumbs.sh — inventory provenance signals in markdown.

Usage:
  extract-breadcrumbs.sh --dir D
  extract-breadcrumbs.sh --files F [F...]

  --dir D     the markdown files directly in D (non-recursive: the sibling set)
  --files F   explicit files, grouped by their directories

Output: JSON on stdout — {directories: [{dir, files: [{file, urls, fences,
stamp_lines, quote_lines}]}], counts}. Diagnostics go to stderr.
EOF
}

require_no_mode() {
  if [[ -n "$MODE" ]]; then
    echo "extract-breadcrumbs.sh: --dir and --files are exclusive" >&2
    exit 2
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir)
      require_no_mode
      require_opt_value "extract-breadcrumbs.sh" "$@"
      MODE="dir"
      DIR="$2"
      shift 2
      ;;
    --files)
      require_no_mode
      MODE="files"
      shift
      while [[ $# -gt 0 && "$1" != -* ]]; do
        FILES+=("$1")
        shift
      done
      if [[ "${#FILES[@]}" -eq 0 ]]; then
        echo "extract-breadcrumbs.sh: --files requires at least one path" >&2
        exit 2
      fi
      ;;
    --help | -h)
      usage
      exit 0
      ;;
    *)
      echo "extract-breadcrumbs.sh: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ -z "$MODE" ]]; then
  echo "extract-breadcrumbs.sh: one of --dir or --files is required" >&2
  usage >&2
  exit 2
fi

if [[ "$MODE" == "dir" ]]; then
  if [[ ! -d "$DIR" ]]; then
    echo "extract-breadcrumbs.sh: not a directory: $DIR" >&2
    exit 2
  fi
  while IFS= read -r line; do
    [[ -n "$line" ]] && FILES+=("$line")
  done < <(find "$DIR" -maxdepth 1 -name '*.md' -type f 2>/dev/null | LC_ALL=C sort)
else
  for f in "${FILES[@]}"; do
    if [[ ! -f "$f" ]]; then
      echo "extract-breadcrumbs.sh: not a readable file: $f" >&2
      exit 2
    fi
  done
fi

GROUP_DIRS=()
FILE_DIRS=()
declare -A DIR_COUNT=()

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

for f in ${FILES[@]+"${FILES[@]}"}; do
  dir_of "$f"
  FILE_DIRS+=("$REPLY")
  n="${DIR_COUNT[$REPLY]:-0}"
  DIR_COUNT["$REPLY"]=$((n + 1))
done

if [[ "${#DIR_COUNT[@]}" -gt 0 ]]; then
  mapfile -t GROUP_DIRS < <(printf '%s\n' "${!DIR_COUNT[@]}" | LC_ALL=C sort)
fi

extract_all() {
  LC_ALL=C awk -v sizes="$1" -v ndirs="$2" '
function jesc(s,   out, i, c) {
  if (s !~ /[\\"\001-\037]/) return s
  out = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == "\\") out = out "\\\\"
    else if (c == "\"") out = out "\\\""
    else if (c == "\t") out = out "\\t"
    else if (c == "\r") out = out "\\r"
    else if (c < " ") out = out " "
    else out = out c
  }
  return out
}

# The "dir" value, quoted with the same escapes as lib.sh json_str().
function jstr(s,   out, i, c) {
  out = ""
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == "\\") out = out "\\\\"
    else if (c == "\"") out = out "\\\""
    else if (c == "\t") out = out "\\t"
    else if (c == "\r") out = out "\\r"
    else if (c == "\n") out = out "\\n"
    else out = out c
  }
  return "\"" out "\""
}

function trim(s) {
  sub(/^[ \t\r]+/, "", s)
  sub(/[ \t\r]+$/, "", s)
  return s
}

function first_url(s,   m) {
  if (match(s, /https?:\/\/[^][ \t()<>"`{}]+/)) {
    m = substr(s, RSTART, RLENGTH)
    sub(/[.,;:!?]+$/, "", m)
    return m
  }
  return ""
}

function first_iso(s) {
  if (match(s, /[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/))
    return substr(s, RSTART, RLENGTH)
  return ""
}

# bmatch(s, re, edge): match(s, re), but only where re starts a word: at the
# start of s or after a character in the class edge, so "march" in "unmarched"
# and "dec" in "codec" are not months. On a match RSTART and RLENGTH describe
# re alone, never the boundary character before it. check-stamps.sh carries the
# same body and the same edge classes.
function bmatch(s, re, edge) {
  if (!match(s, "(^|" edge ")" re)) return 0
  if (substr(s, RSTART, 1) ~ ("^" edge "$")) { RSTART++; RLENGTH-- }
  return 1
}

# may_form(w, worig): does this window carry the MONTH May rather than the
# ordinary English modal? "w" is the lowered window and "worig" the same span of
# the original line. Either signal alone is enough: a digit beside it, which
# every date form carries ("may 2026", "may 17", "17 may") and the modal does
# not; or a capital M on the original line, since edited prose capitalizes the
# month and not the modal, and the lowered copy this scan works from throws that
# signal away. The capital is what keeps a digitless "Verified this May" in this
# inventory.
#
# The two signals share one RSTART, which is_stamp() reads against wlen, so both
# are evaluated and the LEFTMOST wins. A false return leaves RSTART = 0 and
# RLENGTH = -1. check-stamps.sh carries the same body and its known costs.
function may_form(w, worig,   ds, dl, cs, cl) {
  ds = 0; dl = 0
  # A leading boundary on the month-first form, so "dismay: 3" is not a date.
  # The match then starts on the boundary character, which is skipped.
  if (match(w, /(^|[^a-z])may[^a-z]*[0-9]|[0-9][^a-z]*may/)) {
    ds = RSTART; dl = RLENGTH
    if (substr(w, ds, 1) !~ /[a-z0-9]/) { ds++; dl-- }
  }
  cs = 0; cl = 0
  if (match(worig, /May([^a-z]|$)/)) { cs = RSTART; cl = RLENGTH }
  # A tie keeps the digit match, matching check-stamps.sh may_form().
  if (ds > 0 && (cs == 0 || ds <= cs)) { RSTART = ds; RLENGTH = dl; return 1 }
  if (cs > 0) { RSTART = cs; RLENGTH = cl; return 1 }
  RSTART = 0; RLENGTH = -1
  return 0
}

# year_form(w): does this window carry a bare year as a date? A year is four
# digits standing alone: not inside a longer token ("SC2034", "20260901T100000Z",
# "Finder_2024"), and the first number after the keyword. check-stamps.sh carries
# the same test and adds two things: the "-MM" extension its classifier reads,
# and an --as-of bound that treats a year after the as-of year as prose. This
# inventory has no reference date, so it keeps such a line ("Verified ...
# through 2077") as a stamp line that the check then ignores: an intended
# difference, and the only one in which the two accept different lines.
# A false return leaves RSTART = 0 and RLENGTH = -1.
function year_form(w,   off, s, pre, post) {
  off = 0
  while (match(substr(w, off + 1), /(19|20)[0-9][0-9]/)) {
    s = off + RSTART
    if (substr(w, 1, s - 1) ~ /[0-9]/) break
    pre = (s > 1) ? substr(w, s - 1, 1) : ""
    post = substr(w, s + 4, 1)
    if (pre !~ /[0-9a-z_]/ && post !~ /[0-9a-z_]/) {
      RSTART = s; RLENGTH = 4
      return 1
    }
    off = s
  }
  RSTART = 0; RLENGTH = -1
  return 0
}

# A stamp line: a stamp keyword whose following window carries something
# date-shaped. Both halves are required — see the header note.
# "read" gets a tighter window than the explicit stamp verbs: it is an ordinary
# English verb, and at the wide window prose like "an unconfirmed read of a
# shipped build" became a candidate purely because a year appeared later in the
# sentence. check-stamps.sh carries the same two windows — one definition of
# what looks like a stamp, so the inventory and the check agree.
function is_stamp(line,   low, pos, rest, rest_orig, off, kw, wlen, s) {
  low = tolower(line)
  off = 0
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
      if (off >= length(low)) return 0
      continue
    }
    wlen = (kw ~ /read/) ? 30 : 60
    # Same window rule as check-stamps.sh keyword_window(): the window is a
    # distance from the keyword, not a cut through the text. Slice wlen plus 9
    # more characters, one short of the longest FIXED-LENGTH form matched below
    # (the 10-character ISO date; the "may" rule is unbounded and can outrun the
    # slack, as check-stamps.sh notes at the same rule), and require
    # each match to BEGIN at or before wlen.
    # rest_orig is the same span of the ORIGINAL line, cut at the same offsets:
    # tolower() preserves length, so the two stay aligned character for
    # character and may_form() can read the capital that separates the month
    # from the modal.
    rest = substr(low, pos, wlen + 9)
    rest_orig = substr(line, pos, wlen + 9)
    # Each date token must start a word, with the same edge classes as
    # check-stamps.sh keyword_window().
    if (bmatch(rest, ISO_RE, ISO_EDGE) && RSTART <= wlen) return 1
    if (bmatch(rest, SLASH_RE, SLASH_EDGE) && RSTART <= wlen) return 1
    if (year_form(rest) && RSTART <= wlen) return 1
    if (bmatch(rest, MONTH_RE, WORD_EDGE) && RSTART <= wlen) return 1
    if (may_form(rest, rest_orig) && RSTART <= wlen) return 1
    if (bmatch(rest, ABBR_RE, WORD_EDGE) && RSTART <= wlen) return 1
    off = pos
    if (off >= length(low)) return 0
  }
}

function flush_fence() {
  if (!fence_open) return
  nf++
  f_url[nf] = fence_url
  f_date[nf] = fence_date
  f_start[nf] = fence_start
  f_end[nf] = fence_end
  fence_open = 0
}

function note_comment(start, end, text,   body, u) {
  # The comment delimiters are stripped before the closer test, so that
  # `<!-- /provenance -->` reads as a closer rather than as a line starting "<".
  body = text
  sub(/^[ \t]*<!--/, "", body)
  sub(/-->[ \t]*$/, "", body)
  body = trim(body)
  if (substr(body, 1, 1) == "/") {
    if (fence_open) { fence_end = end; flush_fence() }
    return
  }
  u = first_url(text)
  if (u == "") return
  flush_fence()
  fence_open = 1
  fence_url = u
  fence_date = first_iso(text)
  fence_start = start
  fence_end = end
}

function emit_file(   i, sep) {
  if (current == "") return
  flush_fence()
  if (emitted) printf(",\n")
  emitted = 1
  printf("      {\n")
  printf("        \"file\": \"%s\",\n", jesc(current))

  printf("        \"urls\": [")
  for (i = 1; i <= nu; i++) {
    sep = (i == 1) ? "\n" : ",\n"
    printf("%s          {\"url\": \"%s\", \"line\": %d, \"in_code_fence\": %s}", \
      sep, jesc(u_val[i]), u_line[i], u_fenced[i] ? "true" : "false")
  }
  printf("%s],\n", nu ? "\n        " : "")

  printf("        \"fences\": [")
  for (i = 1; i <= nf; i++) {
    sep = (i == 1) ? "\n" : ",\n"
    printf("%s          {\"source_url\": \"%s\", \"date\": %s, \"start_line\": %d, \"end_line\": %d}", \
      sep, jesc(f_url[i]), \
      f_date[i] == "" ? "null" : ("\"" jesc(f_date[i]) "\""), \
      f_start[i], f_end[i])
  }
  printf("%s],\n", nf ? "\n        " : "")

  printf("        \"stamp_lines\": [")
  for (i = 1; i <= ns; i++) {
    sep = (i == 1) ? "\n" : ",\n"
    printf("%s          {\"line\": %d, \"text\": \"%s\"}", sep, s_line[i], jesc(s_text[i]))
  }
  printf("%s],\n", ns ? "\n        " : "")

  printf("        \"quote_lines\": [")
  for (i = 1; i <= nq; i++) {
    sep = (i == 1) ? "\n" : ",\n"
    printf("%s          {\"line\": %d, \"kind\": \"%s\"}", sep, q_line[i], jesc(q_kind[i]))
  }
  printf("%s]\n", nq ? "\n        " : "")
  printf("      }")

  tot_urls += nu; tot_fences += nf; tot_stamps += ns; tot_quotes += nq
}

function reset_file(name) {
  current = name
  nu = 0; nf = 0; ns = 0; nq = 0
  delete u_val; delete u_line; delete u_fenced
  delete f_url; delete f_date; delete f_start; delete f_end
  delete s_line; delete s_text
  delete q_line; delete q_kind
  in_code = 0; in_comment = 0; fence_open = 0
  comment_text = ""; comment_start = 0
}

function open_group(g) {
  printf("%s    {\n", g == 1 ? "\n" : ",\n")
  printf("      \"dir\": %s,\n", jstr(gdir[g]))
  printf("      \"files\": [\n")
  emitted = 0
}

function close_group() {
  printf("\n      ]\n    }")
}

# Open and close groups for every operand up to file k, so a group whose files
# are all empty (and so never reach FNR == 1) still prints.
function advance_to(k,   j) {
  for (j = done_k + 1; j <= k; j++) {
    if (fgroup[j] == cur_g) continue
    if (cur_g) close_group()
    cur_g = fgroup[j]
    open_group(cur_g)
  }
  if (k > done_k) done_k = k
}

function finish() {
  if (cur_g) printf("\n  ")
  printf("],\n")
  printf("  \"counts\": {\"directories\": %d, \"files\": %d, \"urls\": %d, \"fences\": %d, \"stamp_lines\": %d, \"quote_lines\": %d}\n", \
    ndirs, nfiles, tot_urls, tot_fences, tot_stamps, tot_quotes)
  printf("}\n")
}

BEGIN {
  emitted = 0; current = ""; cur_g = 0; done_k = 0; nfiles = 0
  # The date tokens and edge classes is_stamp() reads; the same values as the
  # check-stamps.sh BEGIN block.
  ISO_RE = "[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]"
  ISO_EDGE = "[^0-9a-z_]"
  SLASH_RE = "[0-9]+/[0-9]+/[0-9]+"
  SLASH_EDGE = "[^0-9a-z_/]"
  MONTH_RE = "(january|february|march|april|june|july|august|september|october|november|december)"
  ABBR_RE = "(jan|feb|mar|apr|jun|jul|aug|sep|oct|nov|dec)[^a-z]"
  WORD_EDGE = "[^a-z]"
  ng = split(sizes, gsize, " ")
  a = 1
  for (g = 1; g <= ng; g++) {
    gdir[g] = ARGV[a]; ARGV[a] = ""; a++
    for (m = 1; m <= gsize[g]; m++) {
      nfiles++; fname[nfiles] = ARGV[a]; fgroup[nfiles] = g; a++
    }
  }
  printf("{\n")
  printf("  \"directories\": [")
  if (nfiles == 0) { finish(); skip_end = 1; exit }
}

FNR == 1 {
  emit_file(); current = ""
  for (k = done_k + 1; k < nfiles && fname[k] != FILENAME; k++) ;
  advance_to(k)
  reset_file(FILENAME)
}

{
  line = $0

  if (in_comment) {
    comment_text = comment_text " " line
    if (line ~ /-->/) {
      note_comment(comment_start, FNR, comment_text)
      in_comment = 0
      comment_text = ""
    }
    next
  }

  if (line ~ /<!--/) {
    if (line ~ /-->/) {
      note_comment(FNR, FNR, line)
    } else {
      in_comment = 1
      comment_start = FNR
      comment_text = line
    }
    next
  }

  if (line ~ /^[ \t]*(```|~~~)/) { in_code = !in_code; next }

  if (!in_code && line ~ /^[ \t]*>/) {
    nq++; q_line[nq] = FNR; q_kind[nq] = "blockquote"
  }

  rest = line
  while (match(rest, /https?:\/\/[^][ \t()<>"`{}]+/)) {
    url = substr(rest, RSTART, RLENGTH)
    # sub() leaves RSTART and RLENGTH describing the match() above, so the tail
    # is cut at the URL as matched, never as trimmed.
    sub(/[.,;:!?]+$/, "", url)
    nu++
    u_val[nu] = url; u_line[nu] = FNR; u_fenced[nu] = in_code
    rest = substr(rest, RSTART + RLENGTH)
  }

  if (!in_code && is_stamp(line)) {
    ns++; s_line[ns] = FNR; s_text[ns] = trim(line)
  }
}

END {
  if (skip_end) exit
  emit_file(); current = ""
  advance_to(nfiles)
  if (cur_g) close_group()
  finish()
}
' "${@:3}"
}

AWK_ARGS=()
SIZES=""
declare -A DIR_NEXT=()
pos=0
for d in ${GROUP_DIRS[@]+"${GROUP_DIRS[@]}"}; do
  n="${DIR_COUNT[$d]}"
  AWK_ARGS[pos]="$d"
  DIR_NEXT["$d"]=$((pos + 1))
  SIZES+="$n "
  pos=$((pos + 1 + n))
done
for i in ${FILES[@]+"${!FILES[@]}"}; do
  d="${FILE_DIRS[i]}"
  pos="${DIR_NEXT[$d]}"
  AWK_ARGS[pos]="${FILES[i]}"
  DIR_NEXT["$d"]=$((pos + 1))
done

extract_all "$SIZES" "${#GROUP_DIRS[@]}" ${AWK_ARGS[@]+"${AWK_ARGS[@]}"}
