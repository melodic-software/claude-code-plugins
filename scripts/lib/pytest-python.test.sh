#!/usr/bin/env bash
# The stubs and the checks hold shell source as literal data on purpose.
# shellcheck disable=SC2016
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS_DIR="$(cd "$SELF_DIR/.." && pwd)"
# shellcheck source=test-harness.sh
. "$SELF_DIR/test-harness.sh"

TMP_ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP_ROOT"' EXIT
log="$TMP_ROOT/calls.log"
stubs="$TMP_ROOT/stubs"
mkdir -p "$stubs"

cat >"$stubs/python3" <<'EOF'
#!/usr/bin/env bash
if [[ $1 == -I ]]; then [[ ${PY3_PYTEST:-} == 1 ]]; exit; fi
echo "python3 $*"
exit 5
EOF
chmod +x "$stubs/python3"

venv_python() {
  mkdir -p "$1/bin"
  printf '%s\n' '#!/usr/bin/env bash' '[[ $1 == -I ]] && exit 0' "echo \"venv $1 \$*\"" >"$1/bin/python"
  chmod +x "$1/bin/python"
}

c="$TMP_ROOT/checkout"
mkdir -p "$c/scripts/lib" "$c/tests" "$c/.github"
cp "$SCRIPTS_DIR/run-test-file.sh" "$c/scripts/"
cp "$SCRIPTS_DIR/lib/checkout-path.sh" "$SCRIPTS_DIR/lib/pytest-python.sh" "$SCRIPTS_DIR/lib/test-git-env.sh" "$c/scripts/lib/"
cat >"$c/scripts/setup-env.sh" <<EOF
#!/usr/bin/env bash
echo "setup-env \$* SETUP_ENV_VENV=\$SETUP_ENV_VENV" >>"$log"
[[ \${SETUP_STUB_FAIL:-} == 1 ]] && exit 1
mkdir -p "\$SETUP_ENV_VENV/bin"
printf '%s\n' '#!/usr/bin/env bash' '[[ \$1 == -I ]] && exit 0' 'echo "built \$*"' >"\$SETUP_ENV_VENV/bin/python"
chmod +x "\$SETUP_ENV_VENV/bin/python"
EOF
echo 3.99 >"$c/.python-version"
echo 'pytest==9 --hash=sha256:aa' >"$c/.github/requirements-ci.txt"
echo 'def test_a(): pass' >"$c/tests/test_a.py"
echo .work/ >"$c/.gitignore"
git init -q "$c"
git -C "$c" add -A
git -C "$c" -c user.email=t@example.invalid -c user.name=t -c commit.gpgsign=false commit -qm base
w="$TMP_ROOT/worktree"
git -C "$c" worktree add -q --detach "$w"

run_in() {
  local dir=$1
  shift
  : >"$log"
  RC=0
  OUT="$(cd "$dir" && env -u CI -u GITHUB_ACTIONS -u SETUP_ENV_VENV PATH="$stubs:$PATH" "$@" \
    bash scripts/run-test-file.sh tests/test_a.py 2>"$TMP_ROOT/err")" || RC=$?
  ERR="$(cat "$TMP_ROOT/err")"
}

check() {
  if eval "$2"; then ok "$1"; else fail "$1: rc=$RC out=[$OUT] err=[$ERR] calls=[$(cat "$log")]"; fi
}

venv_python "$c/.work/venv"
run_in "$c"
check "python3 lacks pytest and the checkout's venv has it: the venv runs the suite" \
  '[[ $RC == 0 && $OUT == "venv $c/.work/venv -m pytest -q -p no:cacheprovider -- tests/test_a.py" && ! -s $log ]]'

run_in "$w"
check "a linked worktree uses the main checkout's venv" \
  '[[ $RC == 0 && $OUT == "venv $c/.work/venv -m pytest -q -p no:cacheprovider -- tests/test_a.py" ]]'

venv_python "$TMP_ROOT/elsewhere"
run_in "$w" SETUP_ENV_VENV="$TMP_ROOT/elsewhere"
check "SETUP_ENV_VENV comes first" \
  '[[ $RC == 0 && $OUT == "venv $TMP_ROOT/elsewhere -m pytest -q -p no:cacheprovider -- tests/test_a.py" ]]'

