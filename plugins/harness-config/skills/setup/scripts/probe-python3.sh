#!/usr/bin/env bash
# https://docs.python.org/3/using/windows.html#envvar-PYTHON_MANAGER_AUTOMATIC_INSTALL
set -uo pipefail
path="$(command -v python3 2>/dev/null)" || {
  echo absent
  exit 0
}
if [[ "$path" != /* ]]; then
  echo "not-python3: $path"
  exit 0
fi
# Without the command line tools, macOS's own python3 opens an install dialog instead of running.
if [[ "$path" == /usr/bin/python3 && "${OSTYPE:-}" == darwin* ]] && ! xcode-select -p >/dev/null 2>&1; then
  echo "not-python3: $path"
  exit 0
fi
major="$(PYTHON_MANAGER_AUTOMATIC_INSTALL=false "$path" -I -c 'import sys; print(sys.version_info[0])' </dev/null 2>/dev/null)"
if [[ "${major%$'\r'}" == 3 ]]; then
  echo "$path"
else
  echo "not-python3: $path"
fi
