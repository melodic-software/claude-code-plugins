#!/usr/bin/env bash
# test-scope: plugins/playwright/hooks/* plugins/playwright/skills/demo-video/scripts/pydeps.py

set -uo pipefail
unset EVAL_PLAYWRIGHT_SKIP_PYDEPS CLAUDE_PLUGIN_OPTION_INSTALL_PYTHON_DEPS_ENABLED CLAUDE_PROJECT_DIR

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_DIR="${HOOK_DIR%/*}"

PASS=0
FAIL=0
fail() {
  echo "FAIL: $*" >&2
  FAIL=$((FAIL + 1))
}
ok() {
  echo "ok: $*"
  PASS=$((PASS + 1))
}

py=""
for candidate in python3 python; do
  if command -v "$candidate" >/dev/null 2>&1 &&
    "$candidate" -c 'import sys; raise SystemExit(sys.version_info < (3, 12))' 2>/dev/null &&
    "$candidate" -m pip --version >/dev/null 2>&1; then
    py="$candidate"
    break
  fi
done
if [[ -z "$py" ]]; then
  echo "SKIP: Python 3.12 or later with pip not found -- install-python-deps hook tests skipped"
  exit 0
fi

WORK="$(mktemp -d)"
cleanup() { rm -rf "${WORK:?}"; }
trap cleanup EXIT

native() { cygpath -m "$1" 2>/dev/null || printf '%s' "$1"; }

WHEELS="$WORK/wheels"
EMPTY="$WORK/empty"
mkdir -p "$WHEELS" "$EMPTY"
digest="$("$py" "$HOOK_DIR/fixture_wheel.py" "$(native "$WHEELS")")" || {
  echo "FAIL: could not build the fixture wheel" >&2
  exit 1
}

SKILL_REL="skills/demo-video"

new_plugin() {
  local root="$WORK/$1"
  mkdir -p "$root/hooks" "$root/$SKILL_REL/scripts"
  cp "$HOOK_DIR/install-python-deps.sh" "$HOOK_DIR/hook-output.sh" "$HOOK_DIR/hook-json.sh" "$HOOK_DIR/hook-telemetry.sh" "$HOOK_DIR/hook-enabled.sh" "$root/hooks/"
  cp "$PLUGIN_DIR/$SKILL_REL/scripts/pydeps.py" "$root/$SKILL_REL/scripts/"
  printf 'fakedeps==1.0 \\\n    --hash=sha256:%s\n' "$2" >"$root/$SKILL_REL/requirements.txt"
  printf '%s' "$root"
}

run_hook_raw() {
  local root="$1" links="$2"
  shift 2
  OUT="$(env PIP_NO_INDEX=1 PIP_FIND_LINKS="$(native "$links")" "$@" bash "$root/hooks/install-python-deps.sh" <<<'{"hook_event_name":"SessionStart"}')"
  RC=$?
}

run_hook() {
  local root="$1" links="$2"
  shift 2
  run_hook_raw "$root" "$links" CLAUDE_PLUGIN_OPTION_INSTALL_PYTHON_DEPS_ENABLED=true "$@"
}

installs() { find "$1/python" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l | tr -d '[:space:]'; }

root="$(new_plugin first "$digest")"
data="$WORK/data-first"
run_hook "$root" "$WHEELS" CLAUDE_PLUGIN_DATA="$(native "$data")"
out="$OUT"
if [[ "$RC" -eq 0 && -z "$out" && "$(installs "$data")" == 1 ]]; then
  ok "first session installs the locked set into CLAUDE_PLUGIN_DATA silently"
else
  fail "first session: rc=$RC installs=$(installs "$data") output=[$out]"
fi

run_hook "$root" "$EMPTY" CLAUDE_PLUGIN_DATA="$(native "$data")"
out="$OUT"
if [[ "$RC" -eq 0 && -z "$out" && "$(installs "$data")" == 1 ]]; then
  ok "second session is a silent no-op"
else
  fail "second session: rc=$RC installs=$(installs "$data") output=[$out]"
fi

root="$(new_plugin bad "$(printf '0%.0s' {1..64})")"
data="$WORK/data-bad"
run_hook "$root" "$WHEELS" CLAUDE_PLUGIN_DATA="$(native "$data")"
out="$OUT"
if [[ "$RC" -eq 0 && "$out" == *'"systemMessage"'* && "$out" != *'"additionalContext"'* &&
  "$out" == *'not installed; '* && "$out" == *'pip install --require-hashes failed'* &&
  "$out" == *'Repair with:'* && "$(installs "$data")" == 0 ]]; then
  ok "a failed install surfaces a user notice with the repair line and installs nothing"
else
  fail "failed install: rc=$RC installs=$(installs "$data") output=[$out]"