venv_bin_in() {
  local dir=$1
  shift
  : >"$log"
  RC=0
  OUT="$(cd "$dir" && env -u SETUP_ENV_VENV PATH="$stubs:$PATH" "$@" \
    bash -c '. "$1/scripts/lib/pytest-python.sh" && pytest_python::venv_bin' _ "$c" 2>"$TMP_ROOT/err")" || RC=$?
  ERR="$(cat "$TMP_ROOT/err")"
}

venv_bin_in "$w"
check "venv_bin prints the main checkout's venv bin from a linked worktree" \
  '[[ $RC == 0 && $OUT == "$c/.work/venv/bin" && ! -s $log ]]'

venv_bin_in "$w" SETUP_ENV_VENV="$TMP_ROOT/elsewhere"
check "venv_bin follows SETUP_ENV_VENV first" \
  '[[ $RC == 0 && $OUT == "$TMP_ROOT/elsewhere/bin" ]]'

mkdir -p "$TMP_ROOT/winvenv/Scripts"
cp "$TMP_ROOT/elsewhere/bin/python" "$TMP_ROOT/winvenv/Scripts/python"
venv_bin_in "$w" SETUP_ENV_VENV="$TMP_ROOT/winvenv"
check "venv_bin names Scripts when the venv has one" \
  '[[ $RC == 0 && $OUT == "$TMP_ROOT/winvenv/Scripts" ]]'

rm -rf "$c/.work"
venv_bin_in "$c" PY3_PYTEST=1
check "with no venv, venv_bin fails with no output and builds nothing" \
  '[[ $RC != 0 && -z $OUT && ! -s $log ]]'

run_in "$c" PY3_PYTEST=1
check "with no venv, a python3 that imports pytest runs the suite and setup-env does not run" \
  '[[ $RC == 5 && $OUT == "python3 -m pytest -q -p no:cacheprovider -- tests/test_a.py" && ! -s $log ]]'

run_in "$w"
check "with neither, setup-env runs once from the worktree, building the main checkout's venv, which runs the suite" \
  '[[ $RC == 0 && $(cat "$log") == "setup-env --root $w SETUP_ENV_VENV=$c/.work/venv" && $OUT == "built -m pytest -q -p no:cacheprovider -- tests/test_a.py" && $ERR == *"python3 has no pytest; building $c/.work/venv"* ]]'

run_in "$w"
check "the next run finds that venv and runs no setup-env" \
  '[[ $RC == 0 && $OUT == "built -m pytest -q -p no:cacheprovider -- tests/test_a.py" && ! -s $log ]]'

rm -rf "$c/.work"
for ci in CI=true GITHUB_ACTIONS=true; do
  run_in "$c" "$ci"
  check "under $ci, setup-env never runs and python3 runs the suite" \
    '[[ $RC == 5 && $OUT == "python3 -m pytest -q -p no:cacheprovider -- tests/test_a.py" && ! -s $log ]]'
done

run_in "$c" SETUP_STUB_FAIL=1
check "a failed setup-env falls back to python3, saying so" \
  '[[ $RC == 5 && $OUT == "python3 -m pytest -q -p no:cacheprovider -- tests/test_a.py" && $(cat "$log") == "setup-env --root $c SETUP_ENV_VENV=$c/.work/venv" && $ERR == *"setup-env did not leave pytest"* ]]'

ld_venv="$TMP_ROOT/ld-venv"
mkdir -p "$ld_venv/bin"
printf '%s\n' "/opt/fake-py/lib" >"$ld_venv/.ld-library-path"
cat >"$ld_venv/bin/python" <<'EOF'
#!/usr/bin/env bash
[[ ":${LD_LIBRARY_PATH:-}:" == *":/opt/fake-py/lib:"* ]] || exit 127
[[ $1 == -I ]] && exit 0
echo "ld-venv $*"
EOF
chmod +x "$ld_venv/bin/python"
run_in "$c" SETUP_ENV_VENV="$ld_venv" LD_LIBRARY_PATH=""
check "a venv with .ld-library-path gets LD_LIBRARY_PATH for both pytest probe and execution" \
  '[[ $RC == 0 && $OUT == "ld-venv -m pytest -q -p no:cacheprovider -- tests/test_a.py" ]]'

test_harness::report
