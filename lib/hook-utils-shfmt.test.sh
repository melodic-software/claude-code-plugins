#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

_T_DIR="${BASH_SOURCE[0]%/*}"
[[ "$_T_DIR" == "${BASH_SOURCE[0]}" ]] && _T_DIR=.
_T_ROOT=$(cd "$_T_DIR/.." && pwd -P)
# shellcheck source=hook-bash-parse.sh
source "$_T_ROOT/lib/hook-bash-parse.sh"

PASS=0 FAIL=0
ok() {
  PASS=$((PASS + 1))
  printf 'ok   %s\n' "$1"
}
fail() {
  FAIL=$((FAIL + 1))
  printf 'FAIL %s\n' "$1" >&2
}

_T_TMP=$(mktemp -d)
trap 'rm -rf "${_T_TMP:?}"' EXIT

hash shfmt jq 2>/dev/null || {
  fail "shfmt and jq are required by this suite"
  printf 'PASS=%s FAIL=%s\n' "$PASS" "$FAIL"
  exit 1
}

segs=()
collect() { segs+=("$*"); }

segs_are() {
  local desc=$1 cmd=$2 got want
  shift 2
  segs=()
  hook::bash_parse_segments_shfmt "$cmd" collect
  got=$(printf '%s|' ${segs[@]+"${segs[@]}"})
  want=$(printf '%s|' "$@")
  if [[ "$got" == "$want" ]]; then ok "$desc"; else fail "$desc: got [$got], want [$want]"; fi
}

parses_with() {
  local out rc=0
  out=$(
    # shellcheck disable=SC2329  # the parse callback
    pw_cb() { printf '%s\n' "$*"; }
    hook::bash_parse_segments_shfmt "$2" pw_cb 2>&1
  ) || rc=$?
  if ((rc == 0)) && [[ $'\n'"$out"$'\n' == *$'\n'"$3"$'\n'* ]]; then ok "$1"; else fail "$1: exit $rc, [$out]"; fi
}
has_seg() {
  local desc=$1 cmd=$2 want=$3 s
  segs=()
  hook::bash_parse_segments_shfmt "$cmd" collect
  for s in ${segs[@]+"${segs[@]}"}; do
    if [[ "$s" == "$want" ]]; then
      ok "$desc"
      return
    fi
  done
  fail "$desc: [$want] not in [$(printf '%s|' ${segs[@]+"${segs[@]}"})]"
}

# shellcheck disable=SC2016  # the substitutions are the command text under test
{
  has_seg 'command substitution' 'echo $(git reset --hard)' 'git reset --hard'
  has_seg 'command substitution in double quotes' 'echo "x $(git reset --hard)"' 'git reset --hard'
  has_seg 'backtick substitution' 'echo `git reset --hard`' 'git reset --hard'
  has_seg 'escaped backtick nested in backticks' 'echo `echo \`git reset --hard\``' 'git reset --hard'
  has_seg 'process substitution' 'cat <(git reset --hard)' 'git reset --hard'
  has_seg 'substitution inside a parameter expansion' 'echo ${x:-$(git reset --hard)}' 'git reset --hard'
  has_seg 'substitution inside arithmetic' 'echo $(( $(git reset --hard) ))' 'git reset --hard'
  has_seg 'substitution inside an array' 'a=($(git reset --hard))' 'git reset --hard'
  has_seg 'substitution in a redirect target' 'echo >$(git reset --hard)' 'git reset --hard'
  has_seg 'subshell, block, if, while, for, function bodies' \
    '(a); { b; }; if c; then d; fi; while e; do f; done; for g in 1; do git reset --hard; done' 'git reset --hard'
  has_seg 'function body' 'f() { git reset --hard; }' 'git reset --hard'
  has_seg 'a case clause body' 'case x in a|b) git reset --hard;; esac' 'git reset --hard'
  has_seg 'an unquoted here-doc body substitution' $'cat <<E\n$(git reset --hard)\nE' 'git reset --hard'
  has_seg 'a backtick in an unquoted here-doc body' $'cat <<E\n`git reset --hard`\nE' 'git reset --hard'
  has_seg 'the round-4 reading ends the first statement' \
    'echo $(case x in a|esac) :;; esac)#; git reset --hard' 'git reset --hard'
  has_seg 'array then # keeps what follows' 'a=(x)#y; git reset --hard' 'git reset --hard'

  segs_are 'multibyte UTF-8 words are read as written' 'echo héllo 日本 ✓' 'echo héllo 日本 ✓'
  segs_are 'a quoted here-doc body runs nothing' $'cat <<\'E\'\n$(git reset --hard)\nE' 'cat'
  segs_are 'a comment after whitespace runs nothing' 'echo x #; git reset --hard' 'echo x'
  segs_are 'quoted text is one word' "echo 'git reset --hard'" 'echo git reset --hard'
  segs_are 'source order: statements, then here-doc bodies after them' \
    $'cat <<E; b\n$(c)\nE\nd' 'cat' 'b' 'd' 'c'
  segs_are 'a body substitution comes after the pipe the body feeds' \
    $'cat <<EOF |\n$(date)\nrm -rf ~\nEOF\nbash' 'cat' 'bash' 'date'
  segs_are 'an assignment prefix is a word of its command' 'FOO=bar git status' 'FOO=bar git status'
  segs_are 'keywords are not words of a command' 'if a; then b; fi' 'a' 'b'
  segs_are 'a redirect with no command calls no callback' '> f'
}

wq_seen=""
wq_collect() {
  [[ -n "$wq_seen" ]] || wq_seen="$(printf '%s|' "$@")${HOOK_SEG_WORD_QUOTED[*]}"
}
words_are() {
  local desc=$1 cmd=$2 want=$3
  wq_seen=""
  hook::bash_parse_segments_shfmt "$cmd" wq_collect
  if [[ "$wq_seen" == "$want" ]]; then ok "$desc"; else fail "$desc: got [$wq_seen], want [$want]"; fi
}
# shellcheck disable=SC2016  # the expansions are the command text under test
{
  words_are 'written, double-quoted, escaped' 'cat "a" b\ c' 'cat|a|b c|0 2 1'
  words_are 'quoted spans side by side are all quoted' "x 'a'\"b\"" 'x|ab|0 2'
  words_are 'a quoted span joined to plain text' 'x a"b"' 'x|ab|0 1'
  words_are 'an empty quoted word' 'x ""' 'x||0 2'
  words_are 'a double-quoted escape' 'x "a\"b\\c"' 'x|a"b\c|0 2'
  words_are 'ANSI-C quoting decodes' "x \$'a\\nb'" $'x|a\nb|0 2'
  words_are 'a backslash-newline joins the word' $'x a\\\nb' 'x|ab|0 1'
  words_are 'a parameter keeps its text' 'x $HOME/a "${y}b"' 'x|$HOME/a|${y}b|0 0 2'
  words_are 'a substitution keeps its text' 'x $(y z)' 'x|$(y z)|0 0'
  words_are 'multibyte text stays whole' 'x "héllo ✓" 日本語' 'x|héllo ✓|日本語|0 2 0'
  words_are 'a span after multibyte text keeps its place' 'é $(y) "$z"' 'é|$(y)|$z|0 0 2'
}
jq_list=""
hook::_bps_shfmt_to jq_list $'x $\'a\\nb\\rc\' "d\ne"'
if [[ -n "$jq_list" && "$jq_list" != *$'\n'* && "$jq_list" != *$'\r'* ]]; then
  ok "the parse list carries no raw newline or carriage return"
