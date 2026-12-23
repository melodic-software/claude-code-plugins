#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hook-file-path.sh
source "$LIB_DIR/hook-file-path.sh"

WORK="$(mktemp -d)" || exit 2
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

rfp="" scoped=""
hook::raw_file_path_to rfp '{"tool_input":{"file_path":"src/a.sh"}}'
nbp=$(hook::raw_notebook_path '{"tool_input":{"notebook_path":"nb.ipynb"}}')
if [[ "$rfp" == "src/a.sh" && "$nbp" == "nb.ipynb" ]]; then
  ok "raw_file_path_to and raw_notebook_path extract paths"
else
  fail "raw extract: $rfp / $nbp"
fi

proj="$WORK/proj"
mkdir -p "$proj/src"
printf 'hello\n' >"$proj/src/a.sh"
printf 'outside\n' >"$WORK/outside.sh"

CLAUDE_PROJECT_DIR="$proj" hook::read_file_path_to scoped "{\"tool_input\":{\"file_path\":\"$proj/src/a.sh\"}}"
if [[ "$scoped" == "$proj/src/a.sh" ]]; then ok "read_file_path_to accepts file inside CLAUDE_PROJECT_DIR"; else fail "scoped: $scoped"; fi

if CLAUDE_PROJECT_DIR="$proj" hook::read_file_path_to out "{\"tool_input\":{\"file_path\":\"$WORK/outside.sh\"}}" 2>/dev/null; then
  fail "read_file_path_to rejected file outside CLAUDE_PROJECT_DIR"
else
  ok "read_file_path_to rejects file outside CLAUDE_PROJECT_DIR"
fi

if HOOK_READ_FILE_PATH_UNSCOPED=1 CLAUDE_PROJECT_DIR="$proj" hook::read_file_path_to un "{\"tool_input\":{\"file_path\":\"$WORK/outside.sh\"}}"; then
  ok "read_file_path_to honors HOOK_READ_FILE_PATH_UNSCOPED=1"
else
  fail "unscoped failed"
fi

rfp() {
  MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' jq -n --arg fp "$2" '{tool_input: {file_path: $fp}}' |
    (
      # shellcheck disable=SC2030
      export CLAUDE_PROJECT_DIR="$1"
      hook::read_file_path
    )
}
try_symlink() {
  MSYS=winsymlinks:nativestrict ln -s "$1" "$2" 2>/dev/null
  [[ -L "$2" ]]
}

PROJ12="$(mktemp -d)" || exit 2
OUTSIDE12="$(mktemp -d)" || exit 2
SIB12="${PROJ12}-sibling"
mkdir -p "$SIB12"
echo 'x = 1' >"$PROJ12/inside.py"
echo 'y = 2' >"$OUTSIDE12/outside.py"
echo 'z = 3' >"$SIB12/near.py"

if got=$(rfp "$PROJ12" "$PROJ12/inside.py") && [[ "$got" == "$PROJ12/inside.py" ]]; then
  ok "read_file_path: in-project file accepted, original path emitted"
else
  fail "read_file_path: in-project file rejected or path mangled (got '$got')"
fi
if got=$(rfp "$PROJ12" "$SIB12/near.py"); then
  fail "read_file_path: prefix-sibling admitted (got '$got')"
else
  ok "read_file_path: prefix-sibling rejected"
fi
if try_symlink "$OUTSIDE12/outside.py" "$PROJ12/escape.py"; then
  if got=$(rfp "$PROJ12" "$PROJ12/escape.py"); then
    fail "read_file_path: escaping symlink admitted (got '$got')"
  else
    ok "read_file_path: escaping symlink rejected"
  fi
fi
if try_symlink "$PROJ12/inside.py" "$PROJ12/alias.py"; then
  if got=$(rfp "$PROJ12" "$PROJ12/alias.py") && [[ "$got" == "$PROJ12/alias.py" ]]; then
    ok "read_file_path: in-project symlink accepted, original path emitted"
  else
    fail "read_file_path: in-project symlink rejected or path mangled (got '$got')"
  fi
fi
if try_symlink "$OUTSIDE12" "$PROJ12/subdir"; then
  if got=$(rfp "$PROJ12" "$PROJ12/subdir/outside.py"); then
    fail "read_file_path: symlinked-directory escape admitted (got '$got')"
  else
    ok "read_file_path: symlinked-directory escape rejected"
  fi
fi
if try_symlink "$PROJ12" "$OUTSIDE12/projlink"; then
  if got=$(rfp "$OUTSIDE12/projlink" "$PROJ12/inside.py") && [[ "$got" == "$PROJ12/inside.py" ]]; then
    ok "read_file_path: symlinked project root resolves to real root"
  else
    fail "read_file_path: symlinked project root rejected real-root file (got '$got')"
  fi
