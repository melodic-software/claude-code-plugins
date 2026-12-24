#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hook-path.sh
source "$LIB_DIR/hook-path.sh"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
WORK="$(cd -P "$WORK" && pwd)"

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

np="" dn="" dn_plain="" phys="" real_phys="" cached="" rel="" rel_out="" hit=""
hook::normalize_path_to np 'a\x\c'
if [[ "$np" == "a/x/c" ]]; then ok "normalize_path_to converts backslashes"; else fail "normalize_path_to: $np"; fi

hook::dirname_to dn "/a/b/c.sh"
hook::dirname_to dn_plain "plain.sh"
if [[ "$dn" == "/a/b" && "$dn_plain" == "." ]]; then ok "dirname_to handles rooted and bare names"; else fail "dirname_to: $dn / $dn_plain"; fi

mkdir -p "$WORK/real/sub"
MSYS=winsymlinks:nativestrict ln -s "$WORK/real" "$WORK/link"
hook::physical_path_to phys "$WORK/link/sub"
hook::physical_path_to real_phys "$WORK/real/sub"
if [[ "$phys" == "$real_phys" && "$HOOK_PHYSICAL_PATH_UNRESOLVED" -eq 0 ]]; then
  ok "physical_path_to resolves symlinked directory"
else
  fail "physical_path_to: got '$phys', want '$real_phys'"
fi

hook::_physical_prime "$WORK/real" "$WORK/real/sub"
hook::_physical_cached_to cached "$WORK/real/sub"
if [[ "$cached" == "$real_phys" ]]; then ok "_physical_prime and _physical_cached_to return physical path"; else fail "_physical_cached_to: $cached"; fi

hook::repo_relative_path_to rel "$WORK/real/sub/file.sh" "$WORK/real/"
if [[ "$rel" == "sub/file.sh" && "$HOOK_REPO_RELATIVE_DEGRADED" -eq 0 ]]; then
  ok "repo_relative_path_to strips trailing slash root"
else
  fail "repo_relative_path_to: rel=$rel degraded=$HOOK_REPO_RELATIVE_DEGRADED"
fi

hook::repo_relative_path_to rel_out "/outside/dir/file.sh" "$WORK/real"
if [[ "$rel_out" == "file.sh" && "$HOOK_REPO_RELATIVE_DEGRADED" -eq 1 ]]; then
  ok "repo_relative_path_to degrades outside root"
else
  fail "repo_relative_path_to outside: rel=$rel_out degraded=$HOOK_REPO_RELATIVE_DEGRADED"
fi

if hook::path_matches "/a/b/foo.sh" "*.py" "*.sh" && ! hook::path_matches "/a/b/foo.txt" "*.py" "*.sh"; then
  ok "path_matches matches glob list"
else
  fail "path_matches failed"
fi

mkdir -p "$WORK/walk/a/b"
has_walk_a() { [[ "$1" == "$WORK/walk/a" ]]; }
hook::walk_up_to hit "$WORK/walk/a/b" "$WORK/walk" has_walk_a
if [[ "$hit" == "$WORK/walk/a" ]]; then ok "walk_up_to stops at predicate match"; else fail "walk_up_to: $hit"; fi

norm_as() { (
  OSTYPE="$1"
  local __norm=""
  hook::normalize_path_to __norm "$2"
  printf '%s' "$__norm"
); }
assert_norm() {
  local got
  got="$(norm_as "$1" "$2")"
  if [[ "$got" == "$3" ]]; then
    ok "normalize_path[$1]: $4"
  else
    fail "normalize_path[$1]: $4 — expected '$3', got '$got'"
  fi
}
assert_norm msys "/c/Repo" "C:/repo" "msys folds /c/Repo -> C:/repo"
assert_norm msys "C:/Repo" "C:/repo" "msys folds C:/Repo -> C:/repo"
assert_norm msys "/c/Repo/Sub" "C:/repo/sub" "msys folds nested path"
assert_norm msys 'C:\Repo\x' "C:/repo/x" "msys: backslashes -> slashes then fold"
assert_norm cygwin "/c/Repo" "C:/repo" "cygwin folds like msys"
assert_norm linux-gnu "/c/Repo" "/c/Repo" "linux leaves /c/Repo unchanged"
assert_norm linux-gnu "/c/repo" "/c/repo" "linux leaves /c/repo unchanged"
assert_norm linux-gnu "/opt/App/Sub" "/opt/App/Sub" "linux leaves normal path unchanged"
assert_norm linux-gnu 'a\b' "a/b" "linux still converts backslashes" # portability-ok: literal backslash in a path fixture, not a GNU grep \b word boundary
if [[ "$(norm_as linux-gnu /c/Repo)" != "$(norm_as linux-gnu /c/repo)" ]]; then
  ok "normalize_path[linux-gnu]: /c/Repo and /c/repo stay distinct"