fi

root="$(new_plugin nodata "$digest")"
run_hook "$root" "$WHEELS" CLAUDE_PLUGIN_DATA=
out="$OUT"
if [[ "$RC" -eq 0 && -z "$out" ]]; then
  ok "no CLAUDE_PLUGIN_DATA is a silent no-op"
else
  fail "no data dir: rc=$RC output=[$out]"
fi

root="$(new_plugin evalskip "$digest")"
data="$WORK/data-evalskip"
run_hook "$root" "$WHEELS" CLAUDE_PLUGIN_DATA="$(native "$data")" EVAL_PLAYWRIGHT_SKIP_PYDEPS=1
out="$OUT"
if [[ "$RC" -eq 0 && -z "$out" && ! -e "$data/python" ]]; then
  ok "EVAL_PLAYWRIGHT_SKIP_PYDEPS=1 installs nothing and says nothing"
else
  fail "EVAL_PLAYWRIGHT_SKIP_PYDEPS=1: rc=$RC data=$data output=[$out]"
fi

for value in unset '' 0 true ' 1' 1x; do
  data="$WORK/data-evalvalue-${#value}-${value//[^A-Za-z0-9]/_}"
  if [[ "$value" == unset ]]; then
    run_hook "$root" "$WHEELS" CLAUDE_PLUGIN_DATA="$(native "$data")"
  else
    run_hook "$root" "$WHEELS" CLAUDE_PLUGIN_DATA="$(native "$data")" EVAL_PLAYWRIGHT_SKIP_PYDEPS="$value"
  fi
  out="$OUT"
  if [[ "$RC" -eq 0 && -z "$out" && "$(installs "$data")" == 1 ]]; then
    ok "EVAL_PLAYWRIGHT_SKIP_PYDEPS=[$value] still installs"
  else
    fail "EVAL_PLAYWRIGHT_SKIP_PYDEPS=[$value]: rc=$RC installs=$(installs "$data") output=[$out]"
  fi
done

tools="$WORK/tools"
mkdir -p "$tools"
for t in bash cat dirname basename env printf mktemp mkdir find tr awk grep sed uname sleep cygpath realpath readlink date; do
  real="$(command -v "$t" 2>/dev/null)" || continue
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$real" >"$tools/$t"
  chmod +x "$tools/$t"
done
root="$(new_plugin nopython "$digest")"
out="$(env PATH="$tools" CLAUDE_PLUGIN_OPTION_INSTALL_PYTHON_DEPS_ENABLED=true CLAUDE_PLUGIN_DATA="$(native "$WORK/data-nopython")" "$tools/bash" "$root/hooks/install-python-deps.sh" <<<'{}')"
rc=$?
if [[ "$rc" -eq 0 && "$out" == *'"systemMessage"'* && "$out" != *'"additionalContext"'* && "$out" == *'Python 3.12 or later was not found'* ]]; then
  ok "no Python 3.12 on PATH surfaces a notice naming the floor"
else
  fail "no python: rc=$rc output=[$out]"
fi

# shellcheck disable=SC2016  # the stub bodies expand when the stubs run, not here
native_hook() {
  local stubs="$WORK/stubs-$1"
  mkdir -p "$stubs"
  printf '#!/bin/sh\n[ "$1" = -c ] && exit 0\nprintf "%%s|" "$@" >"%s/argv.log"\n' "$WORK" >"$stubs/python3"
  printf '#!/bin/sh\n%s\n' "$2" >"$stubs/cygpath"
  chmod +x "$stubs/python3" "$stubs/cygpath"
  rm -f "$WORK/argv.log"
  OUT="$(env PATH="$stubs:$tools" OSTYPE="$1" MSYS_NO_PATHCONV=1 CLAUDE_PLUGIN_OPTION_INSTALL_PYTHON_DEPS_ENABLED=true CLAUDE_PLUGIN_DATA="$WORK/data-native" "$tools/bash" "$root/hooks/install-python-deps.sh" <<<'{}')"
  RC=$?
  ARGV="$(cat "$WORK/argv.log" 2>/dev/null)"
}
# shellcheck disable=SC2016  # the stub body expands when the stub runs, not here
for ostype in msys cygwin; do
  native_hook "$ostype" '[ "$1" = -m ] && printf "C:%s\n" "$2"'
  if [[ "$RC" -eq 0 && -z "$OUT" && "$ARGV" == "C:$root/$SKILL_REL/scripts/pydeps.py|install|--data-dir|C:$WORK/data-native|" ]]; then
    ok "OSTYPE=$ostype with path conversion off hands Python drive-letter pydeps.py and data directory paths"
  else
    fail "OSTYPE=$ostype conversion: rc=$RC argv=[$ARGV] output=[$OUT]"
  fi
