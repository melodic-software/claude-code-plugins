#!/usr/bin/env bash
# portability-scope: this suite IS check-shell-portability.sh's own fixture
set -uo pipefail

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SELF_DIR/.." && pwd)"
SCRIPT="$SELF_DIR/check-shell-portability.sh"
SCAN_AWK="$SELF_DIR/lib/shell-portability-scan.awk"

REAL_TOKENS="$REPO_ROOT/scripts/shell-portability-tokens.txt"
. "$SELF_DIR/test-git-helpers.sh"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

fx="" TREE=""

scan_paths() {
  local tokens="$1" rc=0
  shift
  SHELL_PORTABILITY_TOKENS="$tokens" bash "$SCRIPT" --paths "$@" || rc=$?
  ((rc < 2)) || printf 'exit %s: %s\n' "$rc" "$*" >>"$TMP_ROOT/gate-errors"
  return "$rc"
}

one_token_list() {
  local f
  f="$(mktemp "$TMP_ROOT/f.XXXXXX")"
  printf '%s\n' "$1" >"$f"
  printf '%s' "$f"
}

tmpsh() {
  local f
  f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
  printf '%s\n' "$1" >"$f"
  printf '%s' "$f"
}

scan_cases() {
  local tokens="$1" line
  mapfile -t CASES
  CASE_FILES=()
  for line in "${CASES[@]}"; do CASE_FILES+=("$(tmpsh "$line")"); done
  CASE_RC=0
  CASE_OUT="$(scan_paths "$tokens" "${CASE_FILES[@]}" 2>&1)" || CASE_RC=$?
}

report_case() {
  local verdict="$1" template="$2" line="$3"
  "$verdict" "${template%%\{\}*}$line${template#*\{\}}"
}

expect_each_flagged() {
  local ok_label="$2" fail_label="$3" i
  scan_cases "$1"
  for i in "${!CASES[@]}"; do
    if ((CASE_RC == 1)) && [[ "$CASE_OUT" == *"PORTABILITY: ${CASE_FILES[i]}:"* ]]; then
      report_case ok "$ok_label" "${CASES[i]}"
    else
      report_case fail "$fail_label (rc=$CASE_RC): $CASE_OUT" "${CASES[i]}"
    fi
  done
}

expect_none_flagged() {
  local ok_label="$2" fail_label="$3" i
  scan_cases "$1"
  for i in "${!CASES[@]}"; do
    if ((CASE_RC == 0)); then
      report_case ok "$ok_label" "${CASES[i]}"
    else
      report_case fail "$fail_label (rc=$CASE_RC): $CASE_OUT" "${CASES[i]}"
    fi
  done
}

expect_all_detected() {
  expect_each_flagged "$1" '[{}] is detected' '[{}] should fail'
}

