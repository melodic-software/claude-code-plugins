#!/usr/bin/env bash
set -uo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
export AFFECTED_TESTS_ROOT=${AFFECTED_TESTS_ROOT:-$PWD}
select=${RUN_COVERING_TESTS_SELECT:-$here/affected-tests.sh}
run=${RUN_COVERING_TESTS_RUN:-$here/run-test-file.sh}

[[ "$#" -eq 1 ]] || {
  echo "usage: run-covering-tests.sh <source file>" >&2
  exit 2
}
venv=${SETUP_ENV_VENV:-$AFFECTED_TESTS_ROOT/.work/venv}
venv_bin=$venv/bin
[[ -d "$venv/Scripts" ]] && venv_bin=$venv/Scripts
if [[ -d "$AFFECTED_TESTS_ROOT/node_modules/.bin" ]]; then
  case ":$PATH:" in
    *":$AFFECTED_TESTS_ROOT/node_modules/.bin:"*) ;;
    *) export PATH="$AFFECTED_TESTS_ROOT/node_modules/.bin:$PATH" ;;
  esac
fi
if [[ -d "$venv_bin" ]]; then
  case ":$PATH:" in
    *":$venv_bin:"*) ;;
    *) export PATH="$venv_bin:$PATH" ;;
  esac
fi
if [[ -f "$venv/.ld-library-path" ]]; then
  IFS= read -r venv_ld_lib <"$venv/.ld-library-path" || true
  if [[ -n "$venv_ld_lib" ]]; then
    case ":${LD_LIBRARY_PATH:-}:" in
      *":$venv_ld_lib:"*) ;;
      *) export LD_LIBRARY_PATH="$venv_ld_lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ;;
    esac
  fi
fi
if ! selection=$(bash "$select" "$1"); then
  echo "no covering suite: the selection for '$1' failed" >&2
  exit 2
fi
mapfile -t suites < <(grep -v '^$' <<<"$selection")
[[ ${#suites[@]} -gt 0 ]] || {
  echo "no covering suite selects '$1'" >&2
  exit 2
}
failed=0
for suite in "${suites[@]}"; do
  if bash "$run" "$suite" >/dev/null 2>&1; then
    echo "PASS $suite"
  else
    echo "FAIL $suite (exit $?)"
    failed=$((failed + 1))
  fi
done
echo "covering suites: ${#suites[@]}, failed: $failed"
[[ $failed -eq 0 ]]
