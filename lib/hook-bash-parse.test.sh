#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hook-bash-parse.sh
source "$LIB_DIR/hook-bash-parse.sh"

PASS=0
FAIL=0
ok() {
  PASS=$((PASS + 1))
  printf 'ok: %s\n' "$1"
}
fail() {
  FAIL=$((FAIL + 1))
  printf 'FAIL: %s\n' "$*" >&2
}

dec=""
hook::ansi_c_decode_to dec 'a\nb%s'
if [[ "$dec" == $'a\nb%s' ]]; then ok "ansi_c_decode_to decodes safely with % literals"; else fail "ansi_c_decode_to: $dec"; fi

segs=()
collect() { segs+=("$*"); }
hook::bash_parse_segments 'echo "hi" && git status >out.txt' collect
if [[ "${#segs[@]}" -eq 2 && "${segs[0]}" == "echo hi" && "${segs[1]}" == "git status" ]]; then
  ok "bash_parse_segments splits pipeline/chain segments"
else
  fail "bash_parse_segments: ${segs[*]}"
fi

rc=0
out=$(hook::bash_parse_segments 'echo (' collect 2>&1) || rc=$?
if [[ "$rc" -eq 2 && "$out" == BLOCKED:* ]]; then
  ok "bash_parse_segments fails closed on syntax error"
else
  fail "bash_parse_segments syntax error: rc=$rc out=$out"
fi
if [[ "$rc" -eq 2 && "$out" != *"parses as zsh"* ]]; then ok "a plain syntax error gets no zsh hint"; else fail "plain error hint: rc=$rc out=$out"; fi

rc=0
hook::bash_parse_segments_shfmt 'echo (' collect 1 >/dev/null 2>&1 || rc=$?
if [[ "$rc" -eq 1 ]]; then ok "bash_parse_segments_shfmt soft mode returns 1"; else fail "soft mode rc=$rc"; fi

rc=0
hook::bash_parse_segments_shfmt 'echo !(foo)' collect 1 >/dev/null 2>&1 || rc=$?
if [[ "$rc" -eq 1 ]]; then ok "bash_parse_segments_shfmt soft mode returns 1 on extglob"; else fail "soft mode extglob rc=$rc"; fi

rc=0
HOOK_BPS_MAX_PARSES=0 hook::bash_parse_segments_shfmt 'echo ok' collect 1 >/dev/null 2>&1 || rc=$?
if [[ "$rc" -eq 1 ]]; then ok "bash_parse_segments_shfmt soft mode returns 1 on max parses"; else fail "soft mode max parses rc=$rc"; fi