expect_hit_lines() {
  local tokens="$1" want="$2" label="$3" f out hits rc=0
  shift 3
  f="$(tmpsh "$(printf '%s\n' "$@")")"
  out="$(scan_paths "$tokens" "$f" 2>&1)" || rc=$?
  hits="$(awk -F: '/^PORTABILITY: / { printf "%s%s", sep, $3; sep = " " }' <<<"$out")"
  if [[ "$hits" == "$want" ]] && ((rc == (${#want} > 0))); then
    ok "$label"
  else
    fail "$label: expected hits at lines [$want], got [$hits] (rc=$rc): $out"
  fi
}

tok="$(one_token_list '\\b')"
expect_hit_lines "$tok" '1' "literal \\\\b in a grep pattern is detected (not silently inert)" \
  "grep -Eq '\\brequire\\b' \"\$file\""

expect_hit_lines "$tok" '' "the bracket-expression word-boundary replacement does not fire" \
  'grep -Eq "(^|[^A-Za-z0-9_\$])require($|[^A-Za-z0-9_\$])" "$file"'

expect_hit_lines "$tok" '1' "a \\\\b pattern built in a variable and used later is detected" \
  "PAT=\"\\brequire\\b\"
grep -Eq \"\$PAT\" \"\$file\""

expect_hit_lines "$tok" '1' "printf '\\b' fires (accepted over-flag, excusable per site)" \
  "printf '\\bspinner-frame\\n'"

expect_hit_lines "$tok" '' "printf '\\b' with a portability-ok: annotation is excused" \
  "printf '\\bspinner-frame\\n'  # portability-ok: printf escape, not a regex"

for esc in '\\s' '\\S' '\\w' '\\W' '\\<' '\\>'; do
  tok="$(one_token_list "$esc")"
  f="$(tmpsh "sed -E 's/${esc}foo${esc}/bar/' \"\$file\"")"
  if out="$(scan_paths "$tok" "$f" 2>&1)"; then
    fail "literal $esc should fail, got success: $out"
  elif grep -q "PORTABILITY:" <<<"$out"; then
    ok "literal $esc is detected"
  else
    fail "expected PORTABILITY for $esc, got: $out"
  fi
  rm -f "$f" "$tok"
done

tok="$(one_token_list 'grep[^\n]*[[:space:]]-[A-Za-z]*P[A-Za-z]*([[:space:]|&;()<>'"'"'"`]|$)')"

expect_all_detected "$tok" <<'CASES'
grep -P "\\d+" "$file"
grep -riP "\\d+" "$file"
CASES

expect_hit_lines "$tok" '1' "grep -Pn (P not last in the cluster) is detected" 'grep -Pn "\\d+" "$file"' # spellchecker:disable-line

expect_hit_lines "$tok" '' "a comment merely naming grep -P is not flagged (construct matching skips comments)" \
  '# Cross-platform: uses grep -E (POSIX ERE) only -- no grep -P (macOS lacks it).'

expect_all_detected "$tok" <<'CASES'
x=$(grep -P)
grep -P|head -n1
grep -P; echo done
CASES

tok="$(one_token_list 'echo[[:space:]]+-[a-zA-Z]*e[a-zA-Z]*([[:space:]|&;()<>'"'"'"`]|$)')"

expect_hit_lines "$tok" '1' "echo -e is detected" \
  'echo -e "line1\nline2"'

expect_hit_lines "$tok" '1' "echo -ne (combined flags) is detected" \
  "echo -ne 'a\\nb'"

expect_all_detected "$tok" <<'CASES'
x=$(echo -e)
echo -e|cat
echo -e; echo done
CASES

tok="$(one_token_list 'sort[^\n]*[[:space:]]-[A-Za-z]*V[A-Za-z]*([[:space:]|&;()<>'"'"'"`]|$)')"

expect_hit_lines "$tok" '1' "sort -V is detected" \
  'sort -V "$file"'

expect_hit_lines "$tok" '1' "sort -Vr (V not last in the cluster) is detected" \
  'sort -Vr "$file"'

expect_all_detected "$tok" <<'CASES'
x=$(sort -V)
sort -V|head -n1
sort -V; echo done
CASES

tok="$(one_token_list '--version-sort')"
expect_hit_lines "$tok" '1' "sort --version-sort (long form) is detected" \
  'sort --version-sort "$file"'

tok="$(one_token_list 'sort[^;&|\n]*[[:space:]]['"'"'"]?--sort['"'"'"]?(=|[[:space:]]+)['"'"'"]?version([[:space:]|&;()'"'"'"`]|[<>]([^(]|$)|$)')"

expect_all_detected "$tok" <<'CASES'
sort --sort=version "$file"
sort --sort version "$file"
sort --sort='version' "$file"
sort --sort="version" "$file"
sort --sort 'version' "$file"
sort --sort=version
x=$(sort --sort=version)
sort --sort=version|head -n1
sort --sort=version; echo done
sort --sort=version >"$out"
sort '--sort=version' "$file"
sort "--sort=version" "$file"
sort '--sort' version "$file"
sort "--sort" "version" "$file"
CASES

expect_hit_lines "$tok" '' "git tag --sort=version:refname is not flagged (no sort command, no WORD boundary)" \
  'git tag --sort=version:refname --list'

expect_hit_lines "$REAL_TOKENS" '' "a non-cluster quoted splice after echo -e is not flagged (printed literally)" \
  'echo -e"mail"' \
  'echo -e"mail\tX"'

expect_hit_lines "$REAL_TOKENS" '1 2 3 4' "a quoted splice of option letters still reports the live GNU flag" \
  'grep -P"x" file' \
  "grep -P'x' file" \
  'sort -V"r" file' \
  "echo -e\"n\" 'a\\tb'"

expect_hit_lines "$REAL_TOKENS" '' "a non-letter quoted splice is not treated as a cluster" \
  'grep -P"$re" file' \
  'sort -V"$v" file' \
  'grep -P"x y" file'

expect_hit_lines "$REAL_TOKENS" '1 2 3' "the scan continues past a command substitution to a later GNU-only option" \
  'grep -e "$(printf pattern)" -P file' \
  'sort -k "$(printf 1)" -V file' \
  'sort -k "$(printf 1)" --sort=version file'

expect_hit_lines "$REAL_TOKENS" '' "a later command's option-shaped argument is still not attributed backwards" \
  "grep foo /dev/null; printf '%s\\\\n' -P|cat" \
  "sort /dev/null; printf '%s\\\\n' -V|cat"

expect_hit_lines "$REAL_TOKENS" '1 2 3 4 5' "an empty quote pair after an option cluster is still detected" \
  "grep -P'' pattern" \
  'sort -V"" file' \
  "echo -e'' value" \
  "grep -P''" \
  'sort -V""'

expect_hit_lines "$REAL_TOKENS" '1 2 3' "repeated empty quote pairs are detected, not just a single pair" \
  "grep -P'''' pattern" \
  'sort -V'"''"'"" file' \
  "echo -e\"\"'' value"

expect_hit_lines "$REAL_TOKENS" '1 2 3 4' "cluster letters and quoted chunks interleave in either order" \
  'grep -P"x"i pattern file' \
  "grep -P'x'i pattern file" \
  'sort -V"r"f file' \
  "echo -e\"n\"E 'a\\tb'"

expect_hit_lines "$REAL_TOKENS" '' "a non-[neE] letter in echo's cluster is printed literally and is not flagged" \
  "echo -e\"n\"mail 'a\\tb'" \
  "echo -em 'a\\tb'" \
  "echo -me 'a\\tb'"

expect_hit_lines "$REAL_TOKENS" '1 2 3' "echo clusters built only from n/e/E are still flagged" \
  "echo -ne 'a\\tb'" \
  "echo -eE 'a\\tb'" \
  "echo -e\"n\"E 'a\\tb'"

expect_hit_lines "$REAL_TOKENS" '' "a later command's -P/-V/--sort argument is not attributed to grep/sort" \
  "grep foo /dev/null; printf '%s\\n' -P|cat" \
  "sort /dev/null; printf '%s\\n' -V|cat" \
  "grep foo /dev/null && printf '%s\\n' -P" \
  "sort /dev/null && printf '%s\\n' --sort=version"

expect_hit_lines "$REAL_TOKENS" '' "a process substitution attached to an option cluster is not flagged" \
  'echo -e<(printf x)' \
  'grep -P<(printf x) foo' \
  'sort -V<(printf x)' \
  'sort --sort=version<(printf x)' \
  'grep -P>(cat) foo'

expect_hit_lines "$REAL_TOKENS" '1 2 3 4 5' "a redirection after an option cluster still terminates the word and is flagged" \
  'sort -V <file' \
  'sort -V >out' \
  'grep -P<file' \
  'echo -e>out' \
  'sort --sort=version<file'

tok="$(one_token_list '(^|[^[:alnum:]_"'\'"'"'\\])(\$?['\''"]|\\)*s(\$?['\''"]|\\)*e(\$?['\''"]|\\)*d(\$?['\''"]|\\)*([[:space:]]([^;&|()`\n]|[<>]\([^)]*\))*)?[[:space:]]+(\$?['\''"]|\\)*-[bEnrsuz]*i([[:space:]|&;()<>]|$)')"

expect_hit_lines "$tok" '1' "unsuffixed sed -i is detected" \
  "sed -i 's/foo/bar/' \"\$file\""

expect_hit_lines "$tok" '' "sed -i.bak (suffix directly attached) is not flagged" \
  "sed -i.bak -E \"s/foo/bar/\" \"\$file\""

expect_hit_lines "$tok" '1' "sed -i '' (space-separated empty-suffix, single-quoted) is detected, not excused" \
  "sed -i '' 's/foo/bar/' \"\$file\""

expect_hit_lines "$tok" '1' "sed -i \"\" (space-separated empty-suffix, double-quoted) is detected, not excused" \
  'sed -i "" -E "s/foo/bar/" "$file"'

expect_each_flagged "$tok" \
  '[{}] (unsuffixed in-place cluster without E) is detected' \
  '[{}] should fail -- an unsuffixed in-place cluster' <<'CASES'
sed -ni '/keep/p' "$file"
sed -si 's/foo/bar/' "$file"
sed -ri 's/foo/bar/' "$file"
sed -zi 's/foo/bar/' "$file"
sed -bi 's/foo/bar/' "$file"
sed -ui 's/foo/bar/' "$file"
CASES

expect_none_flagged "$tok" \
  '[{}] is not flagged -- not a no-argument option cluster' \
  "[{}] must not be flagged -- the trailing i is not sed's in-place flag" <<'CASES'
sed -ei 's/foo/bar/' "$file"
sed -fi 's/foo/bar/' "$file"
sed -ni.bak '/keep/p' "$file"
CASES

expect_none_flagged "$tok" \
  '[{}] is not flagged -- the -i belongs to a later command' \
  "[{}] must not be flagged -- only the sed command's own options count" <<'CASES'
sed -n 'p' "$file"; grep -Ei pattern "$file"
sed -n 'p' "$file" && grep -i pattern "$file"
sed -n 'p' "$file" | grep -si pattern
CASES

expect_hit_lines "$tok" '' "a subshell close ends the gap -- tool's -i is not attributed to sed" \
  "foo=\$(sed -n 'p' \"\$a\") bar=\$(tool -i \"\$b\")"

expect_each_flagged "$tok" \
  '[{}] (process substitution before the cluster) is detected' \
  '[{}] should fail -- a process substitution is one word' <<'CASES'
sed -f <(gen_script) -i "$file"
sed -f <(gen_script) -Ei "$file"
CASES

expect_hit_lines "$tok" '1' "a ';' inside a quoted sed script does not end the command gap" \
  "sed 'a;b' -Ei \"\$file\""

expect_hit_lines "$tok" '' "an identifier containing 'sed' (used=) does not arm the token on a bare -i" \
  "used=\"\$(grep -i pattern \"\$file\")\""

expect_hit_lines "$tok" '1' "sed -Ei (unsuffixed) is detected" \
  "sed -Ei 's/foo/bar/' \"\$file\""

expect_hit_lines "$tok" '1' "indented sed -Ei is detected (command-token anchor allows a leading separator)" \
  "  sed -Ei 's/foo/bar/' \"\$file\""

expect_hit_lines "$tok" '1' "sed -nEi (E/i not adjacent, extra letter in cluster) is detected" \
  "sed -nEi 's/foo/bar/' \"\$file\""

expect_hit_lines "$tok" '' "sed -iE (E is an attached backup suffix, not a flag) is not flagged" \
  "sed -iE 's/foo/bar/' \"\$file\""

expect_hit_lines "$tok" '' "sed -Ei.bak (attached nonempty suffix) is not flagged" \
  "sed -Ei.bak 's/foo/bar/' \"\$file\""

expect_hit_lines "$tok" '' "sed -Ei'' (attached empty suffix) is not flagged -- deferred ambiguous shape" \
  "sed -Ei'' 's/foo/bar/' \"\$file\""

expect_hit_lines "$tok" '' "grep -Ei (no 'sed' on the line) does not fire the sed-scoped token" \
  "grep -Ei 'pattern' \"\$file\""

expect_hit_lines "$tok" '' "an identifier containing 'sed' (used=) does not arm the sed-scoped token" \
  "used=\"\$(grep -Ei 'pattern' \"\$file\")\""

expect_all_detected "$tok" <<'CASES'
x=$(sed -Ei)
sed -Ei|cat
sed -Ei; echo done
CASES

tok="$(one_token_list '(^|[^[:alnum:]_"'\'"'"'\\])(\$?['\''"]|\\)*s(\$?['\''"]|\\)*e(\$?['\''"]|\\)*d(\$?['\''"]|\\)*([[:space:]]([^;&|()`\n]|[<>]\([^)]*\))*)?[[:space:]]+(\$?['\''"]|\\)*--(\$?['\''"]|\\)*i(\$?['\''"]|\\)*n(\$?['\''"]|\\)*-(\$?['\''"]|\\)*p(\$?['\''"]|\\)*l(\$?['\''"]|\\)*a(\$?['\''"]|\\)*c(\$?['\''"]|\\)*e(\$?['\''"]|\\)*([[:space:]|&;()<>]|=|$)')"

expect_hit_lines "$tok" '1' "sed --in-place (bare) is detected" \
  "sed --in-place 's/foo/bar/' \"\$file\""

expect_hit_lines "$tok" '1' "sed --in-place=SUFFIX (long form has no portable BSD equivalent, suffixed or not) is detected" \
  "sed --in-place=.bak 's/foo/bar/' \"\$file\""

expect_hit_lines "$tok" '' "a script's own --in-place option arm is not flagged (no sed command on the line)" \
  "case \"\$1\" in --in-place) in_place=1 ;; esac"

expect_all_detected "$tok" <<'CASES'
x=$(sed --in-place)
sed --in-place|cat
sed --in-place; echo done
CASES

expect_none_flagged "$tok" \
  '[{}] is not flagged -- the --in-place belongs to a later command' \
  "[{}] must not be flagged -- only the sed command's own options count" <<'CASES'
sed -n 'p' "$file"; tool --in-place x
sed -n 'p' "$file" && tool --in-place x
sed -n 'p' "$file" | tool --in-place x
CASES

expect_hit_lines "$tok" '1' "a process substitution before --in-place does not end the command gap" \
  "sed -f <(gen_script) --in-place \"\$file\""

tok="$(one_token_list 'readlink[[:space:]]+(-[A-Za-z]*f|--canonicalize)')"

expect_hit_lines "$tok" '1' "bare readlink -f (no realpath attempt) is detected" \
  'resolved=$(readlink -f -- "$1" 2>/dev/null)'

expect_hit_lines "$tok" '' "readlink -f co-located with a realpath attempt is auto-guarded" \
  'resolved=$(realpath -- "$1" 2>/dev/null) || resolved=$(readlink -f -- "$1" 2>/dev/null)'

expect_hit_lines "$tok" '1' "realpath and readlink with no actual || fallback relationship is still flagged" \
  'realpath -- "$1" >/dev/null; readlink -f -- "$1"'

expect_hit_lines "$tok" '1' "a readlink counterpart that is only printed, not run, is still flagged" \
  'realpath -- "$1" || echo "readlink -f is unavailable"'

tok="$(one_token_list "$(printf '%s\n%s' '\\b' 'readlink[[:space:]]+(-[A-Za-z]*f|--canonicalize)')")"
expect_hit_lines "$tok" '1' "the realpath guard is scoped to the readlink pattern, not the whole line" \
  'echo "realpath is a coreutils tool"; grep -Eq "\\bfoo\\b" "$file"'

tok="$(one_token_list 'date[[:space:]]+[^\n]*-d([[:space:]]|$)')"

expect_hit_lines "$tok" '1' "date -d is detected" \
  'e=$(date -u -d "$s" +%s 2>/dev/null)'

expect_hit_lines "$tok" '1' "date -d with an @-epoch argument is detected" \
  'e=$(date -u -d "@$e" +%s 2>/dev/null)'

expect_hit_lines "$tok" '' "a comment merely naming date -d is not flagged" \
  '# GNU date -d and BSD date -j -f are mutually exclusive dialects.'

expect_hit_lines "$tok" '' "\"date\" as a substring of \"candidate\" does not spuriously match -d" \
  'elif [[ "$candidate" == "$base" && -d "$candidate" ]]; then'

tok="$(one_token_list 'stat[[:space:]]+[^\n]*-c')"

expect_hit_lines "$tok" '1' "bare stat -c (no stat -f attempt) is detected" \
  'size=$(stat -c%s "$f" 2>/dev/null)'

expect_hit_lines "$tok" '' "stat -c co-located with a stat -f fallback is auto-guarded" \
  "dev_of() { stat -c '%d' \"\$1\" 2>/dev/null || stat -f '%d' \"\$1\" 2>/dev/null; }"

expect_hit_lines "$tok" '1' "stat -f and stat -c with no actual || fallback relationship is still flagged" \
  "stat -f '%d' \"\$1\" >/dev/null; stat -c '%d' \"\$1\""

expect_hit_lines "$tok" '1' "a stat -f counterpart that is only printed, not run, is still flagged" \
  "stat -c '%s' \"\$f\" || echo 'stat -f is unavailable'"

expect_hit_lines "$tok" '' "a name=\$(stat -f ...) fallback after || is still recognized as a guard" \
  'size=$(stat -c "%s" "$1") || size=$(stat -f "%z" "$1")'

expect_hit_lines "$tok" '1' "a stat -f fallback in a LATER command segment does not guard the GNU call" \
  "stat -c '%s' \"\$f\"; true || stat -f '%z' \"\$f\""

expect_hit_lines "$tok" '1' "a backgrounding & also breaks the stat fallback relationship" \
  "stat -c '%s' \"\$f\" & true || stat -f '%z' \"\$f\""

expect_hit_lines "$tok" '' "a 2>&1 redirection inside the ladder does not break the guard" \
  'size=$(stat -c "%s" "$1" 2>&1) || size=$(stat -f "%z" "$1")'

expect_hit_lines "$tok" '' "a redirection before the BSD fallback option is still recognized as a guard" \
  'size=$(stat -c "%s" "$f") || size=$(stat 2>/dev/null -f "%z" "$f")'

tok="$(one_token_list 'readlink[[:space:]]+(-[A-Za-z]*f|--canonicalize)')"
expect_hit_lines "$tok" '1' "a realpath attempt in a LATER command segment does not guard readlink -f" \
  'realpath -- "$1"; true || readlink -f -- "$1"'

expect_hit_lines "$tok" '1' "a backgrounding & also breaks the readlink fallback relationship" \
  'realpath -- "$1" & true || readlink -f -- "$1"'

tok="$(one_token_list 'stat[[:space:]]+[^\n]*-c')"
expect_hit_lines "$tok" '' "\"stat\" as a prefix of \"status\" does not spuriously match -c" \
  'run "safe alias" "git -c alias.st=status st" 0'

tok="$(one_token_list "$(printf '%s\n%s' '\\b' 'stat[[:space:]]+[^\n]*-c')")"
expect_hit_lines "$tok" '1' "the stat -f guard is scoped to the stat -c pattern, not the whole line" \
  'echo "stat -f is the BSD form"; grep -Eq "\\bfoo\\b" "$file"'

amptok="$(one_token_list '!subst-replacement-ampersand')"

amp_fires() {
  local label="$1" body="$2" f out
  f="$(tmpsh "$body")"
  if out="$(scan_paths "$amptok" "$f" 2>&1)"; then
    fail "$label should fire, got success: $out"
  elif grep -q "PORTABILITY: ${f}:1: !subst-replacement-ampersand" <<<"$out"; then
    ok "$label fires"
  else
    fail "$label: expected the & class at file:line, got: $out"
  fi
  rm -f "$f"
}
amp_clean() {
  local label="$1" body="$2" f out
  f="$(tmpsh "$body")"
  if out="$(scan_paths "$amptok" "$f" 2>&1)"; then
    ok "$label does not fire"
  else
    fail "$label must not fire: $out"
  fi
  rm -f "$f"
}

amp_fires 'the #2008 defect shape (quoted pattern, bare & replacement)' \
  'normalized="${normalized//"$soh"/&}"'
amp_fires 'the single-substitution ${var/pat/&} spelling' 'v="${v/X/&}"'
amp_fires 'a bare & in the middle of a replacement' 'v="${v//X/p&q}"'
amp_fires 'a doubled && replacement' 'v="${v//X/&&}"'
amp_fires 'a replacement containing its own slash' 'v="${v//X/b&/c}"'
amp_fires 'a bare & after an escaped one' 'v="${v//X/\&&}"'
amp_fires 'a bare & after a double-quoted one' 'v="${v//X/"&"&}"'
amp_fires 'a bare & after a nested expansion' 'v="${v//X/${r}&}"'
amp_fires 'a nested expansion in the pattern half' 'v="${v//${pat}/&}"'
amp_fires 'a double-quoted slash inside the pattern' 'v="${v//"a/b"/&}"'
amp_fires 'a backslash-escaped slash as the pattern' 'v="${v//\//&}"'
amp_fires 'an anchored ${var/#pat/&} substitution' 'v="${v/#X/&}"'
amp_fires 'an array element substitution' 'v="${arr[@]//X/&}"'
amp_fires 'a positional-parameter substitution' 'v="${1//X/&}"'
amp_fires 'an unquoted expansion context' 'v=${v//X/&}'

amp_clean 'a backslash-escaped \& replacement' 'n="${n//"$soh"/\&}"'
amp_clean 'a double-quoted "&" replacement' 'v="${v//X/"&"}"'
amp_clean 'a single-quoted &-replacement' "v=\"\${v//X/'&'}\""
amp_clean 'the ${var//pat} deletion form' 'v="${v//X}"'
amp_clean 'an empty replacement' 'v="${v//X/}"'
amp_clean 'a :- default-value word containing a slash and an &' 'v="${v:-a/b/&}"'
amp_clean 'a := assign-default word containing an &' 'v="${v:=a/b/&}"'
amp_clean 'a # prefix-strip pattern' 'v="${v#*/}"'
amp_clean 'a % suffix-strip pattern' 'v="${v%/*}"'
amp_clean 'a substring expansion' 'v="${v:0:1}"'
amp_clean 'a length expansion' 'v="${#v}"'
amp_clean 'an && control operator' 'a && b'
amp_clean 'a backgrounding &' 'cmd &'
amp_clean 'a 2>&1 file-descriptor duplication' 'printf x 2>&1'
amp_clean 'a quoted & in ordinary text' 'echo "a & b"'
amp_clean 'an & in the PATTERN half' 'v="${v//&/X}"'
amp_clean 'an && inside a nested substitution in the replacement' 'v="${v//X/$(a && b)}"'
amp_clean 'the construct inside single quotes (no expansion at all)' "printf '%s' '\${v//X/&}'"

amp_fires 'a substitution on the ${#} positional-argument count' 'v="${#//2/&}"'
amp_fires 'a single substitution on ${#}' 'v="${#/2/&}"'
amp_clean 'a plain ${#} count' 'v="${#}"'
amp_clean 'a ${##} length-of-$# expansion' 'v="${##}"'
amp_clean 'a ${#arr[@]} array length' 'v="${#arr[@]}"'

amp_clean 'an && inside a <( ) process substitution in the replacement' \
  'v="${v//X/<(cmd1 && cmd2)}"'
amp_clean 'an && inside a >( ) process substitution in the replacement' \
  'v="${v//X/>(cmd1 && cmd2)}"'
amp_clean 'a single & inside a process substitution in the replacement' \
  'v="${v//X/<(cmd1 & cmd2)}"'
amp_clean 'a process substitution in the PATTERN half' \
  'v="${v//<(cmd1 && cmd2)/y}"'
amp_fires 'a bare & after a process substitution in the replacement' \
  'v="${v//X/<(cmd1 && cmd2)&}"'
amp_fires 'a bare & replacement after a process substitution in the pattern' \
  'v="${v//<(cmd1 && cmd2)/&}"'

expect_hit_lines "$amptok" '' "a same-line portability-ok excuses an & hit" \
  'v="${v//X/&}" # portability-ok: the sed-rule expansion is what this line wants'

expect_hit_lines "$amptok" '' "a portability-ok comment block above excuses an & hit" \
  '# portability-ok: bash >= 5.2 is guaranteed here
v="${v//X/&}"'

expect_hit_lines "$amptok" '' "a whole-file portability-scope excuses an & hit" \
  '# portability-scope: this fixture IS a bash-5.2-construct corpus, on purpose
v="${v//X/&}"'

amp_clean 'a comment-only line naming the construct' '# never write ${var//pat/&} here'

f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'msg="opened here\nv=${v//X/&}"\n' >"$f"
if out="$(scan_paths "$amptok" "$f" 2>&1)"; then
  fail "an & hit on the second physical line should fire, got success: $out"
elif grep -q "PORTABILITY: ${f}:2: !subst-replacement-ampersand" <<<"$out"; then
  ok "an & hit inside a joined record is attributed to its own physical line"
else
  fail "expected the & hit at line 2 of the joined record, got: $out"
fi
rm -f "$f"

tok="$(one_token_list '\\b')"
expect_hit_lines "$tok" '' "the & class is inert while its token line is absent" \
  'v="${v//X/&}"'

f="$(tmpsh 'v="${v//X/y}"')"
out="$(scan_paths "$amptok" "$f" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]]; then
  ok "a directive-only token list is a loaded config, not an empty pattern set"
else
  fail "a directive-only token list failed closed: rc=$rc out=$out"
fi
rm -f "$f"

BADCLS="$(one_token_list '!no-such-class')"
f="$(tmpsh 'v="${v//X/&}"')"
out="$(SHELL_PORTABILITY_TOKENS="$BADCLS" bash "$SCRIPT" --paths "$f" 2>&1)"
rc=$?
if [[ $rc -eq 2 && "$out" == *"unknown script-implemented class"* ]]; then
  ok "an unknown script-implemented class fails closed"
else
  fail "an unknown !name did not fail closed: rc=$rc out=$out"
fi
rm -f "$f" "$BADCLS"

f="$(tmpsh 'v="${v//X/&}"')"
out="$(scan_paths "$amptok" "$f" 2>&1)"
if [[ "$out" == *"!subst-replacement-ampersand names the one class"* ]]; then
  ok "an & hit prints the bash-version remediation paragraph"
else
  fail "an & hit must carry its own remediation paragraph, got: $out"
fi
rm -f "$f"

tok="$(one_token_list 'grep[^\n]*[[:space:]]-[A-Za-z]*P([[:space:]]|$)')"
f="$(tmpsh 'grep -P foo "$file"')"
out="$(scan_paths "$tok" "$f" 2>&1)"
if [[ "$out" == *"PORTABILITY:"* && "$out" != *"!subst-replacement-ampersand names the one class"* ]]; then
  ok "an unrelated class failure does not print the bash-version paragraph"
else
  fail "the & remediation paragraph leaked onto an unrelated failure, got: $out"
fi
rm -f "$f" "$tok"

expect_hit_lines "$REAL_TOKENS" '1' "the shipped token list has the & class active" \
  'normalized="${normalized//"$soh"/&}"'

tok="$(one_token_list '\\b')"

expect_hit_lines "$tok" '' "same-line portability-ok passes" \
  "grep -Eq '\\bfoo\\b' \"\$file\" # portability-ok: fixture asserts the GNU-only form on purpose"

expect_hit_lines "$tok" '' "comment-block-above portability-ok passes" \
  '# portability-ok: this fixture is intentionally GNU-only
grep -Eq "\\bfoo\\b" "$file"'

expect_hit_lines "$tok" '4' "annotation covers line 2 only and does not leak past intervening code" \
  '# portability-ok: covers only the next line
grep -Eq "\\bfoo\\b" "$file"
plain_line=1
grep -Eq "\\bbar\\b" "$file"'

expect_hit_lines "$tok" '' "whole-file portability-scope excuses every hit in the file" \
  '# portability-scope: this fixture IS a GNU-only-construct corpus, on purpose
grep -Eq "\\bfoo\\b" "$file"
grep -Eq "\\bbar\\b" "$file"'

expect_hit_lines "$tok" '2' "a doc-comment mentioning portability-scope: (not a genuine declaration) does not exempt the file" \
  '# This script supports a whole-file portability-scope: <reason> declaration.
grep -Eq "\\bfoo\\b" "$file"'

expect_hit_lines "$tok" '2' "a string literal mentioning portability-scope: (not a comment) does not exempt the file" \
  'msg="see portability-scope: docs for details"
grep -Eq "\\bfoo\\b" "$file"'

expect_hit_lines "$tok" '' "an indented genuine portability-scope declaration anywhere in the file still exempts it" \
  'plain_line=1
  # portability-scope: indented declaration still counts
grep -Eq "\\bfoo\\b" "$file"'

fixture_tree::build fx --sut "$SCRIPT"
printf 'grep -Eq "\\bfoo\\b" "$file"\n' >"$fx/FOO=bar.sh"
out="$(cd "$fx" && SHELL_PORTABILITY_TOKENS="$tok" bash scripts/check-shell-portability.sh --paths "FOO=bar.sh" 2>&1)"
rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'PORTABILITY: FOO=bar\.sh:1:' <<<"$out"; then
  ok "a filename shaped like identifier=value is scanned, not silently dropped by awk"
else
  fail "an identifier=value-shaped filename must be scanned, not dropped (rc=$rc): $out"
fi
rm -rf "$fx" "$tok"

tok="$(one_token_list '\\b')"
fixture_tree::build fx --sut "$SCRIPT"
cp "$tok" "$fx/t=custom.txt"
cp "$tok" "$fx/plain-tokens.txt"
printf 'grep -Eq "\\bfoo\\b" "$file"\n' >"$fx/plain.sh"
out="$(cd "$fx" && SHELL_PORTABILITY_TOKENS="t=custom.txt" bash scripts/check-shell-portability.sh --paths "plain.sh" 2>&1)"
rc=$?
if [[ "$rc" -eq 1 ]] && grep -q 'PORTABILITY: plain\.sh:1:' <<<"$out"; then
  ok "a token list shaped like identifier=value still loads its patterns"
else
  fail "an identifier=value-shaped token list must not silently disable the gate (rc=$rc): $out"
fi
out="$(cd "$fx" && SHELL_PORTABILITY_TOKENS="plain-tokens.txt" bash scripts/check-shell-portability.sh --paths "plain.sh" 2>&1)"
if [[ "$?" -eq 1 ]] && grep -q 'PORTABILITY: plain\.sh:1:' <<<"$out"; then
  ok "the same fixture flags through an ordinary token path (guard is discriminating)"
else
  fail "control case did not flag; the token-list assertion above is not discriminating"
fi
rm -rf "$fx" "$tok"

BAD_TOKENS="$(mktemp "$TMP_ROOT/f.XXXXXX")"
printf '%s\n' '(unterminated' >"$BAD_TOKENS"
f="$(tmpsh 'grep -Eq foo bar')"
SHELL_PORTABILITY_TOKENS="$BAD_TOKENS" bash "$SCRIPT" --paths "$f" >/dev/null 2>&1
if [[ "$?" -eq 2 ]]; then
  ok "malformed active token exits 2 (fail closed, no silent pass)"
else
  fail "malformed active token should exit 2, not silently treat the file as clean"
fi
rm -f "$f" "$BAD_TOKENS"

EMPTY_TOKENS="$(mktemp "$TMP_ROOT/f.XXXXXX")"
printf '# only comments\n#\n\n' >"$EMPTY_TOKENS"
f="$(tmpsh 'grep -Eq foo bar')"
SHELL_PORTABILITY_TOKENS="$EMPTY_TOKENS" bash "$SCRIPT" --paths "$f" >/dev/null 2>&1
if [[ "$?" -eq 2 ]]; then
  ok "a token list with no active patterns exits 2 (fail closed, gate never silently disabled)"
else
  fail "empty token list should exit 2, not silently treat every file as clean"
fi
rm -f "$f" "$EMPTY_TOKENS"

tok="$(one_token_list 'stat[[:space:]]+-c')"
f="$(tmpsh 'echo hello')"
scan_tmp="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
TMPDIR="$scan_tmp" SHELL_PORTABILITY_TOKENS="$tok" bash "$SCRIPT" --paths "$f" >/dev/null 2>&1
rc=$?
left="$(ls -A "$scan_tmp")"
if [[ "$rc" -eq 0 && -z "$left" ]]; then
  ok "a clean scan exits 0 and its EXIT trap removes the active-pattern temp file"
else
  fail "clean scan should exit 0 (got $rc) and leave TMPDIR empty (left: $left)"
fi
rm -rf "$scan_tmp" "$f" "$tok"

f="$(tmpsh 'grep -Eq foo bar')"
SHELL_PORTABILITY_TOKENS="/nonexistent/tokens.txt" bash "$SCRIPT" --paths "$f" >/dev/null 2>&1
if [[ "$?" -eq 2 ]]; then
  ok "missing token list exits 2 (fail closed)"
else
  fail "missing token list should exit 2"
fi
rm -f "$f"

(cd "$REPO_ROOT" && SHELL_PORTABILITY_TOKENS="$(one_token_list '\\b')" bash "$SCRIPT" definitely-not-a-ref >/dev/null 2>&1)
if [[ "$?" -eq 2 ]]; then
  ok "invalid base ref exits 2 (fail closed)"
else
  fail "invalid base ref should exit 2"
fi

fixture_tree::build fx --sut "$SCRIPT"
mkdir -p "$fx/plugins/alpha/vendor" "$fx/plugins/alpha/skills/demo/evals" \
  "$fx/plugins/alpha/skills/demo/context"
printf '%s\n' 'grep -Eq "\\bfoo\\b" "$file"' >"$fx/plugins/alpha/gate.sh"
printf '%s\n' 'grep -Eq "\\bfoo\\b" "$file"' >"$fx/plugins/alpha/vendor/upstream.sh"
printf '%s\n' 'grep -Eq "\\bfoo\\b" "$file"' >"$fx/plugins/alpha/notes.md"
printf '%s\n' 'grep -Eq "\\bfoo\\b" "$file"' >"$fx/plugins/alpha/skills/demo/SKILL.md"
printf '%s\n' 'grep -Eq "\\bfoo\\b" "$file"' >"$fx/plugins/alpha/skills/demo/context/run.md"
printf '%s\n' 'grep -Eq "\\bfoo\\b" "$file"' >"$fx/plugins/alpha/skills/demo/evals/adversarial.md"
out="$(cd "$fx" && SHELL_PORTABILITY_TOKENS="$(one_token_list '\\b')" bash scripts/check-shell-portability.sh --all 2>&1)"
rc=$?
if [[ "$rc" -ne 0 ]] &&
  grep -q 'gate.sh' <<<"$out" &&
  grep -q 'SKILL\.md' <<<"$out" &&
  grep -q 'context/run\.md' <<<"$out" &&
  ! grep -qE 'vendor/|notes\.md|evals/' <<<"$out"; then
  ok "--all scans .sh and skill .md but excludes vendor/, evals/, and non-skill .md"
else
  fail "--all exclusion set wrong (rc=$rc): $out"
fi
rm -rf "$fx"

fixture_tree::build fx --sut "$SCRIPT"
if (cd "$fx" && SHELL_PORTABILITY_TOKENS="$(one_token_list '\\b')" bash scripts/check-shell-portability.sh --all >/dev/null 2>&1); then
  ok "an empty tree passes"
else
  fail "an empty tree should pass"
fi
rm -rf "$fx"

fixture_tree::build fx --sut "$SCRIPT"
mkdir -p "$fx/plugins/alpha/skills/demo/context"
out="$(
  cd "$fx" &&
    git_init_test_repo "$fx" &&
    git -C "$fx" commit -q --allow-empty -m base &&
    base="$(git -C "$fx" rev-parse HEAD)" &&
    printf '%s\n' 'stat -c %Y "$f"' >'plugins/alpha/skills/demo/context/mtime.md' &&
    git -C "$fx" add -A >/dev/null 2>&1 &&
    git -C "$fx" commit -q -m add-skill-md &&
    SHELL_PORTABILITY_TOKENS="$(one_token_list 'stat[[:space:]]+-c')" bash scripts/check-shell-portability.sh "$base" 2>&1
)"
rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'mtime\.md' <<<"$out"; then
  ok "diff-mode gates a changed skill markdown file (#2704)"
else
  fail "diff-mode should flag changed skill .md (rc=$rc): $out"
fi
rm -rf "$fx"

fixture_tree::build fx --sut "$SCRIPT"
mkdir -p "$fx/plugins/alpha/skills/demo"
printf '%s\n' 'grep -Eq "\\bfoo\\b" "$file"' >"$fx/plugins/alpha/skills/demo/SKILL.md"
printf '%s\n' 'plugins/alpha/skills/demo/SKILL.md' >"$fx/scripts/shell-portability-skill-md-baseline.txt"
out="$(
  cd "$fx" &&
    SHELL_PORTABILITY_TOKENS="$(one_token_list '\\b')" bash scripts/check-shell-portability.sh --all 2>&1
)"
rc=$?
if [[ "$rc" -eq 0 ]] && grep -q 'No unexcused' <<<"$out"; then
  ok "skill-md baseline grandfathers a known hit under --all"
else
  fail "baselined skill .md should pass --all (rc=$rc): $out"
fi
out="$(
  cd "$fx" &&
    SHELL_PORTABILITY_TOKENS="$(one_token_list '\\b')" bash scripts/check-shell-portability.sh --paths \
      plugins/alpha/skills/demo/SKILL.md 2>&1
)"
rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'PORTABILITY:.*SKILL\.md' <<<"$out"; then
  ok "--paths ignores the skill-md baseline (audit mode)"
else
  fail "--paths should still flag a baselined file (rc=$rc): $out"
fi
printf '%s\n' 'echo clean' >"$fx/plugins/alpha/skills/demo/SKILL.md"
out="$(
  cd "$fx" &&
    SHELL_PORTABILITY_TOKENS="$(one_token_list '\\b')" bash scripts/check-shell-portability.sh --all 2>&1
)"
rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'STALE BASELINE' <<<"$out"; then
  ok "a cleaned-up skill-md baseline entry fails as stale"
else
  fail "stale baseline entry should fail (rc=$rc): $out"
fi
rm -f "$fx/plugins/alpha/skills/demo/SKILL.md"
out="$(
  cd "$fx" &&
    SHELL_PORTABILITY_TOKENS="$(one_token_list '\\b')" bash scripts/check-shell-portability.sh --all 2>&1
)"
rc=$?
if [[ "$rc" -ne 0 ]] && grep -q "names a missing file" <<<"$out"; then
  ok "a missing skill-md baseline entry fails as stale under --all"
