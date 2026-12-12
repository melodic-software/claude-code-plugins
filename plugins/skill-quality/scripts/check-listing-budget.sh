#!/usr/bin/env bash
set -uo pipefail
unset CDPATH

usage() {
  cat <<'EOF'
Report the shared skill-listing character budget across one or more skills roots (advisory).

Usage:
  check-listing-budget.sh [--from-settings] [<skills-root> ...]
  check-listing-budget.sh --help

  --from-settings                      report the budget this machine resolves instead of the documented default:
                                       SLASH_COMMAND_TOOL_CHAR_BUDGET, else skillListingBudgetFraction from the
                                       first of .claude/settings.local.json, .claude/settings.json and
                                       ${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json that sets it
  <skills-root>                        pooled into one aggregate; with none, one root resolves as check-skill.sh does.
                                       A root named skills also counts the workflows/*.js beside it, each
                                       as its meta description and whenToUse, and warns on one whose
                                       combined text is over the description_warn setting (default 350).
                                       A root given twice, under any spelling, is counted once.
                                       Lengths are in code points, as check-skill.sh measures them
  CHECK_SKILL_LISTING_BUDGET_CHARS     fixed aggregate budget in characters (default 8000)
  CHECK_SKILL_LISTING_CONTEXT_TOKENS   context window to derive the budget from
  CHECK_SKILL_LISTING_BUDGET_FRACTION  budget fraction (default 0.01)
  CHECK_SKILL_LISTING_CHARS_PER_TOKEN  characters per token (default 4)
  CHECK_SKILL_LISTING_MAX_DESC_CHARS   per-entry cap applied before summing (default 1536)
  CHECK_SKILL_SKILLS_ROOT              single-root override for the no-argument form

Exit 0 always (report-only), except a usage/env error (exit 2).
EOF
}

FROM_SETTINGS=0
while [[ "${1:-}" == -* ]]; do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --from-settings) FROM_SETTINGS=1 ;;
    *)
      printf 'Error: unknown option: %s (run with --help)\n' "$1" >&2
      exit 2
      ;;
  esac
  shift
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null | tr -d '\r')"
HAVE_GIT=0
if [[ -n "$REPO_ROOT" && -d "$REPO_ROOT" ]]; then
  HAVE_GIT=1
fi

require_positive_number() {
  local name="$1" val="$2" kind="${3:-int}"
  local pattern='^[0-9]+$'
  [[ "$kind" == "num" ]] && pattern='^([0-9]+(\.[0-9]+)?|\.[0-9]+)$'
  if [[ ! "$val" =~ $pattern ]] || ! awk -v v="$val" 'BEGIN { exit (v > 0) ? 0 : 1 }'; then
    printf 'Error: %s must be a positive number, got: %s\n' "$name" "$val" >&2
    exit 2
  fi
}

to_decimal() {
  printf '%s' "$((10#$1))"
}

MAX_DESC_CHARS="${CHECK_SKILL_LISTING_MAX_DESC_CHARS:-1536}"
require_positive_number CHECK_SKILL_LISTING_MAX_DESC_CHARS "$MAX_DESC_CHARS" int
MAX_DESC_CHARS="$(to_decimal "$MAX_DESC_CHARS")"
JOINER_CHARS=3

BUDGETS=()
SOURCES=()
BUDGET_IS_DEFAULT=0
FRACTION=""
FRACTION_SOURCE=""

add_reconstructed_row() {
  local tokens="$1" chars
  require_positive_number CHECK_SKILL_LISTING_CHARS_PER_TOKEN "$CHARS_PER_TOKEN" num
  if ! chars="$(awk -v t="$tokens" -v c="$CHARS_PER_TOKEN" -v f="$FRACTION" \
    'BEGIN { printf "%d", t * c * f }' 2>/dev/null)" || [[ -z "$chars" ]] || ((chars <= 0)); then
    printf 'Error: could not compute a budget from %s tokens x %s chars/token x %s\n' \
      "$tokens" "$CHARS_PER_TOKEN" "$FRACTION" >&2
    exit 2
  fi
  BUDGETS+=("$chars")
  SOURCES+=("reconstructed: $tokens tokens x $CHARS_PER_TOKEN chars/token x $FRACTION")
}

read_settings_fraction() {
  local project_dir="${CLAUDE_PROJECT_DIR:-}" config_dir="${CLAUDE_CONFIG_DIR:-}" f hit
  local candidates=() existing=()
  [[ -z "$project_dir" && "$HAVE_GIT" == 1 ]] && project_dir="$REPO_ROOT"
  [[ -n "$project_dir" ]] && candidates+=("$project_dir/.claude/settings.local.json" "$project_dir/.claude/settings.json")
  [[ -z "$config_dir" && -n "${HOME:-}" ]] && config_dir="$HOME/.claude"
  [[ -n "$config_dir" ]] && candidates+=("$config_dir/settings.json")
  for f in "${candidates[@]}"; do
    [[ -f "$f" ]] && existing+=("$f")
  done
  FRACTION="0.01"
  FRACTION_SOURCE="documented default (no settings file read sets skillListingBudgetFraction)"
  ((${#existing[@]} > 0)) || return 0
  if ! command -v jq >/dev/null 2>&1; then
    printf 'Error: --from-settings needs jq to read %s\n' "${existing[*]}" >&2
    exit 2
  fi
  if ! hit="$(jq -r 'objects | select((.skillListingBudgetFraction | type) == "number")
      | "\(input_filename)\t\(.skillListingBudgetFraction)"' "${existing[@]}" | tr -d '\r')"; then
    printf 'Error: could not parse settings JSON among: %s\n' "${existing[*]}" >&2
    exit 2
  fi
  hit="${hit%%$'\n'*}"
  [[ -n "$hit" ]] || return 0
  FRACTION="${hit##*$'\t'}"
  FRACTION_SOURCE="settings:${hit%$'\t'*}"
  require_positive_number "skillListingBudgetFraction in ${hit%$'\t'*}" "$FRACTION" num
}

if [[ -n "${CHECK_SKILL_LISTING_BUDGET_CHARS:-}" ]]; then
  require_positive_number CHECK_SKILL_LISTING_BUDGET_CHARS "$CHECK_SKILL_LISTING_BUDGET_CHARS" int
  BUDGETS+=("$(to_decimal "$CHECK_SKILL_LISTING_BUDGET_CHARS")")
  SOURCES+=("override (CHECK_SKILL_LISTING_BUDGET_CHARS)")
  if [[ -n "${CHECK_SKILL_LISTING_CONTEXT_TOKENS:-}" ]]; then
    printf 'Note: CHECK_SKILL_LISTING_BUDGET_CHARS takes precedence; ignoring CHECK_SKILL_LISTING_CONTEXT_TOKENS=%s\n' \
      "$CHECK_SKILL_LISTING_CONTEXT_TOKENS" >&2
  fi
elif ((FROM_SETTINGS)) && [[ -n "${SLASH_COMMAND_TOOL_CHAR_BUDGET:-}" ]]; then
  require_positive_number SLASH_COMMAND_TOOL_CHAR_BUDGET "$SLASH_COMMAND_TOOL_CHAR_BUDGET" int
  BUDGETS+=("$(to_decimal "$SLASH_COMMAND_TOOL_CHAR_BUDGET")")
  SOURCES+=("env:SLASH_COMMAND_TOOL_CHAR_BUDGET")
else
  CHARS_PER_TOKEN="${CHECK_SKILL_LISTING_CHARS_PER_TOKEN:-4}"
  if [[ -n "${CHECK_SKILL_LISTING_BUDGET_FRACTION:-}" ]]; then
    FRACTION="$CHECK_SKILL_LISTING_BUDGET_FRACTION"
    FRACTION_SOURCE="override (CHECK_SKILL_LISTING_BUDGET_FRACTION)"
    require_positive_number CHECK_SKILL_LISTING_BUDGET_FRACTION "$FRACTION" num
  elif ((FROM_SETTINGS)); then
    read_settings_fraction
    [[ "$FRACTION_SOURCE" == documented* ]] && BUDGET_IS_DEFAULT=1
  fi
  if [[ -n "${CHECK_SKILL_LISTING_CONTEXT_TOKENS:-}" ]]; then
    require_positive_number CHECK_SKILL_LISTING_CONTEXT_TOKENS "$CHECK_SKILL_LISTING_CONTEXT_TOKENS" int
    [[ -n "$FRACTION" ]] || FRACTION="0.01"
    BUDGET_IS_DEFAULT=0
    add_reconstructed_row "$(to_decimal "$CHECK_SKILL_LISTING_CONTEXT_TOKENS")"
  elif [[ -n "$FRACTION" ]]; then
    add_reconstructed_row 200000
    add_reconstructed_row 1000000
  else
    BUDGETS+=(8000)
    SOURCES+=("documented default (SLASH_COMMAND_TOOL_CHAR_BUDGET fallback)")
    BUDGET_IS_DEFAULT=1
  fi
fi

ROOTS=()
EXPLICIT_ROOTS=0
if (($# > 0)); then
  ROOTS=("$@")
  EXPLICIT_ROOTS=1
else
  if [[ -n "${CHECK_SKILL_SKILLS_ROOT:-}" ]]; then
    SINGLE_ROOT="$CHECK_SKILL_SKILLS_ROOT"
  elif [[ -n "${CLAUDE_PROJECT_DIR:-}" ]]; then
    SINGLE_ROOT="$CLAUDE_PROJECT_DIR/.claude/skills"
  elif [[ "$HAVE_GIT" == 1 ]]; then
    SINGLE_ROOT="$REPO_ROOT/.claude/skills"
  else
    printf 'Error: not in a git repo and no skills root set — set CHECK_SKILL_SKILLS_ROOT (or CLAUDE_PROJECT_DIR), pass an explicit skills root, or run from inside a git repository\n' >&2
    exit 2
  fi
  if [[ "$SINGLE_ROOT" != /* && ! "$SINGLE_ROOT" =~ ^[A-Za-z]:[\\/] ]]; then
    if [[ -n "${CLAUDE_PROJECT_DIR:-}" ]]; then
      SINGLE_ROOT="$CLAUDE_PROJECT_DIR/$SINGLE_ROOT"
    elif [[ "$HAVE_GIT" == 1 ]]; then
      SINGLE_ROOT="$REPO_ROOT/$SINGLE_ROOT"
    else
      printf 'Error: relative skills root %s needs CLAUDE_PROJECT_DIR or a git repository to anchor against\n' "$SINGLE_ROOT" >&2
      exit 2
    fi
  fi
  ROOTS=("$SINGLE_ROOT")
fi

CONTRIB_FILE="$(mktemp)"
FILE_LIST="$(mktemp)"
WORKFLOW_FILE="$(mktemp)"
trap 'rm -f "$CONTRIB_FILE" "$FILE_LIST" "$WORKFLOW_FILE"' EXIT

FOUND_ROOTS=0
SKILL_ENTRIES=()
SEEN_ROOTS=$'\n'
SEEN_WORKFLOW_DIRS=$'\n'
for root in "${ROOTS[@]}"; do
  if [[ ! -d "$root" ]]; then
    if ((EXPLICIT_ROOTS)); then
      printf 'Error: skills root does not exist: %s\n' "$root" >&2
      exit 2
    fi
    continue
  fi
  root_phys="$(cd -- "$root" && pwd -P)" || root_phys="$root"
  if [[ "$SEEN_ROOTS" == *$'\n'"$root_phys"$'\n'* ]]; then
    printf 'Note: %s is the same directory as an earlier root; it is counted once\n' "$root" >&2
  else
    SEEN_ROOTS+="$root_phys"$'\n'
    FOUND_ROOTS=$((FOUND_ROOTS + 1))
    for skill_md in "$root"/*/SKILL.md; do
      [[ -f "$skill_md" ]] || continue
      SKILL_ENTRIES+=("$root"$'\t'"$skill_md")
    done
  fi
  root_dir="${root//\\//}"
  root_dir="${root_dir%/}"
  [[ "$root_dir" == skills || "$root_dir" == */skills ]] || continue
  workflow_dir="$(cd -- "$(dirname -- "$root_dir")/workflows" 2>/dev/null && pwd -P)" || continue
  [[ -d "$workflow_dir" && "$SEEN_WORKFLOW_DIRS" != *$'\n'"$workflow_dir"$'\n'* ]] || continue
  SEEN_WORKFLOW_DIRS+="$workflow_dir"$'\n'
  for workflow_js in "$workflow_dir"/*.js; do
    [[ -f "$workflow_js" ]] || continue
    SKILL_ENTRIES+=("$root"$'\t'"$workflow_js")
  done
done
if ((${#SKILL_ENTRIES[@]} > 0)); then
  printf '%s\n' "${SKILL_ENTRIES[@]}" >"$FILE_LIST"
fi

if ! AWK_RESULT="$(LC_ALL=C awk -F'\t' \
  -v max="$MAX_DESC_CHARS" -v joiner_chars="$JOINER_CHARS" -v out="$CONTRIB_FILE" \
  -v wf_out="$WORKFLOW_FILE" '
  BEGIN {
    FM_TRUE["true"]; FM_TRUE["yes"]; FM_TRUE["on"]; FM_TRUE["1"]
    # One two-byte character (U+00E9): an awk that reads UTF-8 whatever the
    # locale measures it as 1, a byte-counting awk as 2.
    UTF8_AWK = (length("\303\251") == 1)
  }
  # Code points of a UTF-8 string, the unit check-skill.sh measures in. The
  # program runs under LC_ALL=C, where gawk and mawk count bytes in length(), so
  # each continuation byte is taken back off. An awk that reads UTF-8 whatever
  # the locale (the second-edition onetrue-awk in newer BSD and macOS) already
  # counts code points, and there the byte range would match real characters
  # (U+0080..U+00BF), so the BEGIN probe sends it straight to length().
  function cp_len(s,   t) {
    if (UTF8_AWK) return length(s)
    t = s
    return length(s) - gsub(/[\200-\277]/, "", t)
  }
  function skip_ws(s) {
    sub(/^[[:space:]]+/, "", s)
    return s
  }
  # One JS string literal at the start of s. Sets JS_END to the index just past
  # its closing quote, 0 when s does not open with a complete literal, and
  # JS_TEMPLATE when it is a template literal holding ${}. Only the measured
  # length matters, so an escape naming one character (\xXX, \uXXXX, \u{...})
  # reads as one placeholder and a backslash-newline continuation as nothing.
  function js_string(s,   q, n, i, ch, acc) {
    JS_END = 0; JS_TEMPLATE = 0
    q = substr(s, 1, 1)
    if (q != "\"" && q != "\047" && q != "`") return ""
    n = length(s); acc = ""
    for (i = 2; i <= n; i++) {
      ch = substr(s, i, 1)
      if (ch == "\\") {
        i++
        ch = substr(s, i, 1)
        if (ch == "\n") continue
        if (ch == "n") ch = "\n"
        else if (ch == "t") ch = "\t"
        else if (ch == "x") { i += 2; ch = "?" }
        else if (ch == "u") {
          if (substr(s, i + 1, 1) == "{") {
            while (i < n && substr(s, i, 1) != "}") i++
          } else i += 4
          ch = "?"
        }
        acc = acc ch
        continue
      }
      if (q == "`" && ch == "$" && substr(s, i + 1, 1) == "{") JS_TEMPLATE = 1
      if (ch == q) { JS_END = i + 1; return acc }
      acc = acc ch
    }
    return ""
  }
  # A JS string value: whitespace and newlines before it are skipped, and
  # `"a " + "b"` concatenation is followed across lines. The value ends only at
  # a `,`, a `}`, a comment or the end of the meta block; anything else (a
  # constant or a call as a part, a method call, a ternary, `||`) sets
  # JS_PARTIAL and ends the read. JS_TPL is set when any part is a template
  # literal holding ${}.
  function js_value(s,   acc, part) {
    JS_PARTIAL = 0; JS_TPL = 0
    s = skip_ws(s)
    acc = js_string(s)
    while (1) {
      if (!JS_END) { JS_PARTIAL = 1; break }
      if (JS_TEMPLATE) JS_TPL = 1
      s = skip_ws(substr(s, JS_END))
      if (substr(s, 1, 1) != "+") {
        if (s != "" && s !~ /^([,}]|\/[\/*])/) JS_PARTIAL = 1
        break
      }
      s = skip_ws(substr(s, 2))
      part = js_string(s)
      if (JS_END) acc = acc part
    }
    return acc
  }
  # A top-level `k:` of the meta object. The scan skips string literals,
  # comments and whatever is nested in braces, brackets or parentheses, and
  # tries a key only where one can start (the beginning, or after a top-level
  # comma), so a nested object key or key-like text inside an earlier string
  # value is never read. JS_FOUND says whether the key is there.
  function js_field(k,   s, n, i, ch, q, bc, lc, depth, expect) {
    JS_FOUND = 0; JS_PARTIAL = 0; JS_TPL = 0
    s = ""
    for (i = 1; i <= WN; i++) s = s (i > 1 ? "\n" : "") WL[i]
    n = length(s); q = ""; bc = 0; lc = 0; depth = 0; expect = 1
    for (i = 1; i <= n; i++) {
      ch = substr(s, i, 1)
      if (lc) { if (ch == "\n") lc = 0; continue }
      if (bc) { if (ch == "*" && substr(s, i + 1, 1) == "/") { bc = 0; i++ }; continue }
      if (q != "") {
        if (ch == "\\") i++
        else if (ch == q) q = ""
        continue
      }
      if (ch ~ /[[:space:]]/) continue
      if (ch == "/" && substr(s, i + 1, 1) == "/") { lc = 1; i++; continue }
      if (ch == "/" && substr(s, i + 1, 1) == "*") { bc = 1; i++; continue }
      if (depth == 0 && expect && match(substr(s, i), "^" k "[[:space:]]*:")) {
        JS_FOUND = 1
        return js_value(substr(s, i + RLENGTH))
      }
      expect = 0
      if (ch == "\"" || ch == "\047" || ch == "`") q = ch
      else if (ch == "{" || ch == "[" || ch == "(") depth++
      else if (ch == "}" || ch == "]" || ch == ")") depth--
      else if (ch == "," && depth == 0) expect = 1
    }
    return ""
  }
  # Where the meta object closes, read one line at a time: braces, brackets and
  # parentheses are counted outside string literals and comments, and the state
  # (MS_DEPTH, MS_Q, MS_BC) carries across lines, so a template literal or a
  # block comment can span them. Returns the index in s of the brace that
  # closes the object, or 0 while it is still open at the end of the line.
  function meta_close(s,   n, i, ch) {
    n = length(s)
    for (i = 1; i <= n; i++) {
      ch = substr(s, i, 1)
      if (MS_BC) { if (ch == "*" && substr(s, i + 1, 1) == "/") { MS_BC = 0; i++ }; continue }
      if (MS_Q != "") {
        if (ch == "\\") i++
        else if (ch == MS_Q) MS_Q = ""
        continue
      }
      if (ch == "\"" || ch == "\047" || ch == "`") { MS_Q = ch; continue }
      if (ch == "/" && substr(s, i + 1, 1) == "/") return 0
      if (ch == "/" && substr(s, i + 1, 1) == "*") { MS_BC = 1; i++; continue }
      if (ch == "{" || ch == "[" || ch == "(") MS_DEPTH++
      else if (ch == "}" || ch == "]" || ch == ")") { if (--MS_DEPTH < 0) return i }
    }
    return 0
  }
  # Say so when a field could not be measured whole, so an under-count is never silent.
  function wf_note(path, k, v) {
    if (!JS_FOUND) {
      if (k == "description") printf "Note: workflow %s: its meta block has no description; it measures as 0 chars\n", path > "/dev/stderr"
      return
    }
    if (JS_PARTIAL) printf "Note: workflow %s: meta %s is not only string literals; only its leading literal parts are counted\n", path, k > "/dev/stderr"
    else if (v == "") printf "Note: workflow %s: meta %s reads as empty\n", path, k > "/dev/stderr"
    if (JS_TPL) printf "Note: workflow %s: meta %s is a template literal with ${}; its source text is counted\n", path, k > "/dev/stderr"
  }
  function measure_workflow(root, path,   ln, found, end, wname, desc, wtu, raw, entry_len) {
    WN = 0; found = 0; MS_DEPTH = 0; MS_Q = ""; MS_BC = 0
    while ((getline ln < path) > 0) {
      if (!found) {
        if (ln !~ /export[[:space:]]+const[[:space:]]+meta[[:space:]]*=[[:space:]]*\{/) continue
        found = 1
        sub(/^.*export[[:space:]]+const[[:space:]]+meta[[:space:]]*=[[:space:]]*\{/, "", ln)
      } else if (MS_Q != "`" && !MS_BC && ln ~ /^\}/) {
        # A column-0 brace outside a template literal still ends the block, in
        # case something the scan does not model (a regex literal) misled it.
        break
      }
      # The block ends at the brace that closes the object, whatever follows
      # it on that line (a comment, `as const`, `satisfies Meta`).
      end = meta_close(ln)
      if (end) { WL[++WN] = substr(ln, 1, end - 1); break }
      WL[++WN] = ln
    }
    close(path)
    if (!found) return
    desc = js_field("description"); wf_note(path, "description", desc)
    wtu = js_field("whenToUse"); wf_note(path, "whenToUse", wtu)
    wname = js_field("name")
    if (wname == "") {
      wname = path
      sub(/^.*\//, "", wname)
      sub(/\.js$/, "", wname)
    }
    raw = cp_len(desc) + (wtu != "" ? joiner_chars : 0) + cp_len(wtu)
    entry_len = (raw > max) ? max : raw
    total += entry_len; workflows++
    printf "%d\t%s (workflow)\t%s\n", entry_len, wname, root > out
    printf "%d\t%s\t%s\n", raw, wname, path > wf_out
  }
  function trim_ws(v) {
    sub(/^[[:space:]]+/, "", v)
    sub(/[[:space:]]+$/, "", v)
    return v
  }
  # ONE outer quote layer, double OR single, not both — and never a lone quote
  # character, which the shell pattern `"*"` could not match either.
  function strip_quotes(s,   n, q) {
    n = length(s)
    if (n < 2) return s
    q = substr(s, 1, 1)
    if ((q == "\"" || q == "\047") && substr(s, n, 1) == q) return substr(s, 2, n - 2)
    return s
  }
  function normalize_bool(v) { return tolower(trim_ws(strip_quotes(trim_ws(v)))) }
  function strip_trailing_nl(v) { sub(/\n+$/, "", v); return v }
  # Cut a trailing YAML comment from a plain or flow scalar. A quoted scalar
  # ends at its closing quote and anything after it is comment; a plain scalar
  # ends at the first whitespace-preceded `#`. An unterminated quote is left
  # whole, because malformed YAML is not for this helper to guess at.
  # \047 is a single quote: the program is single-quoted by the shell, so
  # spelling the character out would end it mid-expression.
  function fm_strip_comment(v,   n, q, i, ch) {
    n = length(v)
    if (n == 0) return v
    q = substr(v, 1, 1)
    if (q == "\"" || q == "\047") {
      i = 2
      while (i <= n) {
        ch = substr(v, i, 1)
        if (q == "\"" && ch == "\\") { i += 2; continue }
        if (ch == q) {
          # A single-quoted YAML scalar escapes one quote by doubling it.
          if (q == "\047" && substr(v, i + 1, 1) == "\047") { i += 2; continue }
          return substr(v, 1, i)
        }
        i++
      }
      return v
    }
    # A value that opens with `#` is all comment: the scalar is empty.
    if (q == "#") return ""
    if (match(v, /[[:space:]]+#/)) return substr(v, 1, RSTART - 1)
    return v
  }
  # Text capture for the budget count, not a full YAML parser: a frontmatter key
  # sits at column 0, so every indented line is block content and the first
  # column-0 line is the next key. Collecting on that boundary ignores the
  # indent indicator entirely, so an explicit indent smaller than the first
  # content line cannot drop later lines. Leading indent is stripped per line
  # (irrelevant to a character count). Literal (`|`) joins with newlines,
  # folded (`>`) with spaces.
  function fm_field(k,   i, val, fold, acc, started, ln, j) {
    for (i = 1; i <= FN; i++) {
      if (FM[i] ~ "^" k ":[[:space:]]*") {
        val = FM[i]
        sub("^" k ":[[:space:]]*", "", val)
        if (val ~ /^[|>]([0-9][+-]?|[+-][0-9]?)?[[:space:]]*(#.*)?$/) {
          fold = (val ~ /^>/)
          acc = ""; started = 0
          for (j = i + 1; j <= FN; j++) {
            ln = FM[j]
            if (ln ~ /^[[:space:]]*$/) { if (started) acc = acc (fold ? " " : "\n"); continue }
            if (ln !~ /^[[:space:]]/) break
            sub(/^[[:space:]]+/, "", ln)
            if (started) acc = acc (fold ? " " : "\n")
            acc = acc ln
            started = 1
          }
          return acc
        }
        return fm_strip_comment(val)
      }
    }
    return ""
  }
  {
    root = $1; path = $2
    if (path ~ /\.js$/) { measure_workflow(root, path); next }
    # Frontmatter: the opening fence MUST be line 1 — content before it is not
    # frontmatter, so a stray `---` further down cannot be mistaken for the
    # block start. FM is only ever read up to FN, so stale entries from a
    # previous, longer file are unreachable and need no delete.
    FN = 0; nr = 0; fence = 0
    while ((getline ln < path) > 0) {
      nr++
      if (nr == 1 && ln !~ /^---[[:space:]]*$/) break
      if (ln ~ /^---[[:space:]]*$/) {
        fence++
        if (fence == 1) continue
        break
      }
      if (fence == 1) FM[++FN] = ln
    }
    close(path)
    while (FN > 0 && FM[FN] == "") FN--
    if (FN == 0) next
    # No strip_trailing_nl on this one, and the asymmetry with the next two
    # lines is deliberate rather than an oversight: normalize_bool opens with
    # trim_ws, whose trailing sub uses [[:space:]] — which matches a newline —
    # so it already subsumes the strip. The description and when_to_use lines DO
    # need it, because strip_quotes trims nothing: a value still ending in a
    # newline has that newline as its last character, so the closing quote never
    # matches and the quote marks survive into the measured length.
    if (normalize_bool(fm_field("disable-model-invocation")) in FM_TRUE) next
    desc = strip_quotes(strip_trailing_nl(fm_field("description")))
    wtu = strip_quotes(strip_trailing_nl(fm_field("when_to_use")))
    desc_len = cp_len(desc); wtu_len = cp_len(wtu)
    entry_len = desc_len + (wtu_len > 0 ? joiner_chars : 0) + wtu_len
    # The harness truncates each entry to the per-skill cap BEFORE the shared
    # budget ever sees it — mirror that here so an already-oversized single
    # entry — the FAIL check 2 already raises — does not inflate this aggregate
    # beyond what Claude Code would actually load.
    if (entry_len > max) entry_len = max
    total += entry_len; count++
    name = path
    sub(/\/SKILL\.md$/, "", name)
    sub(/^.*\//, "", name)
    printf "%d\t%s\t%s\n", entry_len, name, root > out
  }
  END { close(out); close(wf_out); printf "%d %d %d\n", total, count, workflows }
  ' "$FILE_LIST")"; then
  printf 'Error: the single-pass frontmatter scan failed; refusing to report a partial aggregate\n' >&2
  exit 2
fi
read -r TOTAL ENTRY_COUNT WORKFLOW_COUNT <<<"$AWK_RESULT"

if ((FOUND_ROOTS == 0)); then
  printf 'Error: no skills root found among: %s\n' "${ROOTS[*]}" >&2
  exit 2
fi

if ((ENTRY_COUNT + WORKFLOW_COUNT == 0)); then
  printf 'No listing-eligible skills found under: %s\n' "${ROOTS[*]}"
  printf '\nCHECK-LISTING-BUDGET: 0 skills, nothing to report\n'
  exit 0
fi

DESC_WARN_DEFAULT=350
DESC_FIELD_CAP=1024
resolve_desc_warn() {
  local lib="$SCRIPT_DIR/../lib" home rel value status layers=()
  DESC_WARN="$DESC_WARN_DEFAULT"
  DESC_WARN_LAYER="default"
  ((HAVE_GIT)) || return 0
  home="$(bash "$lib/resolve-convention-home.sh" --root "$REPO_ROOT" 2>/dev/null)"
  case $? in
    0) layers=("$home/skill-quality.yaml" "$home/skill-quality.local.yaml") ;;
    1) layers=("docs/conventions/skill-quality.yaml" "docs/conventions/skill-quality.local.yaml") ;;
    3)
      printf 'Note: the convention-home pointer region does not resolve (see lib/resolve-convention-home.sh --explain): description_warn uses its default\n' >&2
      return 0
      ;;
    *) return 0 ;;
  esac
  for rel in "${layers[@]}"; do
    [[ -f "$REPO_ROOT/$rel" ]] || continue
    value="$(bash "$lib/parse-concern-value.sh" --strict "$REPO_ROOT/$rel" description_warn 2>/dev/null)"
    status=$?
    value="${value//$'\r'/}"
    if ((status != 0)); then
      printf 'Note: %s does not parse; that layer is dropped and description_warn resolves to %d unless a later layer sets it\n' \
        "$rel" "$DESC_WARN_DEFAULT" >&2
    elif [[ -z "$value" ]]; then
      continue
    elif [[ "$value" =~ ^[1-9][0-9]{0,3}$ ]] && ((value <= DESC_FIELD_CAP)); then
      DESC_WARN="$value"
      DESC_WARN_LAYER="$rel"
      continue
    else
      printf "Note: %s: description_warn is '%s', not a whole number from 1 to %d; that layer is dropped and description_warn resolves to %d unless a later layer sets it\n" \
        "$rel" "$value" "$DESC_FIELD_CAP" "$DESC_WARN_DEFAULT" >&2
    fi
    DESC_WARN="$DESC_WARN_DEFAULT"
    DESC_WARN_LAYER="default"
  done
}

WORKFLOW_WARNS=()
if ((WORKFLOW_COUNT > 0)); then
  resolve_desc_warn
  while IFS=$'\t' read -r len wname wpath; do
    ((len > DESC_WARN)) || continue
    printf -v warn_line 'WARN: workflow %s listing text is %d chars (description - whenToUse), above the description_warn setting %d from %s: %s' \
      "$wname" "$len" "$DESC_WARN" "$DESC_WARN_LAYER" "$wpath"
    WORKFLOW_WARNS+=("$warn_line")
  done <"$WORKFLOW_FILE"
fi
print_workflow_warns() {
  ((${#WORKFLOW_WARNS[@]} > 0)) || return 0
  printf '%s\n' "${WORKFLOW_WARNS[@]}"
}

printf 'Shared listing-budget estimate over %d listing-eligible skill(s) across %d root(s):\n' "$ENTRY_COUNT" "$FOUND_ROOTS"
((WORKFLOW_COUNT > 0)) && printf '  workflows: %d, also counted (description - whenToUse)\n' "$WORKFLOW_COUNT"
printf '  aggregate: %d chars\n' "$TOTAL"
BAND=0
((${#BUDGETS[@]} > 1)) && BAND=1
if ((BAND || FROM_SETTINGS)) && [[ -n "$FRACTION_SOURCE" ]]; then
  printf '  fraction:  %s (%s)\n' "$FRACTION" "$FRACTION_SOURCE"
fi
if ((FROM_SETTINGS)); then
  printf '  note:      managed policy and settings env blocks are not read; /doctor shows the resolved budget\n'
fi
BUDGET_CHARS="${BUDGETS[0]}"
OVER_ROWS=0
for i in "${!BUDGETS[@]}"; do
  verdict="OK"
  if ((TOTAL > BUDGETS[i])); then
    verdict="WARN, over by $((TOTAL - BUDGETS[i])) chars"
    OVER_ROWS=$((OVER_ROWS + 1))
  fi
  if ((BAND)); then
    printf '  budget:    %d chars (%s): %s\n' "${BUDGETS[i]}" "${SOURCES[i]}" "$verdict"
  else
    printf '  budget:    %d chars (%s)\n' "${BUDGETS[i]}" "${SOURCES[i]}"
  fi
done
BASIS="configured"
((BUDGET_IS_DEFAULT)) && BASIS="documented default"
BUDGET_NOUN="the budget"
((BAND)) && BUDGET_NOUN="the smallest budget"

if ((TOTAL > BUDGET_CHARS)); then
  OVERFLOW=$((TOTAL - BUDGET_CHARS))
  MULT="$(awk -v t="$TOTAL" -v b="$BUDGET_CHARS" 'BEGIN { printf "%.1f", t / b }' 2>/dev/null || echo '?')"
  printf 'WARN: aggregate exceeds %s by %d chars (~%sx over) — Claude Code drops the\n' "$BUDGET_NOUN" "$OVERFLOW" "$MULT"
  printf '      least-invoked skills'"'"' descriptions to name-only when this happens live.\n'
  printf '      Biggest contributors (entry chars, skill, root):\n'
  sort -t $'\t' -k1,1nr "$CONTRIB_FILE" | head -10 | while IFS=$'\t' read -r len name root; do
    printf '        %6d  %s  (%s)\n' "$len" "$name" "$root"
  done
  print_workflow_warns
  if ((BAND)); then
    printf '\nCHECK-LISTING-BUDGET: WARN — aggregate %d chars over %d of %d budgets at the %s fraction %s (smallest %d chars, over by %d).\n' \
      "$TOTAL" "$OVER_ROWS" "${#BUDGETS[@]}" "$BASIS" "$FRACTION" "$BUDGET_CHARS" "$OVERFLOW"
  else
    printf '\nCHECK-LISTING-BUDGET: WARN — aggregate %d/%d chars over budget by %s at the %s budget.\n' \
      "$TOTAL" "$BUDGET_CHARS" "$OVERFLOW" "$BASIS"
  fi
  printf 'This is an estimate against a configurable default, not a live measurement — run\n'
  # shellcheck disable=SC2016  # single quotes deliberate: the backticks are literal, not shell expansion
  printf '`/doctor` in a live session for the authoritative resolved cost and contributors.\n'
elif ((BAND)); then
  print_workflow_warns
  printf 'CHECK-LISTING-BUDGET: OK — aggregate %d chars within every budget (smallest %d chars).\n' "$TOTAL" "$BUDGET_CHARS"
else
  print_workflow_warns
  printf 'CHECK-LISTING-BUDGET: OK — aggregate %d/%d chars within budget.\n' "$TOTAL" "$BUDGET_CHARS"
fi

exit 0