else
  fail "normalize_path[linux-gnu]: /c/Repo and /c/repo collapsed"
fi

if (
  # shellcheck disable=SC2030 # false-positive: the change is meant to stay in the subshell
  export TMPDIR=/ TMP=/ TEMP=/
  hook::under_temp_root "$HOME/anywhere/at-all.py"
); then
  ok "under_temp_root: root temp candidate contains every path"
else
  fail "under_temp_root: root temp candidate discarded"
fi

utr_stub() (
  # shellcheck disable=SC2030 # false-positive: the change is meant to stay in the subshell
  OSTYPE="$1"
  _utr_cand="$2"
  hook::_temp_root_candidates() { _HOOK_TEMP_CANDS=("$_utr_cand"); }
  hook::_physical_cached_to() { printf -v "$1" '%s' "$2"; }
  hook::under_temp_root "$3"
)
UTR_CAND="C:/Work/X/AppData/Local/Temp"
for utr_t in /c/work/x/appdata/local/temp/f C:/work/x/appdata/local/temp/f \
  /C/Work/X/AppData/Local/Temp/ /c/work/x/appdata/local/temp; do
  if utr_stub msys "$UTR_CAND" "$utr_t"; then
    ok "under_temp_root: drive target '$utr_t' matches its temp candidate"
  else
    fail "under_temp_root: drive target '$utr_t' missed its temp candidate"
  fi
done
for utr_t in /c/work/x/appdata/local/tempevil/f C:/Work/x/AppData/Local/TempEvil/f \
  '/c/work/x~1/appdata/local/temp/f' //server/share/work/x/appdata/local/temp/f \
  /d/work/x/appdata/local/temp/f /c/work/x/appdata/local; do
  if utr_stub msys "$UTR_CAND" "$utr_t"; then
    fail "under_temp_root: '$utr_t' wrongly matched the temp candidate"
  else
    ok "under_temp_root: '$utr_t' is not under the temp candidate"
  fi
done
if utr_stub msys C:/tmp /c/tmpx; then
  fail "under_temp_root: /c/tmpx wrongly matched a C:/tmp candidate"
else
  ok "under_temp_root: /c/tmpx is not under a C:/tmp candidate"
fi
if utr_stub msys C:/tmp /c/tmp/x; then
  ok "under_temp_root: /c/tmp/x matches a C:/tmp candidate"
else
  fail "under_temp_root: /c/tmp/x missed a C:/tmp candidate"
fi
if utr_stub msys C:/ /c/anything/f; then
  ok "under_temp_root: drive-root candidate contains a path on its drive"
else
  fail "under_temp_root: drive-root candidate missed a path on its drive"
fi
if utr_stub msys C:/ /d/anything; then
  fail "under_temp_root: drive-root candidate matched another drive"
else
  ok "under_temp_root: drive-root candidate does not contain another drive"
fi
if utr_stub linux-gnu /tmp '/tmp\x'; then
  fail "under_temp_root: POSIX target '/tmp\\x' folded into the /tmp candidate"
else
  ok "under_temp_root: POSIX target '/tmp\\x' is not folded under /tmp"
fi
if utr_stub linux-gnu /tmp /tmp/x; then
  ok "under_temp_root: POSIX target /tmp/x matches the /tmp candidate"
else
  fail "under_temp_root: POSIX target /tmp/x missed the /tmp candidate"
fi