else
  fail "missing baseline entry should fail under --all (rc=$rc): $out"
fi
mkdir -p "$fx/plugins/alpha/skills/demo"
printf '%s\n' 'word-boundary \\b token' >"$fx/plugins/alpha/skills/demo/SKILL.md"
mkdir -p "$fx/plugins/alpha/skills/demo/vendor"
mv "$fx/plugins/alpha/skills/demo/SKILL.md" "$fx/plugins/alpha/skills/demo/vendor/SKILL.md"
printf '%s\n' 'plugins/alpha/skills/demo/vendor/SKILL.md' >"$fx/scripts/shell-portability-skill-md-baseline.txt"
out="$(
  cd "$fx" &&
    SHELL_PORTABILITY_TOKENS="$(one_token_list '\\b')" bash scripts/check-shell-portability.sh --all 2>&1
)"
rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'outside the scannable skill-md set' <<<"$out"; then
  ok "a vendor/-moved skill-md baseline entry fails as outside-scannable"
else
  fail "outside-scannable baseline entry should fail (rc=$rc): $out"
fi
rm -rf "$fx"

fixture_tree::build fx --sut "$SCRIPT"
quoted_name="$(printf 'quoted-\303\251.sh')"
out="$(
  cd "$fx" &&
    git_init_test_repo "$fx" &&
    git -C "$fx" commit -q --allow-empty -m base &&
    base="$(git -C "$fx" rev-parse HEAD)" &&
    printf '%s\n' 'grep -Eq "\\bfoo\\b" "$file"' >'plain.sh' &&
    printf '%s\n' 'grep -Eq "\\bfoo\\b" "$file"' >"$quoted_name" &&
    git -C "$fx" add -A >/dev/null 2>&1 &&
    git -C "$fx" commit -q -m add-scripts &&
    SHELL_PORTABILITY_TOKENS="$(one_token_list '\\b')" bash scripts/check-shell-portability.sh "$base" 2>&1
)"
rc=$?
if [[ "$rc" -ne 0 ]] &&
  grep -q 'plain.sh:1:' <<<"$out" &&
  [[ "$(echo "$out" | grep -c 'PORTABILITY:')" -eq 2 ]]; then
  ok "diff-mode gates a Git-quoted (non-ASCII) changed path (not silently dropped)"