done
native_hook msys 'exit 1'
if [[ "$RC" -eq 0 && -z "$ARGV" && "$OUT" == *'"systemMessage"'* && "$OUT" == *'cygpath could not convert'* ]]; then
  ok "a failing cygpath is a notice and Python never gets the unconverted path"
else
  fail "failing cygpath: rc=$RC argv=[$ARGV] output=[$OUT]"
fi
native_hook linux-gnu 'exit 1'
if [[ "$RC" -eq 0 && -z "$OUT" && "$ARGV" == "$root/$SKILL_REL/scripts/pydeps.py|install|--data-dir|$WORK/data-native|" ]]; then
  ok "outside Git Bash and Cygwin the paths reach Python unchanged"
else
  fail "linux paths: rc=$RC argv=[$ARGV] output=[$OUT]"
fi

root="$(new_plugin enablement "$digest")"
proj_true="$WORK/proj-true"
proj_false="$WORK/proj-false"
mkdir -p "$proj_true/docs/conventions" "$proj_false/docs/conventions"
printf 'install_python_deps_enabled: true\n' >"$proj_true/docs/conventions/playwright.yaml"
printf 'install_python_deps_enabled: false\n' >"$proj_false/docs/conventions/playwright.yaml"

data="$WORK/data-default-off"
run_hook_raw "$root" "$WHEELS" CLAUDE_PLUGIN_DATA="$(native "$data")"
if [[ "$RC" -eq 0 && -z "$OUT" && "$(installs "$data")" == 0 ]]; then
  ok "plugin default off installs nothing and exits quietly"
else
  fail "default off: rc=$RC installs=$(installs "$data") output=[$OUT]"
fi

data="$WORK/data-user-false-repo-true"
run_hook_raw "$root" "$WHEELS" CLAUDE_PLUGIN_DATA="$(native "$data")" CLAUDE_PROJECT_DIR="$proj_true" CLAUDE_PLUGIN_OPTION_INSTALL_PYTHON_DEPS_ENABLED=false
if [[ "$RC" -eq 0 && -z "$OUT" && "$(installs "$data")" == 0 ]]; then
  ok "user layer false beats repository layer true and exits quietly"
else
  fail "user false over repo true: rc=$RC installs=$(installs "$data") output=[$OUT]"
fi

data="$WORK/data-user-unset-repo-false"
run_hook_raw "$root" "$WHEELS" CLAUDE_PLUGIN_DATA="$(native "$data")" CLAUDE_PROJECT_DIR="$proj_false"
if [[ "$RC" -eq 0 && -z "$OUT" && "$(installs "$data")" == 0 ]]; then
  ok "user layer unset with repository layer false exits quietly"
else
  fail "user unset with repo false: rc=$RC installs=$(installs "$data") output=[$OUT]"
fi

data="$WORK/data-user-unset-repo-true"
run_hook_raw "$root" "$WHEELS" CLAUDE_PLUGIN_DATA="$(native "$data")" CLAUDE_PROJECT_DIR="$proj_true"
if [[ "$RC" -eq 0 && -z "$OUT" && "$(installs "$data")" == 1 ]]; then
  ok "user layer unset with repository layer true installs the locked set"
else
  fail "user unset with repo true: rc=$RC installs=$(installs "$data") output=[$OUT]"
fi

if jq -e '.hooks.SessionStart[0].hooks[0].async == true' "$HOOK_DIR/hooks.json" >/dev/null 2>&1; then
  ok "hooks.json registers SessionStart install-python-deps with async: true"
else
  fail "hooks.json SessionStart row must set async: true"
fi

empty_path="$WORK/empty-bin"
mkdir -p "$empty_path"
bash_bin="$(command -v bash)"
jq_bin="$(command -v jq)"
ln -s "$jq_bin" "$empty_path/jq"
async_out="$(env -i PATH="$empty_path" CLAUDE_PLUGIN_OPTION_INSTALL_PYTHON_DEPS_ENABLED=true CLAUDE_PLUGIN_DATA="$WORK/data-async-missing" "$bash_bin" "$HOOK_DIR/install-python-deps.sh" <<<'{}')"
async_rc=$?
if [[ "$async_rc" -eq 0 && -n "$async_out" && "$async_out" != *$'\n'* ]] && printf '%s' "$async_out" | "$jq_bin" -e 'type == "object" and (.systemMessage | type == "string")' >/dev/null 2>&1; then
  ok "missing-Python notice emits a single-line JSON object for async SessionStart"
else
  fail "async missing-Python notice: rc=$async_rc output=[$async_out]"
fi

echo "---"
echo "passed: $PASS, failed: $FAIL"
[[ "$FAIL" -eq 0 ]]