# shellcheck disable=SC2031 # false-positive: the change is meant to stay in the subshell
if [[ "${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin* || "${OSTYPE:-}" == win32 ]] &&
  command -v cygpath >/dev/null 2>&1 && [[ -d "${TEMP:-}" ]]; then
  utr_temp="$TEMP"
  [[ "$utr_temp" == [A-Za-z]:* ]] || utr_temp=$(cygpath -m "$utr_temp")
  utr_long=$(cygpath -l -m "$utr_temp")
  utr_u=$(cygpath -u "$utr_long")
  utr_u="${utr_u,,}/probe/f"
  if (
    # shellcheck disable=SC2030 # false-positive: the change is meant to stay in the subshell
    export TMPDIR="" TMP="$utr_temp" TEMP="$utr_temp"
    hook::under_temp_root "$utr_u"
  ); then
    ok "under_temp_root: real-host '$utr_u' matches the host temp root"
  else
    fail "under_temp_root: real-host '$utr_u' missed the host temp root (TEMP=$TEMP, as $utr_temp)"
  fi
fi

TW_DIR="$(cd "$LIB_DIR/.." && pwd -P)/.work/hu-tempwin-$$"
case "$TW_DIR" in
  /tmp/* | /var/tmp/*)
    echo "SKIP: temp_root_candidates cygpath drive spellings (checkout sits under temp at $TW_DIR)"
    ;;
  *)
    mkdir -p "$TW_DIR/bin" "$TW_DIR/posix" "$TW_DIR/long" "$TW_DIR/short~1" "$TW_DIR/mixed"
    {
      printf '#!%s\n' "$BASH"
      cat <<'TWEOF'
printf '%s\n' "$*" >>"$TW_LOG"
[[ -z "${TW_FAIL:-}" ]] || exit 1
long=0
for a in "$@"; do
  case "$a" in
  -l) long=1 ;;
  -m | --) ;;
  *)
    if ((long)); then
      [[ "$a" == "$TW_SHORT" ]] && a=$TW_LONG
    else
      [[ "$a" == "$TW_FROM" ]] && a=$TW_TO
    fi
    printf '%s\n' "$a"
    ;;
  esac
done
TWEOF
    } >"$TW_DIR/bin/cygpath"
    chmod +x "$TW_DIR/bin/cygpath"
    TW_POSIX="$TW_DIR/posix|/tmp"
    [[ -d /var/tmp ]] && TW_POSIX="$TW_POSIX|/var/tmp"
    tw_run() {
      local ostype="$1"
      shift
      : >"$TW_DIR/log"
      # shellcheck disable=SC2016
      env TMPDIR="$TW_DIR/posix" TMP="" TEMP="" TW_LOG="$TW_DIR/log" \
        TW_SHORT="$TW_DIR/short~1" TW_LONG="$TW_DIR/long" "$@" \
        PATH="$TW_DIR/bin:$PATH" "$BASH" -c '
        OSTYPE="$1"
        source "$2"
        hook::_temp_root_candidates
        (IFS="|"; printf "%s\n" "${_HOOK_TEMP_CANDS[*]}")
        hook::_temp_root_candidates
        (IFS="|"; printf "%s\n" "${_HOOK_TEMP_CANDS[*]}")
        _HOOK_UTR_TARGET_PHYSICAL=0
        if hook::under_temp_root "$3"; then echo in; else echo out; fi
      ' _ "$ostype" "$LIB_DIR/hook-path.sh" "$TW_DIR/long/f"
      local calls=0
      while IFS= read -r _; do calls=$((calls + 1)); done <"$TW_DIR/log"
      printf '%s\n' "$calls"
    }
    tw_case() {
      local label="$1" want="$2" got
      shift 2
      got=$(tw_run "$@")
      got=${got//$'\n'/ }
      if [[ "$got" == "$want" ]]; then
        ok "temp_root_candidates: $label"
      else
        fail "temp_root_candidates: $label: want '$want', got '$got'"
      fi
    }
    TW_83="$TW_POSIX|$TW_DIR/long|$TW_DIR/short~1"
    tw_case "8.3 mixed answer adds long then short, 2 calls then 0" \
      "$TW_83 $TW_83 in 2" msys TW_FROM="$TW_DIR/posix" TW_TO="$TW_DIR/short~1"
    tw_case "cygwin OSTYPE takes the same arm" \
      "$TW_83 $TW_83 in 2" cygwin TW_FROM="$TW_DIR/posix" TW_TO="$TW_DIR/short~1"
    tw_case "mixed answer without ~ adds it with 1 call" \
      "$TW_POSIX|$TW_DIR/mixed $TW_POSIX|$TW_DIR/mixed out 1" msys TW_FROM="$TW_DIR/posix" TW_TO="$TW_DIR/mixed"
    tw_case "a spelling equal to a POSIX candidate is deduped" \
      "$TW_POSIX $TW_POSIX out 1" msys TW_FROM="$TW_DIR/posix" TW_TO=/tmp
    tw_case "a spelling that is not a directory is dropped" \
      "$TW_POSIX $TW_POSIX out 1" msys TW_FROM="$TW_DIR/posix" TW_TO="C:/no/such/dir"
    tw_case "a failing cygpath adds nothing" \
      "$TW_POSIX $TW_POSIX out 3" msys TW_FROM="$TW_DIR/posix" TW_TO="$TW_DIR/long" TW_FAIL=1
    tw_case "a Linux OSTYPE never calls cygpath" \
      "$TW_POSIX $TW_POSIX out 0" linux-gnu TW_FROM="$TW_DIR/posix" TW_TO="$TW_DIR/long"
    : >"$TW_DIR/log"
    # shellcheck disable=SC2016
    tw_nodrive=$(env TMPDIR="$TW_DIR/posix" TMP="" TEMP="" TW_LOG="$TW_DIR/log" TW_FROM="$TW_DIR/posix" TW_TO="$TW_DIR/long" \
      PATH="$TW_DIR/bin:$PATH" "$BASH" -c '
      OSTYPE=msys
      source "$1"
      hook::_temp_root_candidates --no-drive
      (IFS="|"; printf "%s" "${_HOOK_TEMP_CANDS[*]}")
    ' _ "$LIB_DIR/hook-path.sh")
    if [[ "$tw_nodrive" == "$TW_POSIX" && ! -s "$TW_DIR/log" ]]; then
      ok "temp_root_candidates: --no-drive adds no spelling and calls no cygpath"
    else
      fail "temp_root_candidates: --no-drive: want '$TW_POSIX' and no call, got '$tw_nodrive'"
    fi
    rm -rf "$TW_DIR"
    ;;
esac

RRP_DIR="$WORK/rrp"
mkdir -p "$RRP_DIR/nocyg" "$RRP_DIR/cyg"
{
  printf '#!%s\n' "$BASH"
  cat <<'CYGEOF'
p=""
for a in "$@"; do p="$a"; done
_lower="abcdefghijklmnopqrstuvwxyz"
_upper="ABCDEFGHIJKLMNOPQRSTUVWXYZ"
case "$p" in
/[A-Za-z]/* | /[A-Za-z])
  d="${p:1:1}"
  rest="${p:2}"
  case "$d" in
  [a-z])
    _pre="${_lower%%"$d"*}"
    d="${_upper:${#_pre}:1}"
    ;;
  *) ;;
  esac
  p="$d:$rest"
  ;;
/tmp/*/src/*)
  p="D:/diverged/${p#/tmp/}"
  ;;
/tmp/*)
  p="C:/users/temp/${p#/tmp/}"
  ;;
*) ;;
esac
printf '%s\n' "$p"
CYGEOF
} >"$RRP_DIR/cyg/cygpath"
chmod +x "$RRP_DIR/cyg/cygpath"

rrp_case() {
  local mode="$1" label="$2" file="$3" root="$4" want="$5" want_deg="$6" probe
  # shellcheck disable=SC2031 # false-positive: the change is meant to stay in the subshell
  local bin="$mode" ostype="$OSTYPE"
  case "$mode" in
    cyg) ostype=msys ;;
    cygposix)
      bin=cyg
      ostype=linux-gnu
      ;;
    *) ;;
  esac
  probe=$(
    # shellcheck disable=SC2016
    PATH="$RRP_DIR/$bin" "$BASH" -c '
      OSTYPE="$4"
      source "$1"
      _out=""
      hook::repo_relative_path_to _out "$2" "$3"
      _rc=$?
      printf "%s\n%s\n%s\n" "$_rc" "$HOOK_REPO_RELATIVE_DEGRADED" "$_out"
    ' _ "$LIB_DIR/hook-path.sh" "$file" "$root" "$ostype"
  )
  local rc flag out
  {
    read -r rc
    read -r flag
    read -r out
  } <<<"$probe"
  if [[ "$out" == "$want" ]] && ((rc == want_deg)) && ((flag == want_deg)); then
    ok "repo_relative_path[$mode]: $label"
  else
    fail "repo_relative_path[$mode] $label: out=$out (want $want) rc=$rc flag=$flag (want $want_deg)"
  fi
}

rrp_case nocyg "strips the repo root" /repo/a/b.md /repo a/b.md 0
rrp_case nocyg "root mismatch redacts to basename" /elsewhere/a/b.md /repo b.md 1
rrp_case nocyg "drive-letter path redacts" 'C:/proj/app/a/b.md' /repo b.md 1
# portability-ok: a literal Windows UNC fixture path
rrp_case nocyg "UNC path redacts on the backslash" '\\srv\share\b.md' /repo b.md 1
rrp_case nocyg "an already-relative path passes through" a/b.md /repo a/b.md 0
rrp_case nocyg "the root as the file redacts" /repo /repo repo 1
rrp_case nocyg "an empty root redacts instead of shaving the slash" /srv/proj/repo/a.txt "" a.txt 1
rrp_case cyg "mount-form file under a drive-letter root strips" /c/repo/a/b.md 'C:/repo' a/b.md 0
rrp_case nocyg "...and the same inputs degrade without cygpath (control)" /c/repo/a/b.md 'C:/repo' b.md 1
rrp_case cyg "both sides already mixed form" 'C:/repo/a/b.md' 'C:/repo' a/b.md 0
rrp_case cyg "a root mismatch still redacts through the cygpath arm" /c/elsewhere/b.md 'C:/repo' b.md 1
rrp_case cyg "an empty root redacts through the cygpath arm" /c/repo/a/b.md "" b.md 1
rrp_case cygposix "a cygpath on PATH is ignored under a Linux OSTYPE" /c/repo/a/b.md 'C:/repo' b.md 1
rrp_case cygposix "...and a POSIX strip still succeeds there" /repo/a/b.md /repo a/b.md 0
rrp_case cyg "a trailing slash on the root still strips" 'C:/repo/src/run.sh' 'C:/repo/' src/run.sh 0
rrp_case cyg "drive-letter case does not matter" 'C:/Repo/src/run.sh' 'c:/repo' src/run.sh 0
rrp_case cyg "cygpath disagreement falls back to the caller's spelling" /tmp/repo/src/run.sh /tmp/repo src/run.sh 0
rrp_case nocyg "a trailing slash on a POSIX root still strips" /repo/src/run.sh /repo/ src/run.sh 0
rrp_case cygposix "a POSIX backslash is a filename character, not a separator" '/repo\outside/secret.txt' /repo secret.txt 1

mkdir -p "$RRP_DIR/repo" "$RRP_DIR/temp"
MSYS=winsymlinks:nativestrict ln -s "$RRP_DIR/repo" "$RRP_DIR/temp/to-repo"
PHYS_PROBE=$(
  # shellcheck disable=SC2016
  PATH="$RRP_DIR/cyg" "$BASH" -c '
    OSTYPE=msys
    source "$1"
    _out=""
    hook::physical_path_to _out "$2"
    printf "%s\n%s\n" "$?" "$HOOK_PHYSICAL_PATH_UNRESOLVED"
  ' _ "$LIB_DIR/hook-path.sh" "$RRP_DIR/temp/to-repo"
)
PHYS_RC="${PHYS_PROBE%%$'\n'*}"
PHYS_FLAG="${PHYS_PROBE#*$'\n'}"
if [[ "$PHYS_RC" == 1 && "$PHYS_FLAG" == 1 ]]; then
  ok "physical_path_to: msys temp symlink with only cygpath stays unresolved"
else
  fail "physical_path_to msys cygpath-only: rc=$PHYS_RC flag=$PHYS_FLAG"
fi

dirname_is() {
  local got=""
  hook::dirname_to got "$1"
  if [[ "$got" == "$2" ]]; then ok "dirname_to: $1 -> $2"; else fail "dirname_to: $1 -> [$got] want [$2]"; fi
}
dirname_is /a/b/c.md /a/b
dirname_is /c.md /
dirname_is c.md .
dirname_is C:/repo/x.md C:/repo
dirname_is /c/x.md /c

WU_WORK="$WORK/wu"
mkdir -p "$WU_WORK/repo/a/b/c"
: >"$WU_WORK/repo/MARK"
: >"$WU_WORK/repo/a/MARK"
: >"$WU_WORK/MARK"
wu_calls=""
wu_mark_here() {
  wu_calls+="$1"$'\n'
  [[ -f "$1/MARK" ]]
}
wu_never() {
  wu_calls+="$1"$'\n'
  return 1
}
wu_stop_at_b() {
  wu_calls+="$1"$'\n'
  [[ "${1##*/}" == "b" ]] && return 2
  [[ -f "$1/MARK" ]]
}
wu_case() {
  local label="$1" start="$2" ceiling="$3" pred="$4" mode="$5" want="$6" want_rc="$7"
  wu_calls=""
  local got=""
  hook::walk_up_to got "$start" "$ceiling" "$pred" "$mode"
  local rc=$?
  if [[ "$got" == "$want" ]] && ((rc == want_rc)); then
    ok "walk_up_to/$label: $got (rc $rc)"
  else
    fail "walk_up_to/$label: got '$got' rc $rc, want '$want' rc $want_rc"
  fi
}
wu_case "first hit" "$WU_WORK/repo/a/b/c" "$WU_WORK/repo" wu_mark_here first "$WU_WORK/repo/a" 0
wu_case "topmost hit" "$WU_WORK/repo/a/b/c" "$WU_WORK/repo" wu_mark_here topmost "$WU_WORK/repo" 0
wu_case "default mode is first" "$WU_WORK/repo/a/b/c" "$WU_WORK/repo" wu_mark_here "" "$WU_WORK/repo/a" 0
wu_case "stops at the ceiling" "$WU_WORK/repo/a/b/c" "$WU_WORK/repo/a/b" wu_mark_here first "" 1
wu_case "predicate rc 2 stops without accepting" "$WU_WORK/repo/a/b/c" "$WU_WORK/repo" wu_stop_at_b first "" 1
wu_case "unresolvable ceiling fails closed" "$WU_WORK/repo/a/b/c" "" wu_mark_here first "" 1
wu_case "empty start fails closed" "" "$WU_WORK/repo" wu_mark_here first "" 1
wu_calls=""
wu_hit=""
hook::walk_up_to wu_hit "$WU_WORK/repo/a/b/c" "$WU_WORK/repo" wu_never first
if [[ "$wu_calls" != *"$WU_WORK"$'\n'* ]] && [[ "$wu_calls" == *"$WU_WORK/repo"$'\n'* ]]; then
  ok "walk_up_to: ceiling visited and parent not"
else
  fail "walk_up_to ceiling bound: ${wu_calls//$'\n'/ }"
fi
wu_calls=""
wu_hit=""
hook::walk_up_to wu_hit "$WU_WORK/repo/a" "" wu_never first
if [[ -z "$wu_calls" ]]; then ok "walk_up_to: unresolvable ceiling walks nowhere"; else fail "walk_up_to: ${wu_calls//$'\n'/ }"; fi
wu_calls=""
# shellcheck disable=SC2034 # false-positive: the sourced library sets and reads it by name
wu_hit=""
hook::walk_up_to wu_hit . "$WU_WORK/repo" wu_never first
if [[ "$wu_calls" == "."$'\n' ]]; then ok "walk_up_to: start of . asks once"; else fail "walk_up_to .: ${wu_calls//$'\n'/ }"; fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