else
  fail "diff-mode should flag both the ASCII and non-ASCII changed files (rc=$rc): $out"
fi
rm -rf "$fx"

if out="$(scan_paths "$REAL_TOKENS" "$REPO_ROOT/plugins/markdown-format/git-hooks/markdown-gates.sh" 2>&1)"; then
  ok "the shipped token list does not flag markdown-gates.sh's reference implementation"
else
  fail "markdown-gates.sh must stay clean under the shipped token list, got: $out"
fi

expect_hit_lines "$REAL_TOKENS" '1' "date -d is enforced in the shipped list (#1510)" \
  'x=$(date -d "$s" +%s)'

expect_hit_lines "$REAL_TOKENS" '1' "stat -c is enforced in the shipped list (#1510)" \
  'y=$(stat -c%s "$f")'

expect_hit_lines "$REAL_TOKENS" '' "a word merely ENDING in date/stat is not mistaken for the command" \
  'validate -d config' \
  'update -d /tmp' \
  'mystat -c foo'

expect_hit_lines "$REAL_TOKENS" '1' "the leading boundary still admits a path-qualified /usr/bin/date -d" \
  '/usr/bin/date -d @0'

expect_hit_lines "$REAL_TOKENS" '1 2 3 4 5 6' "attached -d, --date, --format and --printf spellings are all detected" \
  'date -d@0' \
  'date -d"$s" +%s' \
  'date --date=@0' \
  'date --date @0' \
  'stat --format=%s "$file"' \
  'stat --printf=%s "$file"'

