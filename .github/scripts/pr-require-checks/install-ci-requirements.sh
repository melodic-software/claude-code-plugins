#!/usr/bin/env bash
set -euo pipefail

if [[ -f "scripts/prepare-shared-files.sh" ]]; then sh "scripts/prepare-shared-files.sh"; fi
mode="${1:-}"

case "$mode" in
  "" | --with-pyright)
    python -m pip install --only-binary=:all: --require-hashes \
      --requirement .github/requirements-ci.txt
    if [[ "$mode" == "--with-pyright" ]]; then
      python -m pip install --only-binary=:all: --require-hashes \
        --requirement .github/requirements-pyright.txt
      pyright --version
    fi
    ;;
  --tree-sitter)
    runner_temp="${RUNNER_TEMP:?RUNNER_TEMP is required}"
    awk '/^tree-sitter(-python|-bash|-javascript)?==/ { f = 1 } f { print } f && !/\\$/ { f = 0 }' \
      .github/requirements-ci.txt >"$runner_temp/tree-sitter.txt"
    python -m pip install --only-binary=:all: --require-hashes --requirement "$runner_temp/tree-sitter.txt" ||
      echo "::warning::tree-sitter did not install; every changed suite stays listed for the selection trace."
    ;;
  *)
    echo "::error::install-ci-requirements.sh: unknown option $mode" >&2
    exit 2
    ;;
esac