fi
rm -rf "$PROJ12" "$OUTSIDE12" "$SIB12"

if [[ "${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin* || "${OSTYPE:-}" == win32 ]] &&
  command -v cygpath >/dev/null 2>&1; then
  PROJ12B="$(mktemp -d)" || exit 2
  OUT12B="$(mktemp -d)" || exit 2
  echo 'x = 1' >"$PROJ12B/shortname-target.py"
  echo 'y = 2' >"$OUT12B/shortname-outside.py"
  echo 'z = 3' >"$PROJ12B/note~s.py"
  PROJ12B_M=$(cygpath -m -- "$PROJ12B")
  short_in=$(cygpath -s -m -- "$PROJ12B/shortname-target.py" 2>/dev/null)
  plain_in=$(cygpath -m -- "$PROJ12B/shortname-target.py")
  if got=$(rfp "$PROJ12B_M" "$PROJ12B_M/note~s.py") && [[ "$got" == "$PROJ12B_M/note~s.py" ]]; then
    ok "read_file_path: literal-tilde long name accepted, original path emitted"
  else
    fail "read_file_path: literal-tilde long name rejected or mangled (got '$got')"
  fi
  if [[ -n "$short_in" && "$short_in" != "$plain_in" ]]; then
    if got=$(rfp "$PROJ12B_M" "$short_in") && [[ "$got" == "$short_in" ]]; then
      ok "read_file_path: short-form in-project file accepted"
    else
      fail "read_file_path: short-form in-project file rejected (got '$got')"
    fi
    short_proj=$(cygpath -s -m -- "$PROJ12B" 2>/dev/null)
    if got=$(rfp "$short_proj" "$PROJ12B_M/shortname-target.py") && [[ "$got" == "$PROJ12B_M/shortname-target.py" ]]; then
      ok "read_file_path: short-form project dir admits in-project file"
    else
      fail "read_file_path: short-form project dir rejected in-project file (got '$got')"
    fi
    short_out=$(cygpath -s -m -- "$OUT12B/shortname-outside.py" 2>/dev/null)
    if got=$(rfp "$PROJ12B_M" "$short_out"); then
      fail "read_file_path: short-form OUT-of-project file admitted (got '$got')"
    else
      ok "read_file_path: short-form out-of-project file still rejected"
    fi
  fi
  rm -rf "$PROJ12B" "$OUT12B"
fi

rfp_tmp() {
  MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' jq -n --arg fp "$3" '{tool_input: {file_path: $fp}}' |
    (
      # shellcheck disable=SC2030,SC2031
      export CLAUDE_PROJECT_DIR="$2" TMPDIR="$1" TMP="$1" TEMP="$1"
      hook::read_file_path
    )
}
PROJ12C=""
if [[ -n "${HOME:-}" && -d "${HOME:-}" && -w "${HOME:-}" ]]; then
  PROJ12C=$(mktemp -d "$HOME/.hook-utils-test.XXXXXX") || exit 2
fi
PROJ12C_NORM=""
if [[ -n "$PROJ12C" ]]; then
  PROJ12C_PHYS=""
  hook::physical_path_to PROJ12C_PHYS "$PROJ12C" || :
  hook::normalize_path_to PROJ12C_NORM "$PROJ12C_PHYS"
fi
if [[ -n "$PROJ12C" ]] && ! hook::under_temp_root "$PROJ12C_NORM"; then
  mkdir -p "$PROJ12C/scratchpad"
  echo 'y = 2' >"$PROJ12C/scratchpad/inventory.py"
  echo 'x = 1' >"$PROJ12C/inside.py"
  if got=$(rfp_tmp "$PROJ12C/scratchpad" "$PROJ12C" "$PROJ12C/scratchpad/inventory.py"); then
    fail "read_file_path: temp-tree file admitted under non-temp project root (got '$got')"
  else
    ok "read_file_path: temp-tree file rejected under non-temp project root"
  fi
  if got=$(rfp_tmp "$PROJ12C/scratchpad" "$PROJ12C/scratchpad" "$PROJ12C/scratchpad/inventory.py") &&
    [[ "$got" == "$PROJ12C/scratchpad/inventory.py" ]]; then
    ok "read_file_path: temp-rooted project still admits its own files"
  else
    fail "read_file_path: temp-rooted project rejected its own file (got '$got')"
  fi
  if got=$(rfp_tmp "$PROJ12C/scratchpad" "$PROJ12C" "$PROJ12C/inside.py") &&
    [[ "$got" == "$PROJ12C/inside.py" ]]; then
    ok "read_file_path: in-project file outside temp tree still accepted"
  else
    fail "read_file_path: in-project file outside temp tree rejected (got '$got')"
  fi
  if command -v cygpath >/dev/null 2>&1 &&
    win_tmp=$(cygpath -w -- "$PROJ12C/scratchpad" 2>/dev/null) && [[ -n "$win_tmp" ]]; then
    got=$(MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' jq -n --arg fp "$PROJ12C/scratchpad/inventory.py" '{tool_input: {file_path: $fp}}' |
      (
        # shellcheck disable=SC2030,SC2031
        export CLAUDE_PROJECT_DIR="$PROJ12C" TMP="$win_tmp" TEMP="$win_tmp"
        unset TMPDIR
        hook::read_file_path
      ))
    if [[ -n "$got" ]]; then
      fail "read_file_path: backslash-spelled temp root not recognized (got '$got')"
    else
      ok "read_file_path: temp root spelled in Windows backslash form is recognized"
    fi
  fi
  rm -rf "$PROJ12C"
else
  [[ -n "$PROJ12C" ]] && rm -rf "$PROJ12C"
fi

if command -v git >/dev/null 2>&1; then
  PROJ12E=$(mktemp -d) || exit 2
  SCRATCH12E=$(mktemp -d) || exit 2
  (
    cd "$PROJ12E" || exit 1
    git init -q .
    echo in-repo >tracked.md
    git add tracked.md
    git -c user.email=t@e.st -c user.name=t commit -q -m init
  ) >/dev/null 2>&1
  echo scratch >"$SCRATCH12E/outside.md"
  got_in=$(
    unset CLAUDE_PROJECT_DIR
    printf '%s' "{\"tool_input\":{\"file_path\":\"$PROJ12E/tracked.md\"}}" |
      hook::read_file_path
  ) || got_in=""
  got_out=$(
    unset CLAUDE_PROJECT_DIR
    printf '%s' "{\"tool_input\":{\"file_path\":\"$SCRATCH12E/outside.md\"}}" |
      hook::read_file_path
  ) || got_out=""
  if [[ "$got_in" == "$PROJ12E/tracked.md" ]]; then
    ok "read_file_path: in-repo file accepted with CLAUDE_PROJECT_DIR unset"
  else
    fail "read_file_path: in-repo file rejected with CLAUDE_PROJECT_DIR unset (got '$got_in')"
  fi
  if [[ -z "$got_out" ]]; then
    ok "read_file_path: out-of-tree file rejected with CLAUDE_PROJECT_DIR unset"
  else
    fail "read_file_path: out-of-tree file admitted with CLAUDE_PROJECT_DIR unset (got '$got_out')"
  fi
  rm -rf "$PROJ12E" "$SCRATCH12E"
fi

NO_GIT_BIN12F="$(mktemp -d)" || exit 2
for _cmd12f in jq realpath readlink; do
  _src12f=$(type -P "$_cmd12f" 2>/dev/null) || continue
  printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_src12f//\'/\'\\\'\'}" >"$NO_GIT_BIN12F/$_cmd12f"
  chmod +x "$NO_GIT_BIN12F/$_cmd12f"
done
unset _cmd12f _src12f
IN_TREE12F="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/README.md"
rc_no_git=0
got_no_git=$(
  unset CLAUDE_PROJECT_DIR
  printf '%s' "{\"tool_input\":{\"file_path\":\"$IN_TREE12F\"}}" |
    PATH="$NO_GIT_BIN12F" hook::read_file_path
) && rc_no_git=0 || rc_no_git=$?
rm -rf "$NO_GIT_BIN12F"
if [[ "$rc_no_git" -eq 1 && -z "$got_no_git" ]]; then
  ok "read_file_path: git absent with CLAUDE_PROJECT_DIR unset rejects file"
else
  fail "read_file_path: git absent admitted file or wrong status (rc=$rc_no_git got='$got_no_git')"
fi

pm_win='C:\r\.github\workflows\ci.yml' # portability-ok: quoted path literal, not a regex
if hook::path_matches "/r/x.sh" '*.py' '*.sh' &&
  ! hook::path_matches "/r/x.txt" '*.py' '*.sh' &&
  hook::path_matches "$pm_win" '*/.github/workflows/*.yml' &&
  ! hook::path_matches "/r/.github/actions/ci.yml" '*/.github/workflows/*.yml' &&
  ! hook::path_matches "/r/x.sh"; then
  ok "path_matches: extension, path globs, both separators, and empty glob list"
else
  fail "path_matches failed"
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
