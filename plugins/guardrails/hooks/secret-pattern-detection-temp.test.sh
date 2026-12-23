#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/hooks.json plugins/guardrails/hooks/secret-pattern-detection.sh

set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=secret-pattern-detection-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/secret-pattern-detection-test-fixtures.sh"
trap 'd1_cleanup; rm -rf "$TEST_TMPDIR"' EXIT

if ((D1_WIN)); then
  D1_TEMP=$(cygpath -l -m "${TEMP:-${TMP:-/tmp}}")
  D1_ROOT="C:/spd-d1-nonrepo-root"
  D1_HOME="C:/spd-d1-home"
else
  D1_TEMP=/tmp
  D1_ROOT="/spd-d1-nonrepo-root"
  D1_HOME="/spd-d1-home"
fi
D1_TARGET="$D1_TEMP/spd-d1-$$/sub/f.txt"

d1_rc() {
  local root="$1" target="$2" rc=0
  shift 2
  if [[ -n "$root" ]]; then
    env "$@" CLAUDE_PROJECT_DIR="$root" bash "$HOOK" <<<"$(write_json "$target" "token = '$GH_PAT'")" >/dev/null 2>&1 || rc=$?
  else
    env "$@" bash "$HOOK" <<<"$(write_json "$target" "token = '$GH_PAT'")" >/dev/null 2>&1 || rc=$?
  fi
  printf '%s' "$rc"
}

assert_exit "D1 non-temp non-git root, temp target → exit 0" 0 "$(d1_rc "$D1_ROOT" "$D1_TARGET")"
assert_exit "D1 root is HOME, temp target → exit 0" 0 \
  "$(d1_rc "$D1_HOME" "$D1_TARGET" HOME="$D1_HOME" USERPROFILE="$D1_HOME")"
assert_exit "D1 root unset, temp target → exit 2" 2 "$(d1_rc "" "$D1_TARGET")"
assert_exit "D1 root under temp → exit 2" 2 "$(d1_rc "$D1_TEMP/spd-d1-$$" "$D1_TARGET")"
assert_exit "D1 root is the temp root → exit 2" 2 "$(d1_rc "$D1_TEMP" "$D1_TARGET")"

for D1_T in "$D1_TEMP/spd-d1-$$/../../spd-d1-out/f.txt" "${D1_TEMP}Evil/spd-d1/f.txt" \
  "$D1_TEMP/spd~1/f.txt" "/$D1_TARGET" "$D1_TEMP//spd-d1/f.txt" "tmp/spd-d1/f.txt" \
  "$D1_TEMP/spd-a\$b/f.txt" "$D1_TEMP/spd-a[1]/f.txt" "$D1_TEMP/spd-a\`b/f.txt" \
  "$D1_TEMP/spd a/f.txt" "$D1_TEMP/spd;a/f.txt" "$D1_TEMP/spd\"a/f.txt" "$D1_TEMP/spd'a/f.txt" \
  "$D1_TEMP/spd(a)/f.txt" "$D1_TEMP/spd#a/f.txt" "$D1_TEMP/spd&a/f.txt"; do
  assert_exit "D1 target '$D1_T' → exit 2" 2 "$(d1_rc "$D1_ROOT" "$D1_T")"
done
for D1_R in "$D1_ROOT\$x" "${D1_ROOT}*" "${D1_ROOT}~1" "spd-d1-rel-root" "/"; do
  assert_exit "D1 root '$D1_R' → exit 2" 2 "$(d1_rc "$D1_R" "$D1_TARGET")"
done