else
  fail "the parse list carries a raw newline or carriage return: $(printf '%q' "$jq_list")"
fi
words_are 'a CR and LF in words decode as written' $'x $\'a\\nb\\rc\' "d\ne"' $'x|a\nb\rc|d\ne|0 2 2'

redirs_seen=()
redirs_collect() {
  local rec="ARGV:$*" j
  for ((j = 0; j < ${#HOOK_SEG_REDIR_OP[@]}; j++)); do
    rec+=" R:${HOOK_SEG_REDIR_OP[j]}|${HOOK_SEG_REDIR_FD[j]}|${HOOK_SEG_REDIR_TARGET[j]}|${HOOK_SEG_REDIR_QUOTED[j]}|${HOOK_SEG_REDIR_OPAQUE[j]}"
  done
  redirs_seen+=("$rec")
}
redirs_are() {
  local desc=$1 cmd=$2 got want
  shift 2
  redirs_seen=()
  hook::bash_parse_segments_shfmt "$cmd" redirs_collect
  got="${redirs_seen[*]-}"
  want="$*"
  if [[ "$got" == "$want" ]]; then ok "$desc"; else fail "$desc: got [$got], want [$want]"; fi
}
redirs_are 'quoted target with whitespace is one word' 'echo x > "/dev/null ../etc"' \
  'ARGV:echo x R:>||/dev/null ../etc|1|0'
redirs_are 'here-doc opener then a glued redirect' $'cat <<EOF>file\nEOF' \
  'ARGV:cat R:<<||EOF|0|0 R:>||file|0|0'
redirs_are 'fd dup then a stdout redirect' 'echo x 2>&1 > file' \
  'ARGV:echo x R:>&|2|1|0|0 R:>||file|0|0'
redirs_are 'redirect ahead of the command word' '>file echo x' 'ARGV:echo x R:>||file|0|0'
redirs_are 'append and a stderr redirect' 'echo x >>f 2>err' 'ARGV:echo x R:>>||f|0|0 R:>|2|err|0|0'
redirs_are 'a here-string' 'read x <<<abc' 'ARGV:read x R:<<<||abc|0|0'
redirs_are 'a process substitution target is opaque' 'echo x > <(y)' \
  'ARGV:echo x R:>||<(y)|0|1' 'ARGV:y'
redirs_are '&> writes the file as > does' 'echo x &>f' 'ARGV:echo x R:>||f|0|0'
redirs_are 'a redirected block reports its target' '{ a; } >f' 'ARGV:} R:>||f|0|0' 'ARGV:a'
redirs_are 'a redirected subshell reports its target' '(a) >f' 'ARGV:) R:>||f|0|0' 'ARGV:a'

hd_are() {
  local desc=$1 cmd=$2 want=$3 got
  segs=()
  hook::bash_parse_segments_shfmt "$cmd" collect
  got=$(
    IFS='|'
    printf '%s' "${HOOK_HEREDOC_BODIES[*]-}"
  )
  if [[ "$got" == "$want" ]]; then ok "$desc"; else fail "$desc: got [$got], want [$want]"; fi
}
hd_are 'three on one line: quoted, <<- double-quoted, unquoted' \
  $'cat <<\'A\' <<-"B" <<C\na\nA\n\tb\n\tB\nc\nC\necho done' '21 25 1 1 A|25 31 1 1 B|31 35 0 1 C'
hd_are 'a multibyte body is counted in bytes' $'cat <<\'E\'\né\nE\n' '10 15 1 1 E'
hd_are 'a closing parenthesis ends the delimiter' $'(cat <<\'E\')\nx\nE\necho done' '12 16 1 1 E'
hd_are 'an opener inside double quotes is not one' $'echo "<<\'EOF\'"\nx\nEOF' ''
hd_are 'an empty body' $'cat <<E\nE\nx' '8 10 0 1 E'
hd_are 'an empty body whose opener is on line 2' $'echo hi\ncat <<\'E\'\nE' '18 19 1 1 E'
hd_are 'an empty body after an earlier body' $'cat <<A\na\nA\necho y\ncat <<B\nB' '8 12 0 1 A|27 28 0 1 B'
hd_are 'a substitution here-doc is listed in source order' \
  $'X=$(true <<A\nx\nA\n) bash <<A\nrm -rf /\nA' '13 17 0 1 A|28 38 0 1 A'
hd_are 'a body-nested here-doc is listed in source order' \
  $'cat <<E\n$(cat <<F\nf\nF\n)\nE\nbash <<G\ngit reset --hard\nG' '8 26 0 1 E|18 22 0 1 F|35 53 0 1 G'
hd_are 'a backslash-quoted delimiter' $'cat <<\\E\nx\nE\n' '9 13 1 1 E'

(
  # shellcheck disable=SC2030,SC2031
  declare -x LC_ALL=C.UTF-8
  mb='é日'
  before=${#mb}
  # shellcheck disable=SC2016  # the substitution is the command text under test
  hook::bash_parse_segments_shfmt 'echo $(x) é' :
  now=$(declare -p LC_ALL 2>/dev/null)
  if [[ "${#mb}" == "$before" && "$now" == 'declare -x LC_ALL="C.UTF-8"' ]]; then
    ok "the caller's LC_ALL comes back"
  else
    fail "the caller's LC_ALL came back as [$now], \${#mb} $before -> ${#mb}"
  fi
)

# shellcheck disable=SC2016  # the child shell expands these
reader_child='source "$1/lib/hook-bash-parse.sh"; HOOK_BPS_TIMEOUT=$2; cb() { printf "CALLED\n"; }; PATH=$3; hook::bash_parse_segments_shfmt "git status" cb; printf "RETURNED\n"'
BASH_BIN=$(type -P bash)
refused_with() {
  local desc=$1 path=$2 t=${3:-5} out rc s0 s1
  s0=$SECONDS
  mkdir -p "$_T_TMP/nohome"
  out=$(HOME="$_T_TMP/nohome" "$BASH_BIN" -c "$reader_child" -- "$_T_ROOT" "$t" "$path" 2>&1)
  rc=$?
  s1=$SECONDS
  if ((rc == 2)) && [[ "$out" == *BLOCKED* && "$out" != *CALLED* && "$out" != *RETURNED* ]]; then
    ok "$desc (exit 2, $((s1 - s0)) s)"
  else
    fail "$desc: exit $rc, output [$out]"
  fi
}
stub_dir() {
  local d="$_T_TMP/$1" t target
  shift
  mkdir -p "$d"
  for t in "$@"; do
    target=$(type -P "$t")
    printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${target//\'/\'\\\'\'}" >"$d/$t"
    chmod +x "$d/$t"
  done
  printf '%s' "$d"
}
stub_shfmt() {
  printf '#!%s\n%s\n' "$BASH_BIN" "$2" >"$1/shfmt"
  chmod +x "$1/shfmt"
}

refused_with 'refused when shfmt is missing' "$(stub_dir no-shfmt jq)"
export HOOK_BPS_FAIL_OPEN=1
refused_with 'refused when shfmt is missing, HOOK_BPS_FAIL_OPEN=1 inherited' "$(stub_dir no-shfmt jq)"
export -n HOOK_BPS_FAIL_OPEN
HOOK_BPS_FAIL_OPEN=0
d=$(stub_dir no-jq shfmt)
refused_with 'refused when jq is missing' "$d"
d=$(stub_dir fails jq timeout)
stub_shfmt "$d" 'exit 3'
refused_with 'refused when shfmt exits non-zero' "$d"
d=$(stub_dir garbage jq timeout)
stub_shfmt "$d" 'printf "not json"'
refused_with 'refused when shfmt prints no JSON' "$d"
d=$(stub_dir slow jq sleep)
stub_shfmt "$d" 'exec sleep 30'
refused_with 'refused when shfmt exceeds the timeout' "$d" 1
# A syntax error from the real shfmt.
# shellcheck disable=SC2016  # the child shell expands these
out=$("$BASH_BIN" -c 'source "$1/lib/hook-bash-parse.sh"; hook::bash_parse_segments_shfmt "echo (" :' -- "$_T_ROOT" 2>&1)
rc=$?
if ((rc == 2)) && [[ "$out" == *BLOCKED* ]]; then
  ok 'a syntax error is refused'
else
  fail "a syntax error: exit $rc, [$out]"
fi
reason_is() {
  local out
  out=$(HOME=${5:-$HOME} "$BASH_BIN" -c "$reader_child" -- "$_T_ROOT" "${4:-5}" "$3" 2>&1)
  if [[ "$out" == *"$2"* ]]; then ok "$1"; else fail "$1: [$2] not in [$out]"; fi
}
nohome="$_T_TMP/nohome"
reason_is 'the refusal names a missing shfmt' 'shfmt is not on PATH' "$(stub_dir no-shfmt jq)" 5 "$nohome"
reason_is 'the refusal names a missing jq' 'jq is not on PATH' "$(stub_dir no-jq shfmt)"
reason_is 'the refusal names the timeout' 'shfmt ran past 1 s' "$(stub_dir slow jq sleep)" 1
reason_is 'the timeout refusal names status 142' 'shfmt ran past 1 s (status 142 after ' "$(stub_dir slow jq sleep)" 1
d=$(stub_dir signaled jq)
# shellcheck disable=SC2016  # the stub expands these
stub_shfmt "$d" 'kill -TERM $$'
reason_is 'a signal death is not called a timeout' 'shfmt or jq ended on signal 15 after ' "$d"
reason_is 'a signal death names its status' 'not on the 5 s bound (status 143)' "$d"
d=$(stub_dir orphaned jq)
# shellcheck disable=SC2016  # the stub expands these
stub_shfmt "$d" 'kill -KILL $PPID'
reason_is 'a lost exit status is not called a timeout' "shfmt's exit status never reached its reader" "$d"
reason_is 'a lost exit status names status 254' 'inside the 5 s bound (status 254)' "$d"
refused_with 'refused when the exit status never reaches the reader' "$d"
d=$(stub_dir slow-jq timeout sleep cat)
stub_shfmt "$d" 'cat >/dev/null; exit 1'
printf '#!%s\ncat >/dev/null; sleep 1.5\n' "$BASH_BIN" >"$d/jq"
chmod +x "$d/jq"
reason_is 'a failed parse that used the whole bound reads no cause' 'shfmt rejected it but the parse used the whole 1 s bound' "$d" 1
d=$(stub_dir no-timeout sleep cat jq)
stub_shfmt "$d" 'cat >/dev/null
case " $* " in
  *" --to-json "*) sleep 0.2; exit 1 ;;
  *" zsh "*) exit 0 ;;
  *) sleep 1.2; echo "<standard input>:1:1: not bash" >&2; exit 1 ;;
esac'
out=$("$BASH_BIN" -c "$reader_child" -- "$_T_ROOT" 1 "$d" 2>&1)
if [[ "$out" == *'shfmt rejects it as bash: <standard input>:1:1: not bash'* && "$out" != *'parses as zsh'* ]]; then
  ok 'with no timeout command, a bash re-read that uses the rest of the bound skips the zsh probe'
else
  fail "a bash re-read past the bound with no timeout command: [$out]"
fi
# shellcheck disable=SC2016  # the child shell expands these
out=$("$BASH_BIN" -c 'source "$1/lib/hook-bash-parse.sh"; hook::bash_parse_segments_shfmt "echo x; fi" :' -- "$_T_ROOT" 2>&1)
if [[ "$out" == *'shfmt rejects it as bash: '*'can only be used to end an'* ]]; then
  ok 'the refusal quotes the syntax error shfmt reports'
else
  fail "the refusal for a syntax error: [$out]"
fi
# shellcheck disable=SC2016  # the child shell expands these
out=$("$BASH_BIN" -c 'source "$1/lib/hook-bash-parse.sh"; hook::bash_parse_segments_shfmt "cat <<E; echo x" :; echo "rc=$?"' -- "$_T_ROOT" 2>&1)
if [[ "$out" == *'got no parse ('*'unclosed here-document'* || "$out" == *'got no parse (a here-doc with no closing delimiter line'* ]] &&
  [[ "$out" != *'rc='* ]]; then
  ok 'a here-doc with no closing line is refused on every shfmt version'
else
  fail "a here-doc with no closing line: [$out]"
fi
reader_refuses() {
  local out
  # shellcheck disable=SC2016  # the child shell expands these
  out=$("$BASH_BIN" -c 'source "$1/lib/hook-bash-parse.sh"; hook::bash_parse_segments_shfmt "$2" :; echo "rc=$?"' -- "$_T_ROOT" "$2" 2>&1)
  if [[ "$out" == *"got no parse ($3"* && "$out" != *'rc='* ]]; then
    ok "$1"
  else
    fail "$1: [$out]"
  fi
}
reader_refuses 'a CRLF here-doc shfmt closes but whose delimiter line never matches is refused by the reader' \
  $'cat <<EOF\r\nhi\r\nEOF\r\n' 'a here-doc with no closing delimiter line'
reader_refuses 'a here-doc opened in a regex-group substitution, text after it, is refused' \
  $'[[ x =~ k=($(: <<E)) ]]\necho HIT >&2\nE' 'a here-doc whose text starts after the substitution'
reader_refuses 'a here-doc opened in a bare regex-group substitution, text after it, is refused' \
  $'[[ x =~ ($(: <<E)) ]]\necho HIT >&2\nE' 'a here-doc whose text starts after the substitution'
reader_refuses 'a here-doc opened in a command substitution, text after it, is refused' \
  $'echo $(: <<E)\necho HIT >&2\nE' 'a here-doc whose text starts after the substitution'
reader_refuses 'a here-doc opened in a process substitution, text after it, is refused' \
  $'cat <(: <<E)\necho HIT >&2\nE' 'a here-doc whose text starts after the substitution'
reader_refuses 'a here-doc shfmt reads as empty but whose closing line comes later is refused' \
  $'cat <<E; [[ x =~ k=(<(:>w\n:)) ]]\necho HIT >&2\nE' 'a here-doc whose text bash and shfmt may start on different lines'
reader_refuses 'a double-quoted delimiter with a backslash escape is refused' \
  $': <<"E\\$"\nE$\necho HIT >&2\nE\\$' 'a here-doc delimiter with a backslash inside double quotes'
# Bash runs `echo HIT` in each of these, while shfmt reads that line as here-doc text.
# shellcheck disable=SC2016  # the substitutions are the command text under test
hd_line_split=(
  'a backslash-newline in a regex-group substitution' $'[[ x =~ ($(: <<E \\\n)) ]]\necho HIT >&2\nE'
  'a backslash-newline in a command substitution' $'x=$(: <<E \\\n)\necho HIT >&2\nE'
  'a backslash-newline straight after the delimiter' $'[[ x =~ k=($(: <<E\\\n)) ]]\necho HIT >&2\nE'
  'a double-quoted newline in the substitution' $'[[ x =~ k=($(: <<E "a\nb")) ]]\necho HIT >&2\nE'
  'a single-quoted newline in the substitution' $'[[ x =~ k=($(: <<E \'a\nb\')) ]]\necho HIT >&2\nE'
  'a nested substitution holding a newline' $'[[ x =~ k=($(: <<E $(\n))) ]]\necho HIT >&2\nE'
  'a <<- here-doc and a backslash-newline' $'[[ x =~ k=($(: <<-E \\\n)) ]]\necho HIT >&2\n\tE'
  'two here-docs and a backslash-newline' $'[[ x =~ k=($(: <<E <<F \\\n)) ]]\necho HIT >&2\nE\nF'
  'backticks inside the substitution and a backslash-newline' $'[[ x =~ k=($(echo `echo a` <<E \\\n)) ]]\necho HIT >&2\nE'
  'a newline in a later regex group' $'cat <<true; [[ x =~ (a\nb) ]]\ntrue\necho HIT >&2\ntrue'
  'a process substitution spanning a newline in a later regex group' $'cat <<true; [[ x =~ k=(<(:\n:)) ]]\ntrue\necho HIT >&2\ntrue'
  'a command substitution spanning a newline in a later regex group' $'cat <<E; [[ x =~ ($(:\n)) ]]\nE\necho HIT >&2\nE'
  'a bare newline in a later regex group' $'cat <<E; [[ x =~ (\n) ]]\nE\necho HIT >&2\nE'
  'a later regex group spanning a newline, closing line first' $'cat <<E; [[ x =~ k=(<(:>w\n:)) ]]\nE\necho HIT >&2\nE'
)
for ((i = 0; i < ${#hd_line_split[@]}; i += 2)); do
  reader_refuses "a here-doc with ${hd_line_split[i]} on its operator line is refused" \
    "${hd_line_split[i + 1]}" 'a here-doc whose text bash and shfmt may start on different lines'
done
hd_header_split=(
  'a backslash-newline inside a while header' $'cat <<E | while \\\nread -r l; do :; done\nx\nE\necho HIT >&2\nE'
  'a backslash-newline before do' $'cat <<E | while read -r l; \\\ndo :; done\nx\nE\necho HIT >&2\nE'
  'a backslash-newline before then' $'if cat <<E; \\\nthen :; fi\nx\nE\necho HIT >&2\nE'
  'a backslash-newline inside a brace group' $'cat <<E | { \\\n:; }\nx\nE\necho HIT >&2\nE'
  'a quoted newline in a while header' $'cat <<E | while [ "x\ny" ]; do break; done\nx\nE\necho HIT >&2\nE'
)
for ((i = 0; i < ${#hd_header_split[@]}; i += 2)); do
  reader_refuses "a here-doc with ${hd_header_split[i]} on its operator line is refused" \
    "${hd_header_split[i + 1]}" 'a here-doc whose text bash and shfmt may start on different lines'
done
# shellcheck disable=SC2016  # literal $ in the commands and expected segments
hd_header_open=(
  'a pipe into while' $'cat <<\'EOF\' | while read -r l; do\nbody\nEOF\necho "got:$l"; done' '<cat><read -r l><echo got:$l>'
  'a pipe into until' $'cat <<E | until ! read -r l; do\nbody\nE\necho "got:$l"; done' '<cat><read -r l><echo got:$l>'
  'a pipe into for' $'cat <<E | for i in 1; do\nbody\nE\nsed s/^/got:/; done' '<cat><for i in 1><sed s/^/got:/>'
  'a pipe into a brace group' $'cat <<E | {\nbody\nE\nread -r l; echo "got:$l"; }' '<cat><read -r l><echo got:$l>'
  'a pipe into case' $'cat <<E | case x in\nbody\nE\nx) sed s/^/got:/ ;; esac' '<cat><case x in><sed s/^/got:/>'
  'a function opened after it' $'cat <<E; f() {\nbody\nE\necho got:f; }; f' '<cat><echo got:f><f>'
  'an if nested in a while' $'cat <<E | while read -r l; do if true; then\nbody\nE\necho "got:$l"; fi; done' '<cat><read -r l><true><echo got:$l>'
)
for ((i = 0; i < ${#hd_header_open[@]}; i += 3)); do
  # shellcheck disable=SC2016  # the child shell expands these
  out=$("$BASH_BIN" -c 'source "$1/lib/hook-bash-parse.sh"; cb() { printf "<%s>" "$*"; }; hook::bash_parse_segments_shfmt "$2" cb; echo " rc=$?"' -- "$_T_ROOT" \
    "${hd_header_open[i + 1]}" 2>&1)
  if [[ "$out" == "${hd_header_open[i + 2]} rc=0" ]]; then
    ok "a here-doc with ${hd_header_open[i]} on its operator line parses: bash and shfmt both start its text on the next line"
  else
    fail "a here-doc with ${hd_header_open[i]} on its operator line: [$out]"
  fi
done
# shellcheck disable=SC2016  # the child shell expands these
out=$("$BASH_BIN" -c 'source "$1/lib/hook-bash-parse.sh"; cb() { printf "<%s>" "$*"; }; hook::bash_parse_segments_shfmt "$2" cb; echo " rc=$?"' -- "$_T_ROOT" \
  $'echo $((1<<2)); cat <<C <<D\nC\nd\nD\ncat <<A <<B\na\nA\nb\nB\necho OK' 2>&1)
# shellcheck disable=SC2016  # a literal $(( in the expected segment
if [[ "$out" == '<echo $((1<<2))><cat><cat><echo OK> rc=0' ]]; then
  ok 'a shift before a here-doc, and two here-docs on one line, still parse'
else
  fail "a shift before a here-doc and stacked here-docs: [$out]"
fi
# shellcheck disable=SC2016  # the child shell expands these
out=$("$BASH_BIN" -c 'source "$1/lib/hook-bash-parse.sh"; cb() { printf "<%s>" "$*"; }; hook::bash_parse_segments_shfmt "$2" cb; echo " rc=$?"' -- "$_T_ROOT" \
  $'x=$(cat <<"E"\nhi\nE\n); echo $(echo $((3<<1)))' 2>&1)
# shellcheck disable=SC2016  # a literal $(( in the expected segment
if [[ "$out" == *'<echo $((3<<1))> rc=0' ]]; then
  ok 'a here-doc whose text sits inside its substitution, and a shift inside one, still parse'
else
  fail "a here-doc inside its substitution: [$out]"
fi
hint_is() {
  local out
  # shellcheck disable=SC2016  # the child shell expands these
  out=$("$BASH_BIN" -c 'source "$1/lib/hook-bash-parse.sh"; hook::bash_parse_segments_shfmt "$2" :' -- "$_T_ROOT" "$2" 2>&1)
  if [[ "$out" == *"$3"* ]]; then ok "$1"; else fail "$1: [$3] not in [$out]"; fi
}
no_find_hint() {
  local out
  # shellcheck disable=SC2016  # the child shell expands these
  out=$(env "${@:3}" "$BASH_BIN" -c 'source "$1/lib/hook-bash-parse.sh"; hook::bash_parse_segments_shfmt "$2" :' -- "$_T_ROOT" "$2" 2>&1)
  if [[ "$out" == *'shfmt rejects it as bash'* && "$out" != *grouping* ]]; then ok "$1"; else fail "$1: [$out]"; fi
}
find_hint="escape find's grouping parentheses as \\( and \\)"
hint_is 'an unescaped find group names the cause' 'find . ( -name a -o -name b ) -print' "$find_hint"
hint_is 'a find group on a later line names the cause' $'cd /tmp\nfind . ( -name a -o -name b )' "$find_hint"
hint_is 'a find group on a continued line names the cause' $'find . -type f \\\n  ( -name a -o -name b ) -print' "$find_hint"
hint_is "a find group after find's own \\; names the cause" 'find . -name x -exec rm {} \; -o ( -name y )' "$find_hint"
hint_is 'a find group after a quoted ; names the cause' "find . -exec sh -c 'a; b' \\; -o ( -name y )" "$find_hint"
hint_is 'a find group after a 2>&1 redirect names the cause' 'find . -name x 2>&1 ( -name y )' "$find_hint"
hint_is 'a find group after a &> redirect names the cause' 'find . -name x &>/dev/null ( -name y )' "$find_hint"
hint_is 'a find group after a double-quoted ; names the cause' 'find . -exec sh -c "a; b" \; -o ( -name y )' "$find_hint"
hint_is 'an apostrophe in a comment above does not hide a find group' $'# don\'t\nfind . -name \'a\' ( -o -name b )' "$find_hint"
hint_is 'an apostrophe in a here-document body above does not hide a find group' $'cat <<\'EOF\'\nit\'s\nEOF\nfind . -name \'a*\' ( -o -name b )' "$find_hint"
hint_is 'a find group after a quote that opened on an earlier line names the cause' $'git commit -m \'a\nb\' && find . ( -name x )' "$find_hint"
hint_is 'an unclosed single quote names the usual cause' "echo 'it's here'" 'an apostrophe inside single quotes'
# shellcheck disable=SC2016  # the backtick is the command text under test
hint_is 'an unclosed double quote names the usual cause' 'echo "a `b' 'a backtick inside double quotes'
no_find_hint 'a stray ( outside find gets no find hint' 'echo ( x )'
no_find_hint 'a stray ( in a later command than find gets no find hint' 'ls find f; echo a ( x )'
no_find_hint 'a stray ( piped into find gets no find hint' 'echo a ( x ) | find . -name y'
no_find_hint 'a stray ( on a line after a find gets no find hint' $'find . -name x\necho a ( x )'
# shellcheck disable=SC2016  # the command text under test
no_find_hint 'a stray ( after a find substitution gets no find hint' 'echo $(find . -name a) ( x )'
# shellcheck disable=SC2016  # the child shell expands these
hint_timer='source "$1/lib/hook-bash-parse.sh"; c=$(cat); err=$(printf %s "$c" | shfmt -ln bash 2>&1 >/dev/null); HOOK_BPS_FAIL=; t0=$EPOCHREALTIME; hook::_bps_syntax_hint "$c" "${err%%"$2"*}"; printf "%s %s" $(((10#${EPOCHREALTIME//[!0-9]/} - 10#${t0//[!0-9]/}) / 1000)) "$HOOK_BPS_FAIL"'
hint_to=()
command -v timeout >/dev/null 2>&1 && hint_to=(timeout 20)
hint_within() {
  local out ms
  out=$(printf %s "$2" | ${hint_to[@]+"${hint_to[@]}"} "$BASH_BIN" -c "$hint_timer" -- "$_T_ROOT" $'\n' 2>&1)
  ms=${out%% *}
  if [[ "$ms" =~ ^[0-9]+$ ]] && ((ms < 1000)) && [[ "$out" == *"$3"* ]]; then ok "$1 ($ms ms)"; else fail "$1: [$out]"; fi
}
printf -v row '%300s' ''
row=${row// /"'' "}
big=''
for ((i = 0; i < 110; i++)); do big+=$row$'\n'; done
hint_within 'a find group under 100 KB of earlier lines gets its hint in under 1 s' "${big}find . ( -name x )" "$find_hint"
hint_within 'a find group continued from 100 KB of lines is read in under 1 s' "${big//$'\n'/$'\\\n'}find . ( -name x )" ''
line=${big//$'\n'/}
printf -v pad '%2041s' ''
hint_is 'a find group 2048 bytes into its line names the cause' "${pad}find . ( -name x )" "$find_hint"
no_find_hint 'a find group past 2048 bytes into its line gets no find hint' " ${pad}find . ( -name x )"
hint_within 'a find group after 16 KB on its own line is read in under 1 s' "${line:0:16200}find . ( -name x )" ''
printf -v cont '%200000s' ''
hint_within 'a find group continued from 200,000 short lines stops its walk at 2 KB in under 1 s' "${cont// /$'\\\n'}find . ( -name x )" ''
utf8=''
for loc in C.UTF-8 en_US.UTF-8; do
  # shellcheck disable=SC2016  # the child shell expands these
  [[ $(env LC_ALL="$loc" "$BASH_BIN" -c 's=$1; printf %s "${#s}"' -- $'\xc3\xa9' 2>/dev/null) == 1 ]] && utf8=$loc && break
done
if [[ -n "$utf8" ]]; then
  no_find_hint "shfmt's byte column places a ( after multibyte text in a $utf8 locale" \
    $'echo \xc3\xa9\xc3\xa9\xc3\xa9\xc3\xa9\xc3\xa9\xc3\xa9\xc3\xa9\xc3\xa9\xc3\xa9\xc3\xa9 ( find x y z )' LC_ALL="$utf8"
else
  fail 'no UTF-8 locale (C.UTF-8 or en_US.UTF-8) to test byte columns in'
fi
# shellcheck disable=SC2016  # the child shell expands these
out=$("$BASH_BIN" -c 'source "$1/lib/hook-bash-parse.sh"; hook::bash_parse_segments_shfmt "find . -name x; ls . (a|b)*" :' -- "$_T_ROOT" 2>&1)
if [[ "$out" == *'parses as zsh'* && "$out" != *grouping* ]]; then
  ok 'a zsh glob after a find command still gets the zsh probe'
else
  fail "a zsh glob after a find command: [$out]"
fi
bound_is() {
  local desc=$1 want=$2 got
  shift 2
  # shellcheck disable=SC2016  # the child shell expands these
  got=$(env -u CLAUDE_PLUGIN_OPTION_SHFMT_PARSE_TIMEOUT_SECONDS "$@" "$BASH_BIN" -c 'OSTYPE=$T_OSTYPE; source "$1/lib/hook-bash-parse.sh"; [[ -z "${T_CAP-}" ]] || hook::bps_cap_timeout "$T_CAP"; printf %s "$HOOK_BPS_TIMEOUT"' -- "$_T_ROOT" 2>&1)
  if [[ "$got" == "$want" ]]; then ok "$desc"; else fail "$desc: bound [$got], want [$want]"; fi
}
bound_is 'the parse bound is 5 s on Linux' 5 T_OSTYPE=linux-gnu
bound_is 'the parse bound is 15 s under Git Bash' 15 T_OSTYPE=msys
bound_is 'the parse bound is 15 s under Cygwin' 15 T_OSTYPE=cygwin
bound_is 'shfmt_parse_timeout_seconds sets the bound' 9 T_OSTYPE=msys CLAUDE_PLUGIN_OPTION_SHFMT_PARSE_TIMEOUT_SECONDS=9
bound_is 'a fractional option keeps its whole seconds' 7 T_OSTYPE=linux-gnu CLAUDE_PLUGIN_OPTION_SHFMT_PARSE_TIMEOUT_SECONDS=7.5
bound_is 'an option over the maximum is held at the maximum' 15 T_OSTYPE=linux-gnu CLAUDE_PLUGIN_OPTION_SHFMT_PARSE_TIMEOUT_SECONDS=500
bound_is 'a zero option keeps the platform bound' 5 T_OSTYPE=linux-gnu CLAUDE_PLUGIN_OPTION_SHFMT_PARSE_TIMEOUT_SECONDS=0
bound_is 'a non-numeric option keeps the platform bound' 15 T_OSTYPE=msys CLAUDE_PLUGIN_OPTION_SHFMT_PARSE_TIMEOUT_SECONDS=abc
bound_is "a calling row's cap lowers the bound" 6 T_OSTYPE=msys T_CAP=6
bound_is 'a cap above the bound leaves it' 5 T_OSTYPE=linux-gnu T_CAP=6
cloudhome="$_T_TMP/cloudhome"
mkdir -p "$cloudhome/.local/state/claude-guardrails"
printf 'download failed: curl exit 6\n' >"$cloudhome/.local/state/claude-guardrails/shfmt-install-failed"
reason_is 'the refusal names a failed cloud install' \
  "the session's shfmt install failed: download failed: curl exit 6" "$(stub_dir no-shfmt jq)" 5 "$cloudhome"
lbhome="$_T_TMP/lbhome"
mkdir -p "$lbhome/.local/bin"
printf '#!/bin/sh\nHOME=%q exec %q "$@"\n' "$HOME" "$(type -P shfmt)" >"$lbhome/.local/bin/shfmt"
chmod +x "$lbhome/.local/bin/shfmt"
# shellcheck disable=SC2016  # the child shell expands these
if out=$(HOME=$lbhome "$BASH_BIN" -c 'source "$1/lib/hook-bash-parse.sh"; cb() { printf "%s\n" "$*"; }; PATH=$2; hook::bash_parse_segments_shfmt "git status" cb' -- "$_T_ROOT" "$(stub_dir lb-no-shfmt jq)" 2>&1) &&
  [[ "$out" == 'git status' ]]; then
  ok 'a shfmt in ~/.local/bin parses when PATH lacks one'
else
  fail "a shfmt in ~/.local/bin: [$out]"
fi
d=$(stub_dir answers jq shfmt)
# shellcheck disable=SC2016  # the child shell expands these
if out=$("$BASH_BIN" -c 'source "$1/lib/hook-bash-parse.sh"; cb() { printf "%s\n" "$*"; }; PATH=$2; hook::bash_parse_segments_shfmt "git status" cb' -- "$_T_ROOT" "$d" 2>&1) &&
  [[ "$out" == 'git status' ]]; then
  ok 'a shfmt that answers in time returns the parse'
else
  fail "a shfmt that answers in time: [$out]"
fi

extglob_refused() {
  local out rc=0
  # shellcheck disable=SC2016  # the child shell expands these
  out=$("$BASH_BIN" -c 'source "$1/lib/hook-bash-parse.sh"; hook::bash_parse_segments_shfmt "$2" :' -- "$_T_ROOT" "$2" 2>&1) || rc=$?
  if ((rc == 2)) && [[ "$out" == *'an extglob pattern, which shfmt and bash do not read the same way'* ]]; then
    ok "$1"
  else
    fail "$1: exit $rc, [${out:0:200}]"
  fi
}
# shellcheck disable=SC2016  # the command text under test
{
  extglob_refused 'a !(…) at a command start is refused' '!(git reset --hard)'
  extglob_refused 'a !(x)# then a command is refused' '!(x)#; git reset --hard'
  extglob_refused 'a !(…) argument is refused' 'ls !(*.md)'
  extglob_refused 'a !(…) after -- is refused' 'rm -- !(keep.txt)'
  extglob_refused 'a !(…) [[ pattern is refused' '[[ $x == !(foo) ]]'
  extglob_refused 'shopt then a !(…) argument is refused' $'shopt -s extglob\nls !(x)'
  extglob_refused 'a plain @(a|b) is refused' 'ls @(a|b)'
  extglob_refused 'a ${var} inside a pattern is refused' 'ls @(${x}|y)'
  extglob_refused 'a handful of extglob patterns are refused' 'ls @(a) @(b) !(c) +(d)'
  extglob_refused 'a ${ cmd; } inside a pattern is refused' 'echo @(${ git reset --hard; })'
  extglob_refused 'a ${| cmd; } inside a pattern is refused' 'echo @(${| git reset --hard; })'
  extglob_refused 'a ${<tab>cmd; } inside a pattern is refused' $'echo @(${\tgit reset --hard; })'
  extglob_refused 'a ${<newline>cmd; } inside a pattern is refused' $'echo @(${\ngit reset --hard; })'
  extglob_refused 'a ) inside ${…} in a pattern is refused' $'( echo @(${x:-) #$(git reset --hard)})\n)'
  extglob_refused 'a ) inside $[…] in a pattern is refused' $'( echo @($[ ) ] #$(git reset --hard))\n)'
}
parses_with 'a command with no extglob form parses' 'ls a* b?; echo x' 'echo x'

bps_nest='x'
for ((i = 0; i < 16; i++)); do bps_nest="!(x); @($bps_nest)"; done
bps_t0=$SECONDS
extglob_refused 'nested extglob patterns sixteen deep are refused' "echo @($bps_nest)"
if ((SECONDS - bps_t0 <= 20)); then ok 'the sixteen-deep nest refuses quickly'; else fail "the sixteen-deep nest took $((SECONDS - bps_t0)) s"; fi
bps_flat='echo'
for ((i = 0; i < 100; i++)); do bps_flat+=" @(a$i)"; done
extglob_refused 'a hundred extglob patterns are refused' "$bps_flat"

form_bash_hit() {
  local m o
  for m in +O -O; do
    o=$(cd "$_T_TMP" && exec "$BASH_BIN" "$m" extglob -c "$1" 2>&1 >/dev/null </dev/null)
    [[ $'\n'"$o"$'\n' == *$'\nHIT\n'* ]] && return 0
  done
  return 1
}
form() {
  local want=$1 cmd=$2 out rc=0
  form_bash_hit "$cmd" || {
    fail "doc form: bash does not run HIT in [$cmd], so the row proves nothing"
    return
  }
  out=$(hook::bash_parse_segments_shfmt "$cmd" hit_print 2>/dev/null) || rc=$?
  if [[ "$want" == refused ]]; then
    if ((rc == 2)); then ok "doc form refused: $cmd"; else fail "doc form $cmd: want refused, exit $rc, [$out]"; fi
  elif ((rc == 0)) && [[ $'\n'"$out"$'\n' == *$'\necho HIT\n'* ]]; then
    ok "doc form handled: $cmd"
  else
    fail "doc form $cmd: want handled, exit $rc, [$out]"
  fi
}
hit_print() { printf '%s\n' "$*"; }
# shellcheck disable=SC2016  # the substitutions are the command text under test
{
  form refused '!(x)#; echo HIT >&2'
  form refused '@(x)#; echo HIT >&2'
  form refused 'echo @(a|b)#; echo HIT >&2'
  form refused 'echo @(x;y)#; echo HIT >&2'
  form refused '!(echo HIT >&2)'
  form refused 'echo @(`echo HIT >&2`)'
  form refused 'echo @(<(echo HIT >&2))'
  form refused 'f@()#; echo HIT >&2'
  form refused 'echo @($(echo HIT >&2)|)'
  form refused 'echo +(`echo HIT >&2`|)'
  form refused 'echo @(;$(echo HIT >&2))'
  form refused "echo @(x')'\$(echo HIT >&2)) #'"
  # shellcheck disable=SC2016  # literal backticks in the command under test
  form refused "echo @(x')'\`echo HIT >&2\`) #'"
  form refused 'echo @(#$(echo HIT >&2))'
  form refused 'echo @(x #$(echo HIT >&2))'
  form refused $'echo @(x\n$(echo HIT >&2))'
  form refused $'echo *(x\t#`echo HIT >&2`)'
  form refused $'!(bash <<A\necho HIT >&2\nA\n)'
  form refused $'cat <<E2; !(x)#\n$(cat <<E1; !(x)#\n$(echo HIT >&2\n)\nE1\n)\nE2'
  form refused $'!(x)#\'\ncat <<B\n$(echo HIT >&2)\nB\n\' ; cat <<C\nc\nC'
  form handled 'echo $(case x in a|esac) :;; esac)#; echo HIT >&2'
  form handled 'echo $(case x in esac)#; echo HIT >&2'
  form handled 'echo $(case x in (a) :;; esac)#; echo HIT >&2'
  form handled '[[ x =~ (a|b) ]]; echo HIT >&2'
  form handled '[[ x =~ k=(a|b) ]]; echo HIT >&2'
  form handled '[[ x =~ (a b) ]]; echo HIT >&2'
  form handled '[[ x =~ a|b ]]; echo HIT >&2'
  form handled 'a=(x)#; echo HIT >&2'
  form handled $'a=(x\ny)#; echo HIT >&2'
  form handled 'echo $(echo ${x/)/})#; echo HIT >&2'
  form handled 'echo $(echo ${x/(/})#; echo HIT >&2'
  form refused '((a|b) ); echo HIT >&2'
  form refused 'echo $((a|b) ); echo HIT >&2'
  form refused '((:)); echo HIT >&2'
  form refused 'cat <<E; echo HIT >&2'
  form refused 'echo `case`; echo HIT >&2'
  form refused $'echo HIT >&2\nit\'s'
  form refused $'echo HIT >&2\necho (('
  form refused 'x[1]=2 echo HIT >&2'
  form refused $'echo HIT >&2\nprintf \xff'
  form refused "echo \`\$'\`; echo HIT >&2 #'\`"
  form refused "echo \`'\`; echo HIT >&2 #'"
  form refused $'echo `cat <<E`\necho HIT >&2\nE'
  form refused $'cat <<A; echo `:\necho HIT >&2`\nA'
  form handled 'echo `echo \`:\`#; echo HIT >&2`'
  form handled 'echo `echo \`echo \\\`echo HIT >&2\\\`\``'
  form handled $'cat <<E\n$\\\n(echo HIT >&2)\nE'
  form handled $'cat <<E\nit\'s $\\\n(echo HIT >&2) ok\'\nE'
  form refused $'cat <<E\n$\\\n(echo HIT >&2) $\\\n(\nE'
}
segs_are 'doc form handled: a CR before a newline is dropped' $'git reset --hard\r\n' 'git reset --hard'

unset CLAUDE_CODE_SESSION_ATTENDED
guard_rc() {
  local payload
  payload=$(jq -cn --arg c "$2" --arg d "$_T_ROOT" '{tool_name:"Bash",tool_input:{command:$c},cwd:$d,session_id:"t",hook_event_name:"PreToolUse"}')
  (cd "$_T_ROOT" && "$BASH_BIN" "$1" <<<"$payload" >/dev/null 2>&1)
}
guard_blocks() {
  guard_rc "$2" "$3"
  local rc=$?
  if ((rc == 2)); then ok "$1"; else fail "$1: exit $rc"; fi
}
GIT_GUARD="$_T_ROOT/plugins/guardrails/hooks/block-dangerous-git.sh"
ROOT_GUARD="$_T_ROOT/plugins/guardrails/hooks/block-root-delete-target.sh"
# shellcheck disable=SC2016  # the substitutions are the command text under test
{
  guard_blocks 'round-4: an esac pattern inside $(…) then #' "$GIT_GUARD" \
    'echo $(case x in a|esac) :;; esac)#; git reset --hard'
  guard_blocks 'nested escaped backtick' "$GIT_GUARD" \
    'echo `echo \` #\`; git reset --hard'
  guard_blocks '$(( with a backticked case, then #' "$GIT_GUARD" \
    'echo $((`case 1 in 1) echo 1;; esac`))#; git reset --hard'
  guard_blocks 'extglob holding a backticked ), then #' "$GIT_GUARD" \
    'echo @(`:)`)#; git reset --hard'
  guard_blocks '${…} holding a ), then #' "$GIT_GUARD" \
    'echo $(echo ${x/)/})#; git reset --hard'
  guard_blocks '${…} holding a (, then #' "$GIT_GUARD" \
    'echo $(echo ${x/(/})#; git reset --hard'
  guard_blocks 'a backtick in an abandoned $( ) in a here-doc body (git)' "$GIT_GUARD" \
    $'cat <<E\n$(cat <<\'X\'\n`\nX\n)\nit\'s $(git reset --hard) ok\'\nE'
  guard_blocks 'a backtick in an abandoned $( ) in a here-doc body (rm)' "$ROOT_GUARD" \
    $'cat <<E\n$(cat <<\'X\'\n`\nX\n)\nit\'s $(rm -rf /) ok\'\nE'
  guard_blocks 'apostrophes around $( ) after $(case …) in a here-doc body' "$GIT_GUARD" \
    $'cat <<E\n$(case x in x) :;; esac) it\'s $(git reset --hard) ok\'\nE'
  guard_blocks 'apostrophes around $( ) after $(cat <<X …) in a here-doc body' "$GIT_GUARD" \
    $'cat <<E\n$(cat <<X\nx\nX\n) it\'s $(git reset --hard) ok\'\nE'
}
guard_rc "$GIT_GUARD" 'git status'
rc=$?
if ((rc == 0)); then ok 'a clean git command is allowed'; else fail "a clean git command: exit $rc"; fi

refuses_at() {
  local payload rc err
  for c in "$4" "$5"; do
    payload=$(jq -cn --arg t "$3" --arg c "$c" --arg d "$_T_ROOT" '{tool_name:$t,tool_input:{command:$c},cwd:$d,session_id:"t",hook_event_name:"PreToolUse"}')
    err=$(cd "$_T_ROOT" && "$BASH_BIN" "$2" "${@:6}" <<<"$payload" 2>&1 >/dev/null)
    rc=$?
    if [[ "$c" == "$4" ]]; then
      if ((rc == 2)) && [[ "$err" == *'got no parse'* ]]; then ok "$1: refused"; else fail "$1: exit $rc, [${err:0:300}]"; fi
    else
      if ((rc == 0)); then ok "$1: the plain pair is allowed"; else fail "$1: the plain pair exits $rc, [${err:0:300}]"; fi
    fi
  done
}
GD="$_T_ROOT/plugins/guardrails/hooks"
# shellcheck disable=SC2016  # the commands are the text under test
{
  CLAUDE_PLUGIN_OPTION_BLOCK_CD_PREFIX_ENABLED=true refuses_at 'top-level parse in a guard' "$GD/block-cd-prefix.sh" Bash \
    'cd /tmp; x[1]=2 echo hi' 'cd /tmp; x=2 echo hi'
  refuses_at 'an sh -c operand re-parsed from a callback' "$GIT_GUARD" Bash \
    "bash -c 'x[1]=2 git status'" "bash -c 'x=2 git status'"
  refuses_at "an sh -c operand re-parsed from block-no-verify's callback" "$GD/block-no-verify.sh" Bash \
    "bash -c 'x[1]=2 git status'" "bash -c 'x=2 git status'"
  refuses_at "a git alias body re-parsed from block-no-verify's alias callback" "$GD/block-no-verify.sh" Bash \
    "git -c 'alias.st=status \"' st" "git -c 'alias.st=status' st"
  guard_blocks "an alias body re-parsed by block-no-verify runs commit --no-verify" "$GD/block-no-verify.sh" \
    "git -c 'alias.ci=commit --no-verify' ci -m x"
  refuses_at 'the PowerShell reduction parsed by a guard' "$GD/block-convention-violation.sh" PowerShell \
    'x[1]=2 git status' 'x=2 git status'
  refuses_at 'the shared library entry (github-post)' "$GD/block-github-post-content.sh" Bash \
    'x[1]=2 gh pr comment 1 --body hi' 'x=2 gh pr comment 1 --body hi'
  refuses_at 'the dispatcher shared parse' "$GD/run-guards.sh" Bash \
    'x[1]=2 git status' 'x=2 git status' block-dangerous-git.sh block-no-verify.sh block-cd-prefix.sh
  refuses_at 'a callback name passed to a library (worktree-path-lib)' \
    "$_T_ROOT/plugins/source-control/hooks/worktree-add-containment-gate.sh" Bash \
    "bash -c 'x[1]=2 git worktree add ../x'" "bash -c 'x=2 git worktree add ../x'"
  printf '#!/usr/bin/env bash\nd() { if (($1)); then d $(($1 - 1)); else exit 0; fi; }\nd 100\n' >"$_T_TMP/deep0.sh"
  refuses_at 'the forked rest of the chain after a deep exit' "$GD/run-guards.sh" Bash \
    'x[1]=2 git status' 'x=2 git status' "$_T_TMP/deep0.sh" block-dangerous-git.sh
  refuses_at 'repo-hygiene destructive-guard' \
    "$_T_ROOT/plugins/repo-hygiene/skills/clean/scripts/destructive-guard.sh" Bash \
    'x[1]=2 echo hi' 'x=2 echo hi'
}

printf 'PASS=%s FAIL=%s\n' "$PASS" "$FAIL"
((FAIL == 0))