expect_hit_lines "$REAL_TOKENS" '1 2 3 4' "a bare-word attached -d and a clustered -Lc are both detected" \
  'date -dtomorrow +%s' \
  'date -u -dyesterday' \
  'stat -Lc%s "$file"' \
  'stat -Lc '"'"'%s'"'"' "$file"'

expect_hit_lines "$REAL_TOKENS" '' "date --debug and stat --dereference are not read as -d / -c" \
  'date --debug +%s' \
  'stat --dereference "$file"'

expect_hit_lines "$REAL_TOKENS" '1 2' "a clustered date -ud is detected at the argument-taking end" \
  'date -ud tomorrow +%s' \
  'date -ud@0'

expect_hit_lines "$REAL_TOKENS" '' "a -c inside an operand is not mistaken for stat's format option" \
  'stat "$file-c"' \
  'stat foo-c'

expect_hit_lines "$REAL_TOKENS" '1' "a -c that does begin an argument after an operand is still detected" \
  'stat "$f" -c %s'

expect_hit_lines "$REAL_TOKENS" '1 2 3 4 5' "the shipped list detects every sort long form and spares git tag --sort=<key>" \
  'sort --version-sort "$file"' \
  'sort --sort=version "$file"' \
  'sort --sort version "$file"' \
  'sort --sort='"'"'version'"'"' "$file"' \
  'x=$(sort --sort=version)' \
  'git tag --sort=version:refname --list'

expect_hit_lines "$REAL_TOKENS" '1 2 3 4 5 6' "the shipped list detects every operator-terminated sort -V/grep -P/echo -e form" \
  'x=$(sort -V)' \
  'sort -V|head -n1' \
  'x=$(grep -P)' \
  'grep -P|head -n1' \
  'x=$(echo -e)' \
  'echo -e|cat'

expect_hit_lines "$REAL_TOKENS" '1' "shipped list flags mktemp -p (active class, #1527)" \
  't=$(mktemp -p "$d")'

expect_hit_lines "$REAL_TOKENS" '1' "shipped list flags mktemp -dp combined short-option cluster" \
  't=$(mktemp -dp "$d" tmp.XXXXXX)'

expect_hit_lines "$REAL_TOKENS" '' "the portable mktemp \"\$DIR/template\" form (no -p) is not flagged" \
  't=$(mktemp "$d/tmp.XXXXXX")'

expect_hit_lines "$REAL_TOKENS" '1 2 3 4' "the shipped list flags both attached -p<DIR> forms and both --tmpdir spellings" \
  'mktemp -p/tmp name.XXXXXX' \
  'mktemp -prel/sub name.XXXXXX' \
  'mktemp --tmpdir=/tmp name.XXXXXX' \
  'mktemp --tmpdir name.XXXXXX'

expect_hit_lines "$REAL_TOKENS" '' "cp -p after a portable mktemp on the same line is not flagged" \
  'tmp=$(mktemp); cp -p source "$tmp"'

expect_hit_lines "$REAL_TOKENS" '' "cp -p after a backtick-substituted portable mktemp is not flagged" \
  'tmp=`mktemp` cp -p source target'

expect_hit_lines "$REAL_TOKENS" '1' "mktemp -p inside a backtick substitution is still flagged" \
  'tmp=`mktemp -p "$d"`'

expect_hit_lines "$REAL_TOKENS" '' "commands whose name merely contains mktemp are not flagged" \
  'mktemp_wrapper -p /tmp' \
  'my_mktemp -p /tmp' \
  'mktempfoo -p /tmp' \
  'safe-mktemp -p /tmp' \
  'my.mktemp -p /tmp' \
  'safe+mktemp -p /tmp' \
  'safe@mktemp --tmpdir=/tmp' \
  'safe-mktemp --tmpdir=/tmp' \
  'xmktemp --tmpdir=/tmp'

expect_hit_lines "$REAL_TOKENS" '1 2 3 4 5 6' "the anchored tokens flag mktemp at a line start, after &&, in \$(), by path and quoted" \
  'mktemp -p /tmp' \
  'cd /tmp && mktemp -p sub' \
  't=$(mktemp --tmpdir=/tmp)' \
  '/usr/bin/mktemp -p /tmp' \
  '"/usr/bin/mktemp" -p /tmp' \
  "'mktemp' --tmpdir /tmp"

expect_hit_lines "$REAL_TOKENS" '1' "backslash-escaped mktemp -p is flagged" \
  '\mktemp -p /tmp'

expect_hit_lines "$REAL_TOKENS" '1 2 3 4 5 6' "the shipped list detects every operator-terminated sed -Ei/--in-place form" \
  'x=$(sed -Ei)' \
  'sed -Ei|cat' \
  'sed -Ei; echo done' \
  'x=$(sed --in-place)' \
  'sed --in-place|cat' \
  'sed --in-place; echo done'

expect_hit_lines "$REAL_TOKENS" '' "the shipped list scopes both sed gaps to the sed command's own segment" \
  "sed -n 'p' \"\$file\"; grep -Ei pattern \"\$file\"" \
  "sed -n 'p' \"\$file\" && tool --in-place x"

expect_hit_lines "$REAL_TOKENS" '1 2 3' "the shipped list still detects sed calls whose flag follows a process substitution" \
  'sed -f <(gen_script) -i "$file"' \
  'sed -f <(gen_script) -Ei "$file"' \
  'sed -f <(gen_script) --in-place "$file"'

expect_hit_lines "$REAL_TOKENS" '' "a flag-shaped operand after -- (any quote spelling) is not reported" \
  'stat -- -c' \
  'date -- -d' \
  'stat "--" -c' \
  "stat '--' -c" \
  'stat \-\- -c' \
  "stat \$'--' -c" \
  'date -u -- -d tomorrow' \
  'mktemp -- -p /tmp'

expect_hit_lines "$REAL_TOKENS" '' "a -- inside a quoted substitution demotes the nested option" \
  'printf "%s\n" "$(stat -- -c)"'

expect_each_flagged "$REAL_TOKENS" \
  'no suppression from an ambiguous marker shape: {}' \
  'an ambiguous marker shape must keep reporting: {}' <<'CASES'
stat "a -- b" -c %s
stat "-- x" -c %s
stat $marker -c %s
stat $'\055\055' -c %s
stat > -- -c "%s" "$f"
date 3>-- -d tomorrow
date --utc -d @0
stat "$(printf "%s" x --)" -c "%s" "$f"
grep "$(printf -- x)" -P file
CASES

expect_hit_lines "$REAL_TOKENS" '1' "a regex-escape operand is not demoted by --" \
  "grep -- '\\bfoo' file"

expect_hit_lines "$REAL_TOKENS" '1 2' "a GNU-only call after a -- operand is still reported on both classes" \
  'stat -- -c; stat -c "%s" "$g"' \
  'date -- -d; date -d tomorrow'

expect_hit_lines "$REAL_TOKENS" '1' "a genuine option before -- is still detected" \
  "stat -c '%s' -- \"\$g\""

expect_each_flagged "$REAL_TOKENS" \
  'a real option before -- is reported past its demoted twin: {}' \
  'a real option before -- must fail despite a demoted twin after it: {}' <<'CASES'
grep -P pattern -- -P
sort -V -- -V
stat -c "%s" -- -c
mktemp -p /tmp -- -p
CASES

expect_hit_lines "$REAL_TOKENS" '' "a BSD fallback wrapped in command/env is recognized as a real ladder" \
  'stat -c "%s" "$f" || command stat -f "%z" "$f"' \
  'stat -c "%s" "$f" || env stat -f "%z" "$f"'

expect_hit_lines "$REAL_TOKENS" '1' "a later guarded ladder no longer excuses an unguarded call before it" \
  "stat -c '%s' \"\$a\"; stat -c '%s' \"\$b\" || stat -f '%z' \"\$b\""

expect_hit_lines "$REAL_TOKENS" '' "the realpath || readlink -f ladder is still auto-guarded after segmentation" \
  'realpath "$1" 2>/dev/null || readlink -f "$1"'

expect_hit_lines "$REAL_TOKENS" '1 2' "a quoted shell separator in an operand no longer hides the option after it" \
  "stat 'name;part' -c '%s'" \
  "date 'a;b' -d @0"

expect_hit_lines "$REAL_TOKENS" '1 2 3 4' "a quoted or path-qualified date/stat command word is detected" \
  '"date" -d tomorrow' \
  '"date" --date=now' \
  "'stat' -c '%s' \"\$f\"" \
  '"/usr/bin/stat" -c "%s" "$f"'

expect_hit_lines "$REAL_TOKENS" '1 2' "GNU escape classes inside string literals still match after masking" \
  "grep -E '\\\\bword' file" \
  'sort -V list'

expect_hit_lines "$REAL_TOKENS" '1' "an outer -- does not hide a GNU-only call inside a substitution" \
  'printf -- "%s\n" "$(stat -c "%s" "$g")"'

expect_hit_lines "$REAL_TOKENS" '1' "an inner command list no longer lets an outer || excuse the GNU call" \
  'x=$(stat -c "%s" "$g"; true) || stat -f "%z" "$g"'

expect_hit_lines "$REAL_TOKENS" '' "the substitution-wrapped stat ladder is still auto-guarded" \
  'x=$(stat -c "%s" "$g") || y=$(stat -f "%z" "$g")'

expect_hit_lines "$REAL_TOKENS" '' "the backquoted stat ladder is auto-guarded too" \
  'size=`stat -c "%s" "$g"` || size=`stat -f "%z" "$g"`'