D1_LINKDIR=$(mktemp -d) || D1_LINKDIR=""
if [[ -n "$D1_LINKDIR" ]]; then
  D1_LINKBASE="$D1_LINKDIR"
  ((D1_WIN)) && D1_LINKBASE=$(cygpath -l -m "$D1_LINKDIR")
  if make_dir_link "$HOOK_DIR" "$D1_LINKDIR/ToHooks"; then
    assert_exit "D1 target through a temp link to a non-temp dir → exit 2" 2 \
      "$(d1_rc "$D1_ROOT" "$D1_LINKBASE/ToHooks/spd-d1-absent/f.txt")"
    assert_exit "D1 genuine sibling in the same temp dir → exit 0" 0 \
      "$(d1_rc "$D1_ROOT" "$D1_LINKBASE/genuine/f.txt")"
  else
    echo "SKIP: D1 temp link cases (no directory link could be made on this host)"
  fi
  : >"$D1_LINKDIR/hl-src.txt"
  : >"$D1_LINKDIR/plain.txt"
  if ln "$D1_LINKDIR/hl-src.txt" "$D1_LINKDIR/hl.txt" 2>/dev/null; then
    assert_exit "D1 hard-linked temp file → exit 2" 2 "$(d1_rc "$D1_ROOT" "$D1_LINKBASE/hl.txt")"
    assert_exit "D1 plain temp file beside it → exit 0" 0 "$(d1_rc "$D1_ROOT" "$D1_LINKBASE/plain.txt")"
  else
    echo "SKIP: D1 hard link cases (ln could not make a hard link on this host)"
  fi
  mkdir "$D1_LINKDIR/sub"
  # shellcheck disable=SC2016  # the child shell's expansions are literal source text
  D1_PROBE=$(CLAUDE_PROJECT_DIR="$D1_ROOT" bash -c 'exit() { printf "MARK|%s\n" "${_HOOK_PHYS_KEYS[*]-}"; builtin exit "$@"; }; source "$1"' _ "$HOOK" <<<"$(write_json "$D1_LINKBASE/sub/f.txt" "token = '$GH_PAT'")" 2>/dev/null)
  D1_PROBE_RC=$?
  assert_exit "D1 probe: sourced guard declines" 0 "$D1_PROBE_RC"
  D1_KEYS="${D1_PROBE#*MARK|}"
  if [[ "$D1_PROBE" == *"MARK|"* && -n "$D1_KEYS" ]]; then ok "D1 probe: resolve stage ran"; else bad "D1 probe: no cache keys ($D1_PROBE)"; fi
  assert_absent "D1 probe: the resolved target directory is not cached" "$D1_KEYS" "$D1_LINKBASE/sub"
else
  echo "SKIP: D1 temp-file cases (mktemp -d failed)"
fi

# shellcheck disable=SC2016  # the sed addresses are literal hook source text
D1_SEAM=$(sed -n '/^spd_win=0$/,/^spd_temp_declines "\$FILE" && exit 0$/p' "$HOOK" | sed '$d')
d1_seam_rc() {
  # shellcheck disable=SC2016  # the child shell's expansions are literal source text
  CLAUDE_PROJECT_DIR=/spd-d1-nonrepo-root bash -c 'OSTYPE=linux-gnu; source "$1/hook-path.sh"; eval "$2"
    d1_cand="$3"
    hook::_temp_root_candidates() { _HOOK_TEMP_CANDS=("$d1_cand"); }
    spd_temp_declines "$3/spd-d1-absent/f.txt"; printf %s "$?"' _ "$HOOK_DIR" "$D1_SEAM" "$1"
}
d1_seam_self() {
  # shellcheck disable=SC2016  # the child shell's expansions are literal source text
  D1_SEAM_GOT=$(bash -c 'OSTYPE=linux-gnu; source "$1/hook-path.sh"; hook::physical_path_to p "$2" && printf %s "$p"' _ "$HOOK_DIR" "$1" 2>/dev/null)
  [[ "$D1_SEAM_GOT" == "$1" ]]
}
D1_SEAM_TRY="/tmp/spd-d1-seam-$$"
D1_SEAM_STEP="mkdir $D1_SEAM_TRY"
if mkdir "$D1_SEAM_TRY" 2>/dev/null && D1_SEAMDIR="$D1_SEAM_TRY" &&
  D1_SEAM_STEP="mkdir lowtemp and CapTemp under it" &&
  mkdir "$D1_SEAMDIR/lowtemp" "$D1_SEAMDIR/CapTemp" 2>/dev/null &&
  D1_SEAM_STEP="resolve $D1_SEAMDIR/lowtemp" && d1_seam_self "$D1_SEAMDIR/lowtemp" &&
  D1_SEAM_STEP="resolve $D1_SEAMDIR/CapTemp" && d1_seam_self "$D1_SEAMDIR/CapTemp"; then
  assert_eq "D1 seam: posix, lowercase temp root declines" 0 "$(d1_seam_rc "$D1_SEAMDIR/lowtemp")"
  assert_eq "D1 seam: posix, capitalized temp root scans" 1 "$(d1_seam_rc "$D1_SEAMDIR/CapTemp")"
elif [[ "${OSTYPE:-}" == linux* ]]; then
  [[ "$D1_SEAM_STEP" == resolve* ]] && D1_SEAM_STEP+=" under the library's Linux resolver gave '$D1_SEAM_GOT'"
  bad "D1 seam: precondition failed: $D1_SEAM_STEP"
else
  echo "SKIP: D1 seam width cases (under a forced Linux OSTYPE the library resolver does not spell the /tmp seam dirs as given on this host, or the seam dirs could not be made)"
fi

