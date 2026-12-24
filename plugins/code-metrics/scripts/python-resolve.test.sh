#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
unset NODEFAULTCURRENTDIRECTORYINEXEPATH

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/python-resolve.sh"

FAILED=0
CASE_NUM=0
# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

# shellcheck source=python-resolve.sh
source "$SCRIPT"
cm_resolve_python
assert_eq "resolves an interpreter" 0 "$?"
assert_eq "floor read from python_floor.py" "3.10+ (3.12+ on Windows)" "$CM_PYTHON_FLOOR"
"${PY[@]}" -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 10) else 1)'
assert_eq "PY runs and satisfies the floor" 0 "$?"

out="$("${PY[@]}" -c 'import os; print(os.environ.get("NODEFAULTCURRENTDIRECTORYINEXEPATH"))')"
assert_eq "the interpreter gets the setting that keeps the working directory out of the Windows tool lookup" "1" "$out"

planted="$(mktemp -d)" || exit 2
printf '@exit /b 1\r\n' >"$planted/git.bat"
out="$(cd "$planted" && "${PY[@]}" -c 'import os, shutil; print(os.path.dirname(shutil.which("git")) == ".")')"
assert_eq "a git.bat in the working directory is not the git that the interpreter finds" "False" "$out"
rm -rf "$planted"

stubs="$(mktemp -d)"
trap 'rm -rf "$stubs"' EXIT
real_python="$(command -v python3 || command -v python)"
for name in python3 python; do
  cat >"$stubs/$name" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
  chmod +x "$stubs/$name"
done
cat >"$stubs/py" <<EOF
#!/usr/bin/env bash
[[ "\${1:-}" == "-3" ]] || exit 9
shift
exec "$real_python" "\$@"
EOF
chmod +x "$stubs/py"
out="$(PATH="$stubs:$PATH" bash -c 'source "$1"; cm_resolve_python && printf "%s|" "${CM_PY_NATIVE[@]}"' _ "$SCRIPT")"
assert_eq "py -3 resolves as two array elements" "py|-3|" "$out"

cp "$stubs/python3" "$stubs/py"
out="$(PATH="$stubs:$PATH" bash -c 'source "$1"; cm_resolve_python; printf "%s:%s" "$?" "${#PY[@]}"' _ "$SCRIPT")"
assert_eq "no interpreter returns 1 with an empty PY" "1:0" "$out"

for minor in 11 12; do
  cat >"$stubs/python3" <<EOF
#!/usr/bin/env bash
exec "$real_python" -I -c "import sys; sys.platform = 'win32'; sys.version_info = (3, $minor); \$3"
EOF
  out="$(PATH="$stubs:$PATH" bash -c 'source "$1"; cm_resolve_python; printf "%s" "$?"' _ "$SCRIPT")"
  assert_eq "Python 3.$minor on Windows" "$((minor < 12))" "$out"
done

out="$("${PY[@]}" -c 'print("a"); print("b")' | od -An -c | tr -s ' \n' ' ')"
assert_eq "PY output carries no CR on this machine" " a \n b \n " "$out"

crlf="$(mktemp -d)"
cat >"$crlf/python3" <<EOF
#!/usr/bin/env bash
"$real_python" "\$@" | sed 's/\r*\$/\r/'
exit "\${PIPESTATUS[0]}"
EOF
chmod +x "$crlf/python3"
out="$(PATH="$crlf:$PATH" bash -c 'source "$1"; cm_resolve_python && printf "%s|%s|" "${PY[*]}" "${CM_PY_NATIVE[*]}"; "${PY[@]}" -c "print(\"a\"); print(\"b\")" | od -An -c | tr -s " \n" " "' _ "$SCRIPT")"
assert_eq "a CRLF interpreter is wrapped and its output is LF-only" "cm_py_lf|python3| a \n b \n " "$out"
out="$(PATH="$crlf:$PATH" bash -c 'source "$1"; cm_resolve_python; "${PY[@]}" -c "raise SystemExit(3)"; printf "%s" "$?"' _ "$SCRIPT")"
assert_eq "the wrapper keeps the interpreter's exit status" "3" "$out"
rm -rf "$crlf"

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
exit $((FAILED > 0 ? 1 : 0))