expect_hit_lines "$REAL_TOKENS" '' "a closing backquote bounds the command segment" \
  'stamp=`date +%s` test -d "$dir"' \
  'meta=`stat "$file"` tool -c x'

expect_hit_lines "$REAL_TOKENS" '' "bash &> and &>> are read as redirections, not as a background separator" \
  'stat -c "%s" "$g" &>/dev/null || stat -f "%z" "$g"' \
  'stat -c "%s" "$g" &>>log || stat -f "%z" "$g"'

expect_hit_lines "$REAL_TOKENS" '1' "a lone control & still separates the GNU call from the later ||" \
  'stat -c "%s" "$g" & true || stat -f "%z" "$g"'

expect_hit_lines "$REAL_TOKENS" '' "a real BSD -f counterpart is recognized as the fallback" \
  'stat -c "%s" "$g" || stat -f "%z" "$g"'

expect_each_flagged "$REAL_TOKENS" \
  'unprovable fallback rejected (trusted side): {}' \
  'a fallback whose -f is not a parsed option must be rejected: {}' <<'CASES'
stat -c "%s" "$g" || stat -- -f
stat -c "%s" "$g" || stat "--" -f
stat -c "%s" "$g" || y=$(stat -- -f)
stat -c "%s" "$g" || stat "$g" -f "%z"
stat -c "%s" "$g" || stat -tf "%z" "$g"
stat -c "%s" "$g" || stat -f
stat -c "%s" "$g" || stat -f # comment, not a format
CASES

expect_none_flagged "$REAL_TOKENS" \
  'provable fallback still guarded: {}' \
  'a genuine BSD fallback spelling must stay guarded: {}' <<'CASES'
stat -c "%s" "$g" || stat -Lf "%z" "$g"
stat -c "%s" "$g" || stat -f%z "$g"
stat -c "%s" "$g" || stat -t "%Y" -f "%z" "$g"
stat -c "%s" "$g" || stat -Ht "%Y" -f "%z" "$g"
CASES

expect_hit_lines "$REAL_TOKENS" '1' "a -f in a detached -t's argument slot is not a parsed option" \
  'stat -c "%s" "$g" || stat -t -f "%z" "$g"'

expect_hit_lines "$REAL_TOKENS" '1 2 3' "an option after a command-substitution operand is detected, nesting included" \
  'stat "$(get_file)" -c %s' \
  'date "$(get_when)" -d tomorrow' \
  'stat "$(dirname "$(x)")" -c %s'

expect_hit_lines "$REAL_TOKENS" '' "a ladder whose BSD side sits inside a substitution stays guarded" \
  'stat -c %s "$f" || x=$(stat -f %z "$f")' \
  'x=$(stat -c %s "$f") || x=$(stat -f %z "$f")'

expect_hit_lines "$REAL_TOKENS" '1 2' "a separator inside a parameter expansion no longer ends the command" \
  'stat ${file:-name;part} -c %s' \
  'date ${when:-a;b} -d tomorrow'

expect_hit_lines "$REAL_TOKENS" '' "a separator after an expansion still bounds the command" \
  'stat "${file}"; tool -c x' \
  'date "${when}"; test -d "$dir"'

expect_hit_lines "$REAL_TOKENS" '1' "a substitution nested in a parameter expansion is still scanned" \
  'x="${y:-$(stat -c %s "$f")}"'

expect_hit_lines "$REAL_TOKENS" '1 2 3 4' "a quoted date/stat option word is detected" \
  'date "-d" tomorrow +%s' \
  'date -"d" tomorrow +%s' \
  'stat "-c" %s "$f"' \
  'stat -"c" %s "$f"'

expect_hit_lines "$REAL_TOKENS" '' "a quoted flag on either side of the ladder is still a real fallback" \
  'stat "-c" %s "$f" || stat -f %z "$f"' \
  'stat -"c" %s "$f" || stat -f %z "$f"' \
  'stat -c %s "$f" || stat "-f" %z "$f"' \
  'stat -c %s "$f" || stat -"f" %z "$f"'

expect_hit_lines "$REAL_TOKENS" '1 3 5' "a backslash-continued invocation is matched as one command at its first line" \
  "date \\" \
  '  -d tomorrow +%s' \
  "stat \\" \
  '  -c %s "$f"' \
  'grep -P pattern file'

expect_hit_lines "$REAL_TOKENS" '1' "a continuation left open at end of file is still scanned" \
  "date \\" \
  "  -d @0 \\"

expect_hit_lines "$REAL_TOKENS" '2' "a trailing backslash in a comment does not continue into the next line" \
  "# explains date -d below \\" \
  'date -d tomorrow +%s'

expect_hit_lines "$REAL_TOKENS" '2' "an escaped backslash at end of line is not a line continuation" \
  "printf '%s' a\\\\" \
  'date -d @0'

expect_hit_lines "$REAL_TOKENS" '' "an annotation on a continuation line excuses the whole logical command" \
  "date \\" \
  '  -d @0 # portability-ok: dual-dialect helper'

expect_hit_lines "$REAL_TOKENS" '2' "a trailing backslash in an INLINE comment does not continue into the next line" \
  "echo ok # portability-ok: unrelated \\" \
  'date -d tomorrow +%s'

expect_hit_lines "$REAL_TOKENS" '1' "a commented-out || fallback does not guard the GNU-only call" \
  'stat -c "%s" "$f" # || stat -f "%z" "$f"'

expect_hit_lines "$REAL_TOKENS" '1' "comment masking does not disable construct matching inside an inline comment" \
  'echo ok # see date -d tomorrow'

expect_hit_lines "$REAL_TOKENS" '1 2 3' "an outer negation survives a substitution or subshell boundary" \
  '! x=$(stat -c "%s" "$f") || stat -f "%z" "$f"' \
  '! x=`stat -c "%s" "$f"` || stat -f "%z" "$f"' \
  '! ( stat -c "%s" "$f" ) || stat -f "%z" "$f"'

expect_hit_lines "$REAL_TOKENS" '1' "a negation inside the substitution is still detected" \
  'x=$(! stat -c "%s" "$f") || stat -f "%z" "$f"'

expect_hit_lines "$REAL_TOKENS" '' "a ! inside a test does not read as pipeline negation" \
  '[[ ! -f "$x" ]] && stat -c "%s" "$f" || stat -f "%z" "$f"'

expect_hit_lines "$REAL_TOKENS" '1 2 3' "a redirection attached to the command word no longer hides the option" \
  'date>/dev/null -d tomorrow' \
  'stat</dev/null -c %s "$f"' \
  'date>&2 -d tomorrow'

expect_hit_lines "$REAL_TOKENS" '' "widening the separator to a redirection keeps the operand negatives clean" \
  'git -c alias.x=status -c core.pager=cat log' \
  '[[ -d "$candidate" ]]' \
  'stat foo-c' \
  'stat "$file-c"' \
  'date "$x-d"'

expect_hit_lines "$REAL_TOKENS" '' "a grouped BSD fallback after || is recognized as a real ladder" \
  "stat -c '%s' \"\$f\" || (stat -f '%z' \"\$f\")" \
  "stat -c '%s' \"\$f\" || { stat -f '%z' \"\$f\"; }"

expect_hit_lines "$REAL_TOKENS" '1' "a stat inside a substitution ARGUMENT does not reach the || that follows" \
  "echo \"\$(stat -c '%s' \"\$f\")\" || stat -f '%z' \"\$f\""

expect_hit_lines "$REAL_TOKENS" '' "an assignment-wrapped ladder still propagates the status and stays guarded" \
  'x=$(stat -c "%s" "$f") || y=$(stat -f "%z" "$f")' \
  'x=$(stat -c "%s" "$1" 2>&1) || y=$(stat -f "%z" "$1")' \
  "size=\`stat -c '%s' \"\$f\"\` || size=\`stat -f '%z' \"\$f\"\`"

expect_hit_lines "$REAL_TOKENS" '1' "a { with no following blank does not open a fallback group" \
  "stat -c '%s' \"\$f\" || {stat -f '%z' \"\$f\""

expect_hit_lines "$REAL_TOKENS" '1' "a prefix redirection does not hide the negation before the command name" \
  '! 2>/dev/null stat -c "%s" "$f" || stat -f "%z" "$f"'
expect_hit_lines "$REAL_TOKENS" '' "a prefix redirection on the fallback keeps it a real ladder" \
  "stat -c '%s' \"\$f\" || 2>/dev/null stat -f '%z' \"\$f\""

expect_hit_lines "$REAL_TOKENS" '1' "a quoted } inside a parameter expansion does not close it early" \
  'stat ${f:-"};part"} -c %s'

expect_hit_lines "$REAL_TOKENS" '1' "a # straight after a closing paren opens a comment" \
  "(stat -c '%s' \"\$f\")# || stat -f '%z' \"\$f\""

expect_hit_lines "$REAL_TOKENS" '1 2' "a group opener does not excuse a fallback the group does not run first" \
  "stat -c '%s' \"\$f\" || { echo 'stat -f is unavailable'; }" \
  "stat -c '%s' \"\$f\" || ( true; stat -f '%z' \"\$f\" )"

expect_hit_lines "$REAL_TOKENS" '1' "a \$(( )) inside an expansion does not unbalance the frame stack" \
  'stat ${x:-$((1 | 2))} -c %s'
expect_hit_lines "$REAL_TOKENS" '1' "an arithmetic expansion in an operand still leaves the option visible" \
  'date -d "@$(( now + 1 ))" +%s'
expect_hit_lines "$REAL_TOKENS" '1' "an inner ( ) group does not close an arithmetic expansion early" \
  'stat "$(( ((1)) + 2 ))" -c %s'

expect_hit_lines "$REAL_TOKENS" '1' "a later substitution BESIDE the matched frame breaks the ladder" \
  "x=\$(stat -c '%s' \"\$f\") y=\$(true) || stat -f '%z' \"\$f\""
expect_hit_lines "$REAL_TOKENS" '' "a plain assignment beside the frame leaves the ladder intact" \
  "x=\$(stat -c '%s' \"\$f\") y=1 || stat -f '%z' \"\$f\""
expect_hit_lines "$REAL_TOKENS" '' "a frame nested inside the matched one does not take the status" \
  "x=\$(stat -c \"\$(fmt)\" \"\$f\") || stat -f '%z' \"\$f\""

expect_hit_lines "$REAL_TOKENS" '1' "a quote-spliced date command word is detected" \
  'd"a"te -d tomorrow'
expect_hit_lines "$REAL_TOKENS" '1' "a quote-spliced stat command word is detected" \
  'st"a"t -c %s "$f"'
expect_hit_lines "$REAL_TOKENS" '1 2' "a quoted or quote-spliced sed command word is detected" \
  '"sed" -i '\''s/x/y/'\'' file' \
  's"e"d -ni p file'
expect_hit_lines "$REAL_TOKENS" '1' "a quoted sed command word with --in-place is detected" \
  '"sed" --in-place '\''s/x/y/'\'' file'
expect_hit_lines "$REAL_TOKENS" '' "a quote-spliced BSD fallback still reads as a real ladder" \
  "st\"a\"t -c '%s' \"\$f\" || st\"a\"t -f '%z' \"\$f\""