if ((D1_WIN)); then
  assert_exit "D1 windows: drive root '${D1_ROOT%%/*}/' → exit 2" 2 "$(d1_rc "${D1_ROOT%%/*}/" "$D1_TARGET")"
  assert_exit "D1 windows: Z:/ root, temp target, terminates → exit 0" 0 \
    "$(
      D1_RC=0
      timeout 150 env CLAUDE_PROJECT_DIR="Z:/spd-d1-root" bash "$HOOK" <<<"$(write_json "$D1_TARGET" "token = '$GH_PAT'")" >/dev/null 2>&1 || D1_RC=$?
      printf '%s' "$D1_RC"
    )"
  assert_exit "D1 windows: backslash long spelling, HOME root → exit 0" 0 \
    "$(d1_rc "$D1_HOME" "${D1_TARGET//\//\\}" HOME="$D1_HOME" USERPROFILE="$D1_HOME")"
  assert_exit "D1 windows: /c/ spelling → exit 2" 2 \
    "$(d1_rc "$D1_HOME" "/${D1_TARGET:0:1}${D1_TARGET:2}" HOME="$D1_HOME" USERPROFILE="$D1_HOME")"
  assert_exit "D1 windows: /tmp/ spelling → exit 2" 2 \
    "$(d1_rc "$D1_HOME" "/tmp/spd-d1-$$/f.txt" HOME="$D1_HOME" USERPROFILE="$D1_HOME")"
  D1_SHORT="$(cygpath -s -m "$D1_TEMP")/spd-d1-$$/sub/f.txt"
  if [[ "$D1_SHORT" != "$D1_TARGET" ]]; then
    assert_exit "D1 windows: 8.3 short spelling → exit 0" 0 \
      "$(d1_rc "$D1_HOME" "$D1_SHORT" HOME="$D1_HOME" USERPROFILE="$D1_HOME")"
    assert_exit "D1 windows: 8.3 spelling with a nonexistent name~9 component → exit 2" 2 \
      "$(d1_rc "$D1_HOME" "$(cygpath -s -m "$D1_TEMP")/spd-nope~9/f.txt" HOME="$D1_HOME" USERPROFILE="$D1_HOME")"
  else
    echo "SKIP: D1 windows 8.3 case (the temp path has no short spelling on this volume)"
  fi
else
  echo "SKIP: D1 Windows spelling cases (not a Windows Git Bash host)"
  assert_exit "D1 posix: target carrying a backslash → exit 2" 2 \
    "$(d1_rc "$D1_ROOT" "/tmp/spd-d1-$$\\x/f.txt")"
fi

D1_SHIM="$TEST_TMPDIR/d1-shim"
D1_LOG="$TEST_TMPDIR/d1-shim.log"
mkdir -p "$D1_SHIM"
for D1_BIN in realpath readlink cygpath; do
  D1_REAL=$(command -v "$D1_BIN") || continue
  {
    printf '#!/usr/bin/env bash\n'
    printf 'printf "%%s\\n" %s >>"%s"\n' "$D1_BIN" "$D1_LOG"
    printf 'exec "%s" "$@"\n' "$D1_REAL"
  } >"$D1_SHIM/$D1_BIN"
  chmod +x "$D1_SHIM/$D1_BIN"
done
: >"$D1_LOG"
d1_rc "$D1_ROOT" "$D1_ROOT/src/f.txt" PATH="$D1_SHIM:$PATH" HOOK_TELEMETRY_SINK= >/dev/null
assert_eq "D1 non-temp target spawns no resolver" "" "$(cat "$D1_LOG")"
: >"$D1_LOG"
d1_rc "$D1_ROOT" "$D1_TARGET" PATH="$D1_SHIM:$PATH" HOOK_TELEMETRY_SINK= >/dev/null
if [[ "${OSTYPE:-}" == linux* ]]; then
  "$D1_SHIM/realpath" / >/dev/null
  if [[ -s "$D1_LOG" ]]; then ok "D1 shim logs a resolver spawn"; else bad "D1 shim logged no resolver spawn"; fi
elif [[ -s "$D1_LOG" ]]; then ok "D1 temp target spawns a resolver"; else bad "D1 temp target spawned no resolver"; fi

D1_83="/tmp/spd-d1-83-$$"
d1_83_rc() {
  # shellcheck disable=SC2016  # the child shell's expansions are literal source text
  (cd "$D1_83" && PATH="${2:-$PATH}" CLAUDE_PROJECT_DIR=C:/spd-d1-root bash -c 'OSTYPE=cygwin; source "$1/hook-path.sh"; eval "$2"
    hook::_temp_root_candidates() { _HOOK_TEMP_CANDS=("c:/longna~1"); }
    spd_temp_declines "$3"; printf %s "$?"' _ "$HOOK_DIR" "$D1_SEAM" "$1")
}
rm -rf "$D1_83"
if [[ -d /usr ]] && mkdir -p "$D1_83/c:/longname/claude" &&
  ln -s "$D1_83/c:/longname" "$D1_83/c:/longna~1" 2>/dev/null && test -L "$D1_83/c:/longna~1" &&
  ln -s /usr "$D1_83/c:/longna~1/tousr~1" 2>/dev/null; then
  assert_eq "D1 8.3 sim: short spelling under temp declines" 0 "$(d1_83_rc "c:/longna~1/claude/x/f.txt")"
  assert_eq "D1 8.3 sim: nonexistent name~9 component scans" 1 "$(d1_83_rc "c:/longna~1/nope~9/f.txt")"
  assert_eq "D1 8.3 sim: a~b component scans" 1 "$(d1_83_rc "c:/longna~1/a~b/f.txt")"
  assert_eq "D1 8.3 sim: x~ component scans" 1 "$(d1_83_rc "c:/longna~1/x~/f.txt")"
  assert_eq "D1 8.3 sim: short alias linking out of temp scans" 1 "$(d1_83_rc "c:/longna~1/tousr~1/f.txt")"
  : >"$D1_LOG"
  assert_eq "D1 8.3 sim: short spelling outside every temp candidate scans" 1 \
    "$(d1_83_rc "c:/progra~1/f.txt" "$D1_SHIM:$PATH")"
  assert_eq "D1 8.3 sim: that miss spawned no resolver" "" "$(cat "$D1_LOG")"
else
  echo "SKIP: D1 8.3 simulation (no symlink could be made on this host; no coverage here, not a pass)"
fi
rm -f "$D1_83/c:/longname/tousr~1" "$D1_83/c:/longna~1"
rm -rf "$D1_83"
if ((! D1_WIN)); then
  assert_exit "D1 posix: short-name spelling under temp still scans" 2 \
    "$(d1_rc "$D1_ROOT" "/tmp/spd~1/spd-d1-$$/f.txt")"
fi

D1_DISPATCH_RC=0
CLAUDE_PROJECT_DIR="$D1_ROOT" bash "$HOOK_DIR/run-guards.sh" secret-pattern-detection.sh hardcoded-path-check.sh block-windows-drive-tmp.sh \
  <<<"$(write_json "$D1_TARGET" "token = '$GH_PAT'")" >/dev/null 2>&1 || D1_DISPATCH_RC=$?
assert_exit "D1 dispatcher: non-temp root, temp target → exit 0" 0 "$D1_DISPATCH_RC"
D1_DISPATCH_RC=0
bash "$HOOK_DIR/run-guards.sh" secret-pattern-detection.sh hardcoded-path-check.sh block-windows-drive-tmp.sh \
  <<<"$(write_json "$D1_TARGET" "token = '$GH_PAT'")" >/dev/null 2>&1 || D1_DISPATCH_RC=$?
assert_exit "D1 dispatcher: root unset → exit 2" 2 "$D1_DISPATCH_RC"

if ((! D1_WIN)); then
  CR_DIR="$TEST_TMPDIR/custom-root"
  mkdir -p "$CR_DIR/bin"
  # shellcheck disable=SC2016 # the stub's own expressions
  printf '%s\n' '#!/bin/sh' 'echo "$*" >>"$CR_LOG"' 'for a in "$@"; do case "$a" in -*) ;; *) echo "$a" ;; esac; done' \
    >"$CR_DIR/bin/cygpath"
  chmod +x "$CR_DIR/bin/cygpath"
  cr_calls() {
    : >"$CR_DIR/log"
    # shellcheck disable=SC2016 # $1 is the child's own positional parameter
    env TMPDIR="$1" TMP="" TEMP="" CR_LOG="$CR_DIR/log" PATH="$CR_DIR/bin:$PATH" CLAUDE_PROJECT_DIR="D:/cr-root" \
      bash -c 'OSTYPE=msys; source "$1"' _ "$HOOK" <<<"$(write_json "C:/cr-out/f.txt" "token = '$GH_PAT'")" >/dev/null 2>&1
    wc -l <"$CR_DIR/log" | tr -d ' '
  }
  assert_eq "D1 target outside a default temp root spawns no cygpath" "0" "$(cr_calls /tmp)"
  [[ "$(cr_calls /usr)" -ge 1 ]] && CR_CUSTOM=yes || CR_CUSTOM=no
  assert_eq "D1 custom temp root without a tmp component asks for drive spellings" "yes" "$CR_CUSTOM"
fi

nb_both "D1 NotebookEdit: non-temp non-git root, temp target → exit 0" 0 "" \
  "$(nb_json "$D1_TARGET" "token = '$GH_PAT'")" CLAUDE_PROJECT_DIR="$D1_ROOT"
nb_both "D1 NotebookEdit: root unset, temp target → exit 2" 2 "GitHub PAT" \
  "$(nb_json "$D1_TARGET" "token = '$GH_PAT'")"

report