printf -v long '%5000s' ''
long=${long// /é}
printf -v many 'line %s\n' {1..1500}
hd_want() {
  local LC_ALL=C pre=$1 body=$2 delim=$3
  printf '%s %s 1 1 %s' "${#pre}" "$((${#pre} + ${#body} + ${#delim} + $4))" "$delim"
}
hd_check() {
  local label=$1 cmd=$2 i same=1
  shift 2
  hook::bash_parse_segments_shfmt "$cmd" collect 1 || same=0
  ((${#HOOK_HEREDOC_BODIES[@]} == $#)) || same=0
  for ((i = 0; same && i < $#; i++)); do
    [[ "${HOOK_HEREDOC_BODIES[i]}" == "${*:i+1:1}" ]] || same=0
  done
  if ((same)); then ok "$label"; else fail "$label: ${HOOK_HEREDOC_BODIES[*]} want $*"; fi
}
hd_open=$'cat <<\'EOF\'\n'
hd_check "a here-doc body of many lines keeps its offsets" "$hd_open$many"$'EOF\necho x' "$(hd_want "$hd_open" "$many" EOF 1)"
hd_body="a"$'\n'"$long"$'\n'"$many$long$long"$'\nb\n'
hd_check "a here-doc body with long lines keeps its offsets" "${hd_open}${hd_body}EOF" "$(hd_want "$hd_open" "$hd_body" EOF 0)"
hd_first="$hd_open$many"$'EOF\n'
hd_check "a second here-doc is read from its own start" "$hd_first$hd_open$hd_body"$'EOF\n' \
  "$(hd_want "$hd_open" "$many" EOF 1)" "$(hd_want "$hd_first$hd_open" "$hd_body" EOF 1)"

printf -v wide '%0120000d\n' 0
TIMEFORMAT=%U
cpu=$({ time hook::bash_parse_segments_shfmt "$hd_open$wide"$'EOF\necho x' collect 1 >/dev/null 2>&1; } 2>&1) || cpu="failed $cpu"
if [[ "$cpu" =~ ^[0-3][.,] ]]; then ok "a 120000-character here-doc line is read in linear time"; else fail "120000-character here-doc line: $cpu s of CPU, want under 4"; fi

rc=0
out=$(hook::bash_parse_segments 'for row in 1 2; do cs=$(echo a b); for c in ${=cs}; do echo "$c"; done; done' collect 2>&1) || rc=$?
if [[ "$rc" -eq 2 && "$out" == *"parses as zsh"* && "$out" == *'${=NAME}, zsh word splitting'* && "$out" == *"read -ra"* ]]; then
  ok "zsh word splitting still refuses, naming the construct and its bash spelling"
else
  fail "zsh word splitting: rc=$rc out=$out"
fi
rc=0
out=$(hook::bash_parse_segments 'echo ${(f)x}' collect 2>&1) || rc=$?
if [[ "$rc" -eq 2 && "$out" == *'${(flags)NAME}'* ]]; then ok "zsh parameter flags refuse with their hint"; else fail "zsh flags: rc=$rc out=$out"; fi

guard_words_of_zsh() {
  local IFS=' ' SHELL=/bin/zsh CLAUDE_CODE_SHELL=""
  segs=()
  hook::bps_user_shell_runs "$1"
  if hook::bash_parse_segments_shfmt "$1" collect 1 >/dev/null 2>&1; then
    printf -v got '%s|' "${segs[@]}"
  else
    got=refused
  fi
  hook::bps_user_shell_runs ""
}
while IFS= read -r line; do
  guard_words_of_zsh "${line%% => *}"
  if [[ "$got" == "${line#* => }" ]]; then ok "zsh as bash: $line"; else fail "zsh as bash: $line: got $got"; fi
done <<'CASES'
for x in ${=f}; do echo $x; done => for x in ${f}|echo $x|
echo "${(@f)$(git branch)}" b => echo $(git branch) b|git branch|
echo ${(f)"$(git branch)"} => echo $(git branch)|git branch|
echo $x[1]$y[2] ${(f)${x:h}} => echo ${x[1]}${y[2]} ${x:0}|
echo ${(f)$(echo ${=x} *(N))} => echo $(echo ${x} *)|echo ${x} *|
echo ${(M)x:#a*} $#y ${(k)m[a]} => echo ${x:0} ${#y} ${m[a]}|
ls é*(N) ${(f)é} => refused
ls é*(N) b*(.om[1,3]) => ls é* b*|
ls *(a|b) => ls *{a,b}|
rm *(N) => rm *|
CASES
rc=0
hook::bps_user_shell_runs 'ls *(N)'
hook::bash_parse_segments_shfmt "ls *(N); echo" collect 1 >/dev/null 2>&1 || rc=$?
hook::bps_user_shell_runs ""
if [[ "$rc" -eq 1 ]]; then ok "only the text the user shell runs is read as zsh"; else fail "zsh scope: rc=$rc"; fi

shfmt_log="$(mktemp)"
# shellcheck disable=SC2329 # false-positive: the library under test calls shfmt by name
shfmt() {
  printf '%s\n' "$*" >>"$shfmt_log"
  command shfmt "$@"
}
quoted="echo '\${(f)x} *(N)' && ls"
hook::bps_user_shell_runs "$quoted"
hook::bash_parse_segments_shfmt "$quoted" collect 1
hook::bps_user_shell_runs ""
seen_runs=$(<"$shfmt_log")
: >"$shfmt_log"
# shellcheck disable=SC2329 # false-positive: the library under test calls jq by name
jq() {
  cat >/dev/null
  return 5
}
hook::bps_user_shell_runs 'echo $x[1]'
hook::bash_parse_segments_shfmt 'echo $x[1]' collect 1
hook::bps_user_shell_runs ""
unset -f shfmt jq
if [[ "$(<"$shfmt_log")" != *zsh* ]]; then ok "a jq failure on bash text starts no zsh reading"; else fail "shfmt runs after a jq failure: $(<"$shfmt_log")"; fi
if [[ "$seen_runs" == "-ln bash --to-json" ]]; then ok "a command that parses as bash runs shfmt once"; else fail "shfmt runs for a bash command: $seen_runs"; fi
rm -f "$shfmt_log"

if command -v timeout >/dev/null 2>&1; then
  stub_dir=""
  trap 'rm -rf "${stub_dir:-}"' EXIT
  in_child() {
    local prog=$1
    shift
    env "$@" "$BASH" -c 'source "$1"; collect() { :; }; HOOK_BPS_TIMEOUT=1; eval "$2"' _ "$LIB_DIR/hook-bash-parse.sh" "$prog"
  }
  wrap_tool() {
    printf '#!%s\nexec %q "$@"\n' "$BASH" "$(command -v "$1")" >"$2/$1"
    chmod +x "$2/$1"
  }
  run_stubbed() {
    local prog=$1
    shift
    stub_dir="$(mktemp -d)" || exit 2
    printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' 'case " $* " in' "$@" 'esac' >"$stub_dir/shfmt"
    chmod +x "$stub_dir/shfmt"
    rc=0
    started=$SECONDS
    started_us=${EPOCHREALTIME:-}
    out=$(in_child "$prog" PATH="$stub_dir:$PATH" 2>&1) || rc=$?
    rm -rf "$stub_dir"
  }
  parse_prog="hook::bash_parse_segments 'echo x' collect"
  run_stubbed "$parse_prog" '  *" zsh "*) exec sleep 20 ;;' '  *) echo "<standard input>:1:1: not bash" >&2; exit 1 ;;'
  if [[ "$rc" -eq 2 && $((SECONDS - started)) -lt 8 ]]; then
    ok "the zsh probe after a bash parse error is bounded by HOOK_BPS_TIMEOUT"
  else
    fail "zsh probe bound: rc=$rc after $((SECONDS - started)) s out=$out"
  fi
  run_stubbed "$parse_prog" '  *" --to-json "*) exit 1 ;;' '  *) exec sleep 20 ;;'
  if [[ "$rc" -eq 2 && $((SECONDS - started)) -lt 8 && "$out" == *"bash re-read ran past 1 s"* ]]; then
    ok "the bash re-read after a failed parse is bounded by HOOK_BPS_TIMEOUT and says so"
  else
    fail "bash re-read bound: rc=$rc after $((SECONDS - started)) s out=$out"
  fi
  if [[ -n "${EPOCHREALTIME:-}" ]]; then
    ms_since() { echo $(((10#${EPOCHREALTIME//[!0-9]/} - 10#${1//[!0-9]/}) / 1000)); }
    run_stubbed "HOOK_BPS_TIMEOUT=4; $parse_prog" '  *" --to-json "*) sleep 0.5; exit 1 ;;' '  *" zsh "*) exec sleep 20 ;;' '  *) sleep 2.5; echo "<standard input>:1:1: not bash" >&2; exit 1 ;;'
    elapsed=$(ms_since "$started_us")
    if [[ "$rc" -eq 2 && "$elapsed" -lt 5500 ]]; then
      ok "the parse, the bash re-read and the zsh probe share one HOOK_BPS_TIMEOUT"
    else
      fail "shared bound over three reads: rc=$rc after $elapsed ms (bound 4000) out=$out"
    fi
    run_stubbed "HOOK_BPS_TIMEOUT=4; $parse_prog" '  *" --to-json "*) sleep 2.5; exit 1 ;;' '  *) exec sleep 20 ;;'
    elapsed=$(ms_since "$started_us")
    if [[ "$rc" -eq 2 && "$elapsed" -lt 5500 && "$out" == *"bash re-read ran past 4 s, the bound it shares with the parse"* ]]; then
      ok "the bash re-read gets only the time the parse left of HOOK_BPS_TIMEOUT"
    else
      fail "shared bound over the re-read: rc=$rc after $elapsed ms (bound 4000) out=$out"
    fi
    zsh_prog="HOOK_BPS_TIMEOUT=3; hook::bps_user_shell_runs 'echo x'; $parse_prog"
    run_stubbed "$zsh_prog" '  *" bash --to-json "*) sleep 1.5; exit 1 ;;' '  *) exec sleep 20 ;;'
    elapsed=$(ms_since "$started_us")
    if [[ "$rc" -eq 2 && "$elapsed" -lt 4500 && "$out" == *"leaving no time to read why"* ]]; then
      ok "the zsh parse gets only the time the bash parse left"
    else
      fail "shared bound over the zsh parse: rc=$rc after $elapsed ms (bound 3000) out=$out"
    fi
  fi
  stub_dir="$(mktemp -d)" || exit 2
  mkdir -p "$stub_dir/home/.local/bin" "$stub_dir/bin"
  printf '%s\n' "#!$BASH" 'cat >/dev/null' 'echo "<standard input>:1:1: not bash" >&2' 'exit 1' >"$stub_dir/home/.local/bin/shfmt"
  chmod +x "$stub_dir/home/.local/bin/shfmt"
  for tool in cat jq timeout; do wrap_tool "$tool" "$stub_dir/bin"; done
  rc=0
  out=$(in_child "$parse_prog" PATH="$stub_dir/bin" HOME="$stub_dir/home" 2>&1) || rc=$?
  rm -rf "$stub_dir"
  if [[ "$rc" -eq 2 && "$out" == *"shfmt rejects it as bash: <standard input>:1:1: not bash"* && "$out" != *"failed to"* ]]; then
    ok "a shfmt found only in ~/.local/bin still runs under the timeout for the re-read"
  else
    fail "local-bin shfmt re-read: rc=$rc out=$out"
  fi
  stub_dir="$(mktemp -d)" || exit 2
  cp "$LIB_DIR/hook-bash-parse.sh" "$stub_dir/"
  rc=0
  out=$(LIB_DIR=$stub_dir in_child "$parse_prog" 2>&1) || rc=$?
  rm -rf "$stub_dir"
  if [[ "$rc" -eq 2 && "$out" == *"hook-bash-parse.jq is missing beside"* ]]; then
    ok "a reader without its hook-bash-parse.jq blocks"
  else
    fail "reader without hook-bash-parse.jq: rc=$rc out=$out"
  fi
  stub_dir="$(mktemp -d)" || exit 2
  mkdir -p "$stub_dir/home/.local/bin" "$stub_dir/bin"
  wrap_tool shfmt "$stub_dir/home/.local/bin"
  for tool in cat jq timeout; do wrap_tool "$tool" "$stub_dir/bin"; done
  bind_prog='hook::bash_binding "\$n" "for n in 42; do gh pr merge \$n; done" && printf "%s %s" "$HOOK_BIND_KIND" "${HOOK_BIND_VALUES[*]}"'
  out=$(in_child "$bind_prog" PATH="$stub_dir/bin" HOME="$stub_dir/home")
  rm -rf "$stub_dir"
  if [[ "$out" == "for 42" ]]; then ok "bash_binding runs a shfmt found only in ~/.local/bin under the timeout"; else fail "local-bin bash_binding: $out"; fi
fi

bind() {
  if hook::bash_binding "$1" "$2"; then printf '%s %s' "$HOOK_BIND_KIND" "${HOOK_BIND_VALUES[*]}"; else printf none; fi
}
check_bind() {
  local got mk="mk""temp"
  got=$(bind "$2" "${3//MKT/$mk}")
  if [[ "$got" == "${4//MKT/$mk}" ]]; then ok "binding: $1"; else fail "binding: $1: want '$4', got '$got'"; fi
}
check_bind "literal for-list" '$n' 'for n in 21813 21814; do gh pr view $n; done' "for 21813 21814"
check_bind "quoted use of a for-list" '$n' 'for n in a b; do echo "$n"; done' "for a b"
check_bind "a name that is also a gh subcommand word" '$pr' 'for pr in 1 2; do gh pr merge "$pr" -R o/r; done' "for 1 2"
check_bind "the name as a later gh argument" '$pr' 'for pr in 1 2; do gh pr merge "$pr" -R o/r pr; done' "for 1 2"
check_bind "the name as another command's word" '$pr' 'for pr in 1 2; do echo pr; gh pr view "$pr"; done' "for 1 2"
check_bind "MKT -d" '$D' 'D=$(MKT -d); rm -rf -- "$D"' "MKT ${TMPDIR:-/tmp}/tmp.XXXXXXXXXX"
check_bind "MKT -d -t TEMPLATE through :?" '${D:?}' 'D=$(MKT -d -t p.XXXXXX) && rm -rf -- "${D:?}"' "MKT ${TMPDIR:-/tmp}/p.XXXXXX"
check_bind "a body that reads into the name" '$n' 'for n in 1 2; do read -r n; done' none
check_bind "a second assignment" '$D' 'D=$(MKT -d); D=/; rm -rf "$D"' "literal /"
check_bind "a use before the binding" '$D' 'rm -rf "$D"; D=$(MKT -d)' none
check_bind "a binding only one branch runs" '$D' 'x && D=$(MKT -d); rm -rf "$D"' none
check_bind "a binding in a subshell" '$D' '(D=$(MKT -d)); rm -rf "$D"' none
check_bind "a binding in the background" '$D' 'D=$(MKT -d) & rm -rf "$D"' none
check_bind "a piped loop used after it" '$n' 'for n in 1; do :; done | cat; echo $n' none
check_bind "a quoted or glob item" '$d' 'for d in "*"; do rm -rf $d; done' none
check_bind "a brace item" '$d' 'for d in {a,b}; do rm -rf $d; done' none
check_bind "MKT -u" '$D' 'D=$(MKT -d -u); rm -rf "$D"' none
check_bind "MKT -p" '$D' 'D=$(MKT -d -p /); rm -rf "$D"' "MKT /tmp.XXXXXXXXXX" # portability-ok: payload text fed to the guard, never run
check_bind "a PATH change" '$D' 'PATH=/x:$PATH; D=$(MKT -d); rm -rf "$D"' "MKT ${TMPDIR:-/tmp}/tmp.XXXXXXXXXX"
check_bind "a function" '$D' 'MKT() { echo /; }; D=$(MKT -d); rm -rf "$D"' none
check_bind "eval" '$n' 'eval "$x"; for n in a; do echo $n; done' "for a"
check_bind "a trap" '$n' 'trap "n=/" DEBUG; for n in a; do echo $n; done' none
check_bind "an IFS change" '$n' 'IFS=1; for n in 212; do echo $n; done' none
check_bind "printf -v" '$n' 'printf -v n x; for n in a; do echo $n; done' "for a"
check_bind "a command word from a variable" '$n' '$c n=/; for n in a; do echo $n; done' "for a"
check_bind "\${NAME:=...}" '$D' 'D=$(MKT -d); : ${D:=/}; rm -rf "$D"' none
check_bind "RANDOM, which bash reseeds" '$RANDOM' 'for RANDOM in 42; do gh pr merge $RANDOM; done' none
check_bind "PWD, which cd changes" '$PWD' 'PWD=$(MKT -d); cd ~; rm -rf -- "$PWD"' none
check_bind "a test operand assigning the name" '$n' 'for n in 1; do [[ 1 -eq n=2 ]]; echo $n; done' none
check_bind "an array subscript assigning the name" '$n' 'for n in 1; do a[n=2]=1; echo $n; done' none
check_bind "a slice offset assigning the name" '$n' 'for n in 1; do : ${x:n=0}; echo $n; done' none
check_bind "printf with an escaped -v" '$n' 'for n in 1; do printf \-v n %s 2; echo $n; done' none
check_bind "printf with a quoted -v" '$n' 'for n in 1; do printf "-v" n %s 2; echo $n; done' none
check_bind "exec with a named descriptor" '$n' 'for n in 1; do exec {n}>/dev/null; echo $n; done' none
check_bind "a here-doc expanding the name" '$n' $'bash <<EOF; for n in 42; do :; done\ngh pr merge $n\nEOF' none
bind_tmp="MKT ${TMPDIR:-/tmp}/tmp.XXXXXXXXXX"
while IFS='~' read -r bind_want bind_name bind_cmd; do
  [[ -n "$bind_cmd" ]] || continue
  [[ "$bind_want" == tmp ]] && bind_want="$bind_tmp"
  bind_want="${bind_want/TMP\//"${TMPDIR:-/tmp}/"}"
  printf -v bind_cmd '%b' "$bind_cmd"
  check_bind "$bind_name" '$D' "$bind_cmd" "$bind_want"
done <<'EOF'
tmp~a quoted here-doc for cat after MKT~D=$(MKT -d)\ncat > $D/a.py <<'E'\nprint(1)\nE\nrm -r $D
tmp~a quoted here-doc for python3 before MKT~python3 - <<'E'\nprint(1)\nE\nD=$(MKT -d)\nrm -r $D
tmp~a double-quoted here-doc delimiter~D=$(MKT -d)\ncat > $D/a <<"E"\nx\nE\nrm -r $D
tmp~a backslashed here-doc delimiter~D=$(MKT -d)\ncat > $D/a <<\\E\nx\nE\nrm -r $D
tmp~a quoted here-doc naming the name as data~D=$(MKT -d)\ncat > $D/a.py <<'E'\nD = 1\nE\nrm -r $D
tmp~a quoted here-doc behind timeout~D=$(MKT -d)\ntimeout 60 python3 - <<'E'\nprint(1)\nE\nrm -r $D
tmp~a quoted here-doc for git commit~D=$(MKT -d)\ngit commit -F - <<'E'\nfix\nE\nrm -r $D
tmp~a quoted here-doc piped into sort~D=$(MKT -d)\ncat <<'E' | sort > $D/a\nx\nE\nrm -r $D
tmp~two quoted here-docs~D=$(MKT -d)\ncat > $D/a <<'E'\nx\nE\ntee $D/b <<'F'\ny\nF\nrm -r $D
tmp~an unquoted here-doc~D=$(MKT -d)\ncat > $D/a <<E\nx\nE\nrm -r $D
tmp~an unquoted here-doc beside a quoted one~D=$(MKT -d)\ncat > $D/a <<'E'\nx\nE\ncat > $D/b <<F\ny\nF\nrm -r $D
tmp~a here-doc body with a backtick~D=$(MKT -d)\ncat > $D/a <<'E'\n`x`\nE\nrm -r $D
tmp~a here-doc body with a substitution~D=$(MKT -d)\ncat > $D/a <<'E'\n$(x)\nE\nrm -r $D
tmp~a here-doc for bash~D=$(MKT -d)\nbash <<'E'\ntrue\nE\nrm -r $D
tmp~a here-doc for /bin/sh~D=$(MKT -d)\n/bin/sh <<'E'\ntrue\nE\nrm -r $D
tmp~a here-doc for a quoted shell word~D=$(MKT -d)\n"bash" <<'E'\ntrue\nE\nrm -r $D
tmp~a here-doc for zsh behind timeout~D=$(MKT -d)\ntimeout 60 zsh <<'E'\ntrue\nE\nrm -r $D
tmp~a here-doc for env bash~D=$(MKT -d)\nenv bash <<'E'\ntrue\nE\nrm -r $D
none~a here-doc for eval~D=$(MKT -d)\neval "$(cat <<'E'\nD=/\nE\n)"\nrm -r $D
none~a here-doc for source~D=$(MKT -d)\nsource /dev/stdin <<'E'\nD=/\nE\nrm -r $D
none~a here-doc for a dot~D=$(MKT -d)\n. /dev/stdin <<'E'\nD=/\nE\nrm -r $D
none~a here-doc for read~D=$(MKT -d)\nread D <<'E'\n/\nE\nrm -r $D
none~a here-doc for a while-read loop~D=$(MKT -d)\nwhile read D; do :; done <<'E'\n/\nE\nrm -r $D
tmp~a here-doc for a group~D=$(MKT -d)\n{ sh; } <<'E'\ntrue\nE\nrm -r $D
tmp~a here-doc with no command~D=$(MKT -d)\n> x <<'E'\ntrue\nE\nrm -r $D
tmp~a here-doc piped into bash~D=$(MKT -d)\ncat <<'E' | bash\ntrue\nE\nrm -r $D
tmp~a here-doc piped into sort, then sh~D=$(MKT -d)\ncat <<'E' | sort | sh\ntrue\nE\nrm -r $D
tmp~a here-doc piped with its errors into sh~D=$(MKT -d)\ncat <<'E' |& sh\ntrue\nE\nrm -r $D
tmp~a here-doc in a group piped into sh~D=$(MKT -d)\n{ cat <<'E'\ntrue\nE\n} | sh\nrm -r $D
tmp~a here-doc piped into a group~D=$(MKT -d)\ncat <<'E' | { sh; }\ntrue\nE\nrm -r $D
tmp~a here-doc for an unknown program~D=$(MKT -d)\nmy-tool <<'E'\nx\nE\nrm -r $D
tmp~a here-doc for a git alias~D=$(MKT -d)\ngit -c alias.x=!sh x <<'E'\ntrue\nE\nrm -r $D
literal /~D set again after a here-doc~D=$(MKT -d)\ncat > $D/a <<'E'\nx\nE\nD=/\nrm -r $D
none~D set in a branch before a here-doc~x && D=$(MKT -d)\ncat > a <<'E'\nx\nE\nrm -r $D
none~D set in a subshell before a here-doc~(D=$(MKT -d))\ncat > a <<'E'\nx\nE\nrm -r $D
none~a cd that may skip MKT~cd /some/dir && D=$(MKT -d); rm -r $D
none~a cd that may skip MKT, delete on the next line~cd /some/dir && D=$(MKT -d)\nrm -r $D
none~a cd that may skip MKT, then a list that goes on~cd /some/dir && D=$(MKT -d) || true; rm -r $D
none~a delete that runs when the cd fails~cd /some/dir && D=$(MKT -d) || rm -r $D
none~a delete after an or in the chain~cd /some/dir && D=$(MKT -d) && x || y && rm -r $D
none~a second delete after the chain~cd /some/dir && D=$(MKT -d) && rm -r $D; rm -r $D
none~a group a failed cd skips~cd /some/dir && { D=$(MKT -d); }; rm -r $D
none~a group whose cd may skip MKT~{ cd /some/dir && D=$(MKT -d); }; rm -r $D
none~a group whose cd may skip MKT, in a chain~{ cd /some/dir && D=$(MKT -d); x; } && rm -r $D
none~a group a failed redirect skips~{ D=$(MKT -d); } > /some/dir/x; rm -r $D
none~an outer group a failed redirect skips~{ { D=$(MKT -d); }; } < /some/x; rm -r $D
none~MKT in an if~if x; then D=$(MKT -d); fi; rm -r $D
none~MKT in a while loop~while x; do D=$(MKT -d); done; rm -r $D
none~MKT in an until loop~until x; do D=$(MKT -d); done; rm -r $D
none~MKT in a for loop that may have no round~for i in $x; do D=$(MKT -d); done; rm -r $D
none~MKT in a case~case $x in a) D=$(MKT -d);; esac; rm -r $D
none~MKT in a pipeline~x | D=$(MKT -d); rm -r $D
none~MKT first in a pipeline~D=$(MKT -d) | x; rm -r $D
none~MKT in a function~f() { D=$(MKT -d); }; rm -r $D
none~MKT after an or~x || D=$(MKT -d); rm -r $D
none~a chain in the background~cd /some/dir && D=$(MKT -d) & rm -r $D
none~a group in the background~{ D=$(MKT -d); } & rm -r $D
none~MKT in a coproc~coproc D=$(MKT -d); rm -r $D
tmp~a chain up to the delete~cd /some/dir && D=$(MKT -d) && rm -r $D
tmp~a chain with other steps~cd /some/dir && D=$(MKT -d) && x "$D" && rm -r $D
tmp~a chain on several lines~cd /some/dir &&\n  D=$(MKT -d) &&\n  rm -r $D
tmp~a chain that ends in a group~cd /some/dir && D=$(MKT -d) && { x || rm -r $D; }
tmp~a group in the chain~cd /some/dir && { D=$(MKT -d); x; } && rm -r $D
tmp~a cd that ends the command when it fails~cd /some/dir || exit; D=$(MKT -d); rm -r $D
tmp~a cd on its own~cd /some/dir; D=$(MKT -d); rm -r $D
tmp~MKT negated~! D=$(MKT -d); rm -r $D
tmp~MKT before an or~D=$(MKT -d) || x; rm -r $D
tmp~MKT in a plain group~{ D=$(MKT -d); }; rm -r $D
tmp~a cd after MKT~D=$(MKT -d); cd /some/dir; rm -r $D
tmp~a cd into the MKT folder~D=$(MKT -d); cd "$D"; cd /; rm -r $D
tmp~a cd and a quoted here-doc~cd /some/dir\nD=$(MKT -d)\ncat > $D/a <<'E'\nx\nE\nrm -r $D
MKT build.XXXXXX~a relative template without a cd~D=$(MKT -d build.XXXXXX); rm -r $D
MKT build.XXXXXX~a relative template, then a cd~D=$(MKT -d build.XXXXXX); cd /some/dir; rm -r $D
MKT build.XXXXXX~a cd, then a relative template~cd /some/dir; D=$(MKT -d build.XXXXXX); rm -r $D
MKT TMP/p.XXXXXX~a -t template and a cd~D=$(MKT -d -t p.XXXXXX); cd /some/dir; rm -r $D
tmp~a pushd~D=$(MKT -d); pushd /some/dir; rm -r $D
none~a binding only a failed cd runs~cd /some/dir || D=$(MKT -d); rm -r $D
none~a delete after a semicolon on the line that opens a here-doc~cd /some/dir && D=$(MKT -d) && cat > x <<'E'; rm -r $D\nb\nE
none~a delete after an or on the line that opens a here-doc~cd /some/dir && D=$(MKT -d) && cat > x <<'E' || rm -r $D\nb\nE
none~a delete after a piped here-doc~cd /some/dir && D=$(MKT -d) && cat <<'E' | tee x; rm -r $D\nb\nE
tmp~a delete chained on the line that opens a here-doc~cd /some/dir && D=$(MKT -d) && cat > x <<'E' && rm -r $D\nb\nE
none~a binding a cd in a longer list may skip~cd /some/dir && x && D=$(MKT -d); rm -r $D
tmp~a cd through command~D=$(MKT -d); command cd /some/dir; rm -r $D
EOF
check_bind "a here-doc beside a for-list" '$n' $'cat <<\'E\'\nx\nE\nfor n in 1 2; do echo "$n"; done' "for 1 2"
check_bind "a cd beside a for-list" '$n' 'cd /x; for n in 1 2; do echo "$n"; done' "for 1 2"
bind_mk="mk""temp"
got=$(TMPDIR=rel bind '$D' "cd /x; D=\$($bind_mk -d); rm -r \$D")
if [[ "$got" == none ]]; then ok "binding: a cd with a relative TMPDIR"; else fail "binding: a cd with a relative TMPDIR: $got"; fi
check_bind "a use before the name is set" '$S/x' 'ls $S/x; S=/a; ls $S/x' none
if ! hook::bash_binding '$S/x' 'ls $S/x; S=/a; ls $S/x' && [[ "$HOOK_BIND_KIND" == unset ]]; then
  ok "binding: a use before the name is set is reported as unset"
else
  fail "binding: a use before the name is set is reported as unset: $HOOK_BIND_KIND"
fi
if ! hook::bash_binding '$D/../x' 'TMPDIR=/a; D=$('"$bind_mk"' -d); rm -r "$D/../x"' && [[ "$HOOK_BIND_KIND ${HOOK_BIND_VALUES[*]}" == "risky /a/tmp.XXXXXXXXXX/../x" ]]; then
  ok "binding: a path that is dangerous only when the folder is not made is reported as risky"
else
  fail "binding: a path that is dangerous only when the folder is not made is reported as risky: $HOOK_BIND_KIND ${HOOK_BIND_VALUES[*]}"
fi
check_bind "a local name keeps the outer value among the answers" '$S' 'S=/a; f() { local S=/b; }; f; ls $S' "literal /b /a"
check_bind "a return outside a function" '$S' 'S=/a; return; ls $S' "literal /a"

jq_arg_over=""
for jq_var in HOOK_BPS_JQ HOOK_BPS_REWRITE_JQ HOOK_BPS_BOTH_JQ HOOK_BPS_ZSH_BOTH_JQ; do
  jq_val=${!jq_var-}
  jq_esc=${jq_val//\"/\\\"}
  if ((${#jq_esc} >= 24000)); then jq_arg_over+="$jq_var=${#jq_esc} "; fi
done
if [[ -z "$jq_arg_over" ]]; then
  ok "every inline jq program stays well below Windows's 32767-char command-line limit"
else
  fail "inline jq program too long for Windows CreateProcess: $jq_arg_over"
fi
check_bind "a value given only to one function call" '$S' 'S=/a; f() { ls $S; }; S=/b f' "literal /b"
check_bind "the outer value after such a call" '$S' 'S=/a; f() { :; }; S=/b f; ls $S' "literal /b /a"
check_bind "a function defined again in a subshell" '$S' 'S=/a; f() { S=/b; }; (f() { :; }); f; ls $S' none
check_bind "a function defined only in a subshell" '$S' 'S=/a; (f() { S=/b; }); f; ls $S' "literal /a"
check_bind "a function defined in one branch" '$S' 'S=/a; if x; then f() { S=/b; }; fi; f; ls $S' "literal /a /b"
check_bind "a function that unset -f removes" '$S' 'S=/a; f() { S=/b; }; unset -f f; f; ls $S' none
check_bind "a function that command skips" '$S' 'S=/a; f() { S=/b; }; command f; ls $S' none
check_bind "a loop over a readonly name" '$S' 'readonly S=/a; for S in /b; do :; done; ls $S' none
check_bind "local outside a function" '$S' 'S=/a; local S=/b; ls $S' "literal /a /b"
check_bind "a copy of a MKT name that may be empty" '$E' 'D=$(MKT -d); E=$D/etc; ls $E' none
check_bind "a copy of such a name with a slash" '$E' 'D=$(MKT -d); E="$D/"; ls $E' none
check_bind "a copy below a folder no system has" '$E' 'D=$(MKT -d); E=$D/abc; ls $E' "literal ${TMPDIR:-/tmp}/tmp.XXXXXXXXXX/abc"
check_bind "an argument from a name that may be empty" '$1' 'f() { ls $1; }; D=$(MKT -d); f $D/etc' none
check_bind "a loop item from a name that may be empty" '$x' 'D=$(MKT -d); for x in $D/etc; do ls $x; done' none
check_bind "a MKT that is not the last substitution" '$D/etc' 'D=$(MKT -d) E=$(date) && ls $D/etc' none
check_bind "a copy that succeeds after a failed MKT" '$E/etc' 'D=$(MKT -d); E=$D && ls $E/etc' none
check_bind "a MKT whose success is checked" '$D/etc' 'D=$(MKT -d) && ls $D/etc' "literal ${TMPDIR:-/tmp}/tmp.XXXXXXXXXX/etc"
check_bind "\${NAME:?} on a copy" '${E:?}' 'D=$(MKT -d); E=$D/; ls ${E:?}' none
check_bind "\${NAME?} on an empty name" '${D?}/etc' 'D=$(MKT -d); ls ${D?}/etc' none
check_bind "a function that eval runs again" '$S' 'f() { ls $S; }; S=/a; f; S=/; eval f' none
check_bind "a function that a trap runs" '$S' 'f() { ls $S; }; S=/a; f; trap f EXIT; S=/' none
check_bind "a function with a body per branch" '$S' 'S=/a; if x; then f() { S=/; }; else f() { S=/b; }; fi; f; ls $S' none
check_bind "a loop item built from a number only the shell knows" '$n' 'for n in 1$UID; do ls $n; done' "number 1$UID"
check_bind "such a number passed to a function" '$n' 'f() { for n in $1; do ls $n; done; }; f 1$UID' "number 1$UID"
check_bind "a command that set stores" '$S' 'S=/a; set -- read S; "$@"; ls $S' none
check_bind "a program held in a name beside a function" '$S' 'S=/a; f() { :; }; f; $PY a.py; ls $S' "literal /a"
check_bind "exec -a before a builtin" '$S' 'S=/a; exec -a x eval "$c"; ls $S' none
check_bind "a word a function never uses, below the call limit" '$S' 'f() { f; }; f; S=/a; ls $S' "literal /a"
check_bind "both values of an if" '$S' 'S=/a; if x; then S=/b; fi; ls $S' "literal /b /a"
check_bind "a word that is not the whole name" '$D/x' 'D=$(MKT -d); rm -rf "$D/x"' "literal ${TMPDIR:-/tmp}/tmp.XXXXXXXXXX/x"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