expect_hit_lines "$REAL_TOKENS" '' "interleaved quote runs do not span separate words or longer names" \
  'printf "%s" "d" "a" "te -d x"' \
  'git -c alias.x=status -c core.x=1 diff' \
  '[[ -d "$candidate" ]] && echo yes'
expect_hit_lines "$REAL_TOKENS" '' "a quoted sed suffix inside a longer shell word is not flagged" \
  'x"sed" -i value' \
  'u"sed" --in-place x'

f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'stat %s\nbar%s -c %%s\n' "'foo" "'" >"$f"
if out="$(scan_paths "$REAL_TOKENS" "$f" 2>&1)"; then
  fail "a quoted newline should not hide the option, got success: $out"
elif grep -q "PORTABILITY: ${f}:1:" <<<"$out"; then
  ok "a quoted word spanning physical lines still reaches its option"
else
  fail "expected the hit at line 1, got: $out"
fi
rm -f "$f"

f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'x=%sopen\nstat -c %%s "$f"\ndate -d @0 +%%s # portability-ok: fixture\nclose%s\n' "'" "'" >"$f"
out="$(scan_paths "$REAL_TOKENS" "$f" 2>&1)"
if grep -q "PORTABILITY: ${f}:2:" <<<"$out" &&
  ! grep -q "PORTABILITY: ${f}:3:" <<<"$out"; then
  ok "a joined record reports per physical line and scopes its annotation there"
else
  fail "expected line 2 flagged and line 3 excused, got: $out"
fi
rm -f "$f"

f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'cat >/dev/null <<%sEOF%s\n"CustomRule%sPath" = %s./x%s\nEOF\ngrep -q %sneedle%s "$f"\nprintf "%%s" "x -Path y"\n' \
  "'" "'" '`' "'" "'" "'" "'" >"$f"
if scan_paths "$REAL_TOKENS" "$f" >/dev/null 2>&1; then
  ok "a heredoc body does not leak an open frame into the lines after it"
else
  fail "heredoc body leaked quote state: $(scan_paths "$REAL_TOKENS" "$f" 2>&1)"
fi
rm -f "$f"

f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'cat >/tmp/gen.sh <<%sEOF%s\nstat -c %%s "$f"\nEOF\n' "'" "'" >"$f"
if out="$(scan_paths "$REAL_TOKENS" "$f" 2>&1)"; then
  fail "a heredoc body must still be scanned, got success: $out"
else
  ok "a heredoc body is still scanned for constructs"
fi
rm -f "$f"

f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'x=$(stat -c %%s "$f"\n# || stat -f %%z "$f"\n)\n' >"$f"
if out="$(scan_paths "$REAL_TOKENS" "$f" 2>&1)"; then
  fail "a commented-out fallback in a joined record should not guard: $out"
else
  ok "a # opening a joined physical line still starts a comment"
fi
rm -f "$f"
TOK="$(one_token_list 'grep[[:space:]]+-P')"
fixture_tree::build TREE --sut "$SCRIPT"
mkdir -p "$TREE/plugins/demo/hooks"
printf 'hooks/hook-utils.sh\n' >"$TREE/scripts/cross-plugin-source-registry.txt"
printf 'grep -P x\n' >"$TREE/plugins/demo/hooks/hook-utils.sh"
printf 'grep -P x\n' >"$TREE/plugins/demo/hooks/not-registered.sh"
out="$(SHELL_PORTABILITY_TOKENS="$TOK" bash "$TREE/scripts/check-shell-portability.sh" --all 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"not-registered.sh"* && "$out" != *"hook-utils.sh"* ]]; then
  ok "a registered sync copy (plugins/*/hooks/hook-utils.sh) is exempt while an unregistered sibling still flags"
else
  fail "registered-sync-copy exemption: rc=$rc out=$out"
fi
rm -rf "$TREE"
rm -f "$TOK"

TOK="$(one_token_list 'grep[[:space:]]+-P')"
fixture_tree::build TREE --sut "$SCRIPT"
mkdir -p "$TREE/plugins/demo/hooks"
printf 'hooks/*.sh\n' >"$TREE/scripts/cross-plugin-source-registry.txt"
printf 'grep -P x\n' >"$TREE/plugins/demo/hooks/hook-utils.sh"
out="$(SHELL_PORTABILITY_TOKENS="$TOK" bash "$TREE/scripts/check-shell-portability.sh" --all 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"hook-utils.sh"* ]]; then
  ok "a glob-shaped registry entry exempts nothing (literal comparison)"
else
  fail "glob registry entry silently exempted a scannable file: rc=$rc out=$out"
fi
rm -rf "$TREE"
rm -f "$TOK"

fixture_tree::build TREE --label shell-portability-tree
printf 'grep[[:space:]]+-P\n' >"$TREE/tokens=custom.txt"
f="$(tmpsh 'grep -P x')"
if (
  cd "$TREE" || exit 2
  SHELL_PORTABILITY_TOKENS='tokens=custom.txt' bash "$SCRIPT" --paths "$f" >/dev/null 2>&1
); then
  fail "an identifier=value token path silently disabled every class"
else
  ok "an identifier=value token path is opened as a file, not read as an assignment"
fi
rm -rf "$TREE"
rm -f "$f"

TOK="$(mktemp "$TMP_ROOT/f.XXXXXX")"
printf '# only a comment, no active pattern\n' >"$TOK"
f="$(tmpsh 'grep -P x')"
out="$(SHELL_PORTABILITY_TOKENS="$TOK" bash "$SCRIPT" --paths "$f" 2>&1)"
rc=$?
if [[ $rc -eq 2 && "$out" == *"no active patterns"* ]]; then
  ok "an empty pattern set fails closed instead of reporting clean"
else
  fail "empty pattern set did not fail closed: rc=$rc out=$out"
fi
rm -f "$TOK" "$f"

out="$(awk -f "$SCAN_AWK" /dev/null 2>&1)"
rc=$?
if [[ $rc -eq 2 && "$out" == *"no active patterns"* ]]; then
  ok "the scanner program compiles and reaches END (awk -f, /dev/null)"
else
  fail "scanner program did not compile or did not reach END: rc=$rc out=$out"
fi

tok="$(one_token_list 'grep[[:space:]]+-P')"
f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'echo first\ngrep -P x\n' >"$f"
out="$(awk -f "$SCAN_AWK" "$tok" "$f" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == '2: grep[[:space:]]+-P -> grep -P x' ]]; then
  ok "the scanner program runs on its two operands alone and prints LINE: token -> text"
else
  fail "direct two-operand run: rc=$rc out=$out"
fi
rm -f "$tok" "$f"

fixture_tree::build TREE --sut "$SCRIPT"
rm -f "$TREE/scripts/lib/shell-portability-scan.awk"
f="$(tmpsh 'grep -P x')"
out="$(bash "$TREE/scripts/check-shell-portability.sh" --paths "$f" 2>&1)"
rc=$?
if [[ $rc -eq 2 && "$out" == *"scanner program not found"* ]]; then
  ok "a missing scanner program fails the gate closed, naming the path"
else
  fail "missing scanner program did not fail closed: rc=$rc out=$out"
fi
rm -rf "$TREE"
rm -f "$f"

expect_hit_lines "$REAL_TOKENS" '1 2' "an ampersand redirection after the command name does not hide the option" \
  'date&>/dev/null -d tomorrow' \
  'stat&>>log -c %s "$f"'

expect_hit_lines "$REAL_TOKENS" '1 2' "backslash quoting is recognized in the command word and the option" \
  'da\te -d tomorrow' \
  'date -\d tomorrow'

expect_hit_lines "$REAL_TOKENS" '1 2 3' "a quote-spliced long option is detected on either side of the --" \
  'date "--date" tomorrow' \
  'date --"date"=tomorrow' \
  'stat --"format"=%s "$f"'

expect_hit_lines "$REAL_TOKENS" '1' "a raw subshell inside a substitution does not pop the enclosing frame" \
  'x="$( (true); stat -c %s "$f"; true)" || stat -f %z "$f"'
expect_hit_lines "$REAL_TOKENS" '1' "a case pattern terminator still opens no frame" \
  'case "$x" in foo) stat -c %s "$f" ;; esac'

f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'x=$(stat -c %%s "$f"\ntrue) || stat -f %%z "$f"\n' >"$f"
if out="$(scan_paths "$REAL_TOKENS" "$f" 2>&1)"; then
  fail "a later command on a newline owns the status, so this is no ladder: $out"
else
  ok "a structural newline inside a substitution breaks the ladder"
fi
rm -f "$f"

expect_hit_lines "$REAL_TOKENS" '' "a spaced redirection operand keeps the fallback a real ladder" \
  "stat -c '%s' \"\$f\" || 2> /dev/null stat -f '%z' \"\$f\""

f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'cat >/tmp/gen.sh <<%sEOF%s\n# portability-scope: generated fixture\nEOF\nstat -c %%s "$f"\n' \
  "'" "'" >"$f"
if out="$(scan_paths "$REAL_TOKENS" "$f" 2>&1)"; then
  fail "a heredoc-body scope line must not exempt the file, got success: $out"
else
  ok "a portability-scope line inside a heredoc body exempts nothing"
fi
rm -f "$f"
f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'stat -c %%s "$f"\n# portability-scope: this file is a fixture corpus\n' >"$f"
if scan_paths "$REAL_TOKENS" "$f" >/dev/null 2>&1; then
  ok "a genuine portability-scope declaration still exempts the whole file"
else
  fail "the file-scope declaration stopped working: $(scan_paths "$REAL_TOKENS" "$f" 2>&1)"
fi
rm -f "$f"

expect_hit_lines "$REAL_TOKENS" '1 2 3 4 5' "ANSI-C and locale quote splices are detected in the name and the option" \
  "d\$'a'te -d tomorrow" \
  "date -\$'d' tomorrow" \
  "st\$'a't -c %s \"\$f\"" \
  "stat -\$'c' %s \"\$f\"" \
  'date $"--date"=tomorrow'

expect_hit_lines "$REAL_TOKENS" '' "a bare \$ is not admitted as a quote-run character" \
  'validate -d $config' \
  'd$a$t$e -d tomorrow'

for opener in "x='foo" 'y="foo' 'z=$(echo foo'; do
  case "$opener" in
    "x='foo") closer="bar'" ;;
    'y="foo') closer='bar"' ;;
    *) closer=')' ;;
  esac
  f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
  printf '%s\n' "$opener" '# portability-scope: bogus' "$closer" 'date -d tomorrow' >"$f"
  if out="$(scan_paths "$REAL_TOKENS" "$f" 2>&1)"; then
    fail "a scope marker inside an open construct ($opener) must exempt nothing: $out"
  else
    ok "a scope marker inside an open construct ($opener) grants no file scope"
  fi
  rm -f "$f"
done

f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf '%s\n' 'date -d tomorrow' '  # portability-scope: this file is a fixture corpus' >"$f"
if scan_paths "$REAL_TOKENS" "$f" >/dev/null 2>&1; then
  ok "an indented declaration after the hit still exempts the whole file"
else
  fail "the file-scope declaration stopped working: $(scan_paths "$REAL_TOKENS" "$f" 2>&1)"
