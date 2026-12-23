#!/usr/bin/env bash
set -euo pipefail

mode="${1:---add-path}"
case "$mode" in
  --add-path)
    npm ci --ignore-scripts
    echo "${GITHUB_WORKSPACE:?GITHUB_WORKSPACE is required}/node_modules/.bin" >>"${GITHUB_PATH:?GITHUB_PATH is required}"
    ;;
  --loglevel-http)
    npm ci --loglevel http
    bash "${BASH_SOURCE[0]%/*}/install-latest-claude.sh"
    echo "${GITHUB_WORKSPACE:?GITHUB_WORKSPACE is required}/node_modules/.bin" >>"${GITHUB_PATH:?GITHUB_PATH is required}"
    ;;
  --ci-deps)
    npm ci --ignore-scripts
    npm ci --prefix scripts/ci-deps --ignore-scripts
    ;;
  *)
    echo "::error::install-root-node-tools.sh: unknown option $mode" >&2
    exit 2
    ;;
esac