fi
rm -f "$f"

f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'stat -c %%s $(\\\n(1 | 2)) || stat -f %%z f\n' >"$f"
if scan_paths "$REAL_TOKENS" "$f" >/dev/null 2>&1; then
  ok "a \$(( split by a line continuation is still one arithmetic expansion"
else
  fail "a continuation inside \$(( broke a real ladder: $(scan_paths "$REAL_TOKENS" "$f" 2>&1)"
fi
rm -f "$f"
f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'stat -c %%s $((1 | 2)) || stat -f %%z f\n' >"$f"
if scan_paths "$REAL_TOKENS" "$f" >/dev/null 2>&1; then
  ok "the same ladder without the continuation is clean too"
else
  fail "the uncontinued control ladder must stay clean: $(scan_paths "$REAL_TOKENS" "$f" 2>&1)"
fi
rm -f "$f"

f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'v=$(true  # note\nstat -c %%s "$f" || stat -f %%z "$f")\n' >"$f"
if scan_paths "$REAL_TOKENS" "$f" >/dev/null 2>&1; then
  ok "an inline comment inside \$(...) ends at newline so the next line's || ladder still counts"
else
  fail "a comment on line 1 must end at newline and not hide line 2's ladder: $(scan_paths "$REAL_TOKENS" "$f" 2>&1)"
fi
rm -f "$f"
f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'v=$(true  # note\nstat -c %%s "$f")\n' >"$f"
if out="$(scan_paths "$REAL_TOKENS" "$f" 2>&1)"; then
  fail "an unguarded stat -c after an inline comment inside \$(...) should fire, got success: $out"
elif grep -q "PORTABILITY: ${f}:2:" <<<"$out"; then
  ok "an unguarded stat -c on the line after an inline comment inside \$(...) still fires"
else
  fail "expected the line-2 call reported, got: $out"
fi
rm -f "$f"
f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'v=$(true\nstat -c %%s "$f" || stat -f %%z "$f")\n' >"$f"
if scan_paths "$REAL_TOKENS" "$f" >/dev/null 2>&1; then
  ok "the same joined ladder without the comment is a real ladder"
else
  fail "the uncommented control must stay clean: $(scan_paths "$REAL_TOKENS" "$f" 2>&1)"
fi
rm -f "$f"

tok="$(one_token_list '!subst-replacement-ampersand')"
f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'a="${x//p/&} one\n${y//q/${z//r/&}} two"\n' >"$f"
if out="$(scan_paths "$tok" "$f" 2>&1)"; then
  fail "an & in a joined record should fire, got success: $out"
elif grep -q "PORTABILITY: ${f}:1: !subst-replacement-ampersand" <<<"$out"; then
  ok "an expansion closed before the commit point is still reported, at line 1"
else
  fail "expected the earliest & frame reported at line 1, got: $out"
fi
rm -f "$f" "$tok"

f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'stat -c %%s "$f" $(( (1 +\n2)) || stat -f %%z "$f"\n' >"$f"
if out="$(scan_paths "$REAL_TOKENS" "$f" 2>&1)"; then
  fail "a || inside an unterminated arithmetic expansion should not guard: $out"
elif grep -q "PORTABILITY: ${f}:1:" <<<"$out"; then
  ok "an inner ( ) open across a join keeps the arithmetic expansion open"
else
  fail "expected the line-1 call reported, got: $out"
fi
rm -f "$f"
f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'stat -c %%s "$f" $(( (1 + 2)) || stat -f %%z "$f"\n' >"$f"
if scan_paths "$REAL_TOKENS" "$f" >/dev/null 2>&1; then
  fail "the unjoined control must report the same unguarded call"
else
  ok "the same arithmetic expansion on one line reports the same call"
fi
rm -f "$f"
f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'stat -c %%s "$f" $(printf %%s $(( (1 +\n2)) ) || stat -f %%z "$f"\n' >"$f"
if out="$(scan_paths "$REAL_TOKENS" "$f" 2>&1)"; then
  fail "a nested arithmetic frame should keep its depth across the join: $out"
elif grep -q "PORTABILITY: ${f}:1:" <<<"$out"; then
  ok "arithmetic depth is held per frame, one frame deeper included"
else
  fail "expected the line-1 call reported, got: $out"
fi
rm -f "$f"
f="$(mktemp --suffix=.sh "$TMP_ROOT/f.XXXXXX")"
printf 'stat -c %%s "$f" $(printf %%s $(( (1 + 2)) ) || stat -f %%z "$f"\n' >"$f"
if scan_paths "$REAL_TOKENS" "$f" >/dev/null 2>&1; then
  fail "the unjoined nested control must report the same unguarded call"
else
  ok "the nested shape on one line reports the same call"
fi
rm -f "$f"

probe_dir="$(mktemp -d "$TMP_ROOT/d.XXXXXX")" || exit 2
mkdir -p "$probe_dir/bin"
printf '#!/usr/bin/env bash\n[[ "${1:-}" == --version ]] && { echo "fake-a 1"; exit 0; }\nexit 0\n' >"$probe_dir/bin/fake-a"
printf '#!/usr/bin/env bash\n[[ "${1:-}" == --version ]] && { echo "fake-b 1"; exit 0; }\nexit 3\n' >"$probe_dir/bin/fake-b"
printf '#!/usr/bin/env bash\n[[ "${1:-}" == --version ]] && { echo "fake-a 1"; exit 0; }\nexit 0\n' >"$probe_dir/bin/fake-a-alias"
chmod +x "$probe_dir/bin/"*
printf 'awk "BEGIN { exit 0 }"\n' >"$probe_dir/calls-awk.test.sh"
printf 'exit 4\n' >"$probe_dir/always-fails.test.sh"
printf 'exit 0\n' >"$probe_dir/no-awk.test.sh"

probe() {
  PATH="$probe_dir/bin:$PATH" SHELL_PORTABILITY_AWKS="$1" bash "$SCRIPT" --awk-probe "${@:2}"
}

out="$(probe "fake-a fake-b" "$probe_dir/calls-awk.test.sh" 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"DIVERGENT: $probe_dir/calls-awk.test.sh: fake-a=0 fake-b=3"* ]]; then
  ok "--awk-probe reports a suite whose exit differs between two awks as DIVERGENT and exits 1"
else
  fail "--awk-probe should report DIVERGENT and exit 1, got rc=$rc: $out"
fi
out="$(probe "fake-a fake-b" "$probe_dir/no-awk.test.sh" 2>&1)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"ok: $probe_dir/no-awk.test.sh: fake-a=0 fake-b=0"* ]]; then
  ok "--awk-probe passes a suite that agrees under every awk"
else
  fail "--awk-probe should pass an agreeing suite, got rc=$rc: $out"
fi
out="$(probe "fake-a fake-b" "$probe_dir/always-fails.test.sh" 2>&1)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"FAILS UNDER EVERY AWK (not a divergence)"* ]]; then
  ok "--awk-probe names a suite failing under every awk without calling it a divergence"
else
  fail "--awk-probe should name a uniform failure and exit 0, got rc=$rc: $out"
fi
out="$(probe "fake-a fake-a-alias" "$probe_dir/calls-awk.test.sh" 2>&1)"
rc=$?
if ((rc == 2)) && [[ "$out" == *"needs two distinct awk implementations"* ]]; then
  ok "--awk-probe fails closed when two names share one version banner"
else
  fail "--awk-probe should exit 2 on one distinct implementation, got rc=$rc: $out"
fi
out="$(probe "fake-a fake-b" "$probe_dir/missing.test.sh" 2>&1)"
rc=$?
if ((rc == 2)) && [[ "$out" == *"no such suite"* ]]; then
  ok "--awk-probe fails closed on a missing suite"
else
  fail "--awk-probe should exit 2 on a missing suite, got rc=$rc: $out"
fi
if bash "$SCRIPT" --awk-probe >/dev/null 2>&1; then
  fail "--awk-probe with no suite should be a usage error"
else
  ok "--awk-probe with no suite is a usage error"
fi

cat >"$probe_dir/awk-v-regex.test.sh" <<'EOF'
prefix_re='\]\([^)]*$'
got="$(printf 'see [doc](a/b' | awk -v prefix_re="$prefix_re" '{ print ($0 ~ prefix_re) ? "open" : "closed" }')"
[[ "$got" == open ]]
EOF
cat >"$probe_dir/awk-environ-regex.test.sh" <<'EOF'
prefix_re='\]\([^)]*$'
got="$(printf 'see [doc](a/b' | PREFIX_RE="$prefix_re" awk '{ print ($0 ~ ENVIRON["PREFIX_RE"]) ? "open" : "closed" }')"
[[ "$got" == open ]]
EOF
if command -v gawk >/dev/null 2>&1 && command -v mawk >/dev/null 2>&1; then
  out="$(SHELL_PORTABILITY_AWKS="gawk mawk" bash "$SCRIPT" --awk-probe "$probe_dir/awk-v-regex.test.sh" 2>&1)"
  rc=$?
  if ((rc == 1)) && [[ "$out" == *"DIVERGENT: $probe_dir/awk-v-regex.test.sh: gawk=1 mawk=0"* ]] &&
    [[ "$out" == *'ENVIRON["NAME"]'* ]]; then
    ok "--awk-probe catches a regex handed through awk -v (gawk fails, mawk passes)"
  else
    fail "--awk-probe should catch the awk -v regex fixture, got rc=$rc: $out"
  fi
  out="$(SHELL_PORTABILITY_AWKS="gawk mawk" bash "$SCRIPT" --awk-probe "$probe_dir/awk-environ-regex.test.sh" 2>&1)"
  rc=$?
  if ((rc == 0)) && [[ "$out" == *"ok: $probe_dir/awk-environ-regex.test.sh: gawk=0 mawk=0"* ]]; then
    ok "--awk-probe passes the same regex read through ENVIRON[]"
  else
    fail "--awk-probe should pass the ENVIRON fixture, got rc=$rc: $out"
  fi
elif [[ -n "${CI:-}" ]]; then
  fail "the awk -v fixture pair needs gawk and mawk on PATH, and CI must carry both"
else
  printf 'NOT RUN: the awk -v fixture pair needs gawk and mawk on PATH\n'
fi
rm -rf "$probe_dir"

tok_grep="$(one_token_list 'grep[^;&|()]*[[:space:]]-[A-Za-z]*P([A-Za-z]|['\''"][A-Za-z]*['\''"])*([[:space:]|&;()]|[<>]([^(]|$)|$)')"
expect_hit_lines "$tok_grep" '' "comment inside a multi-line subshell ends at newline and does not bleed grep into later type -P" \
  $'if (\n  # comment inside multiline subshell\n  true\n); then\n  for _t in grep; do\n    type -P "$_t"\n  done\nfi'

expect_hit_lines "$tok_grep" '5' "real grep -P after a commented multi-line subshell is still flagged" \
  $'if (\n  # comment inside multiline subshell\n  true\n); then\n  grep -P foo bar\nfi'

if [[ ! -e "$TMP_ROOT/gate-errors" ]]; then
  ok "no scan above ended in a gate error"
else
  fail "a gate error stood in for a verdict: $(<"$TMP_ROOT/gate-errors")"
fi

test_harness::report
