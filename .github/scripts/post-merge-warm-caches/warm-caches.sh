#!/usr/bin/env bash
set -euo pipefail

if [[ "${NPM_CACHE_HIT:-}" != "true" || "${PLAYWRIGHT_CACHE_HIT:-}" != "true" ]]; then
  npm ci
  npm ci --prefix scripts/ci-deps
  npm ci --prefix plugins/harness-ops/skills/inventory/scripts/js
  npm ci --prefix plugins/testing/skills/check-visual-parity/scripts
fi

if [[ "${PIP_CACHE_HIT:-}" != "true" || "${PIP_PYRIGHT_CACHE_HIT:-}" != "true" || "${PLAYWRIGHT_CACHE_HIT:-}" != "true" ]]; then
  bash .github/scripts/pr-require-checks/install-ci-requirements.sh --with-pyright
  python -m pip install --user --only-binary=:all: --require-hashes \
    --requirement plugins/animation/requirements.txt \
    --requirement plugins/playwright/skills/demo-video/requirements.txt \
    --requirement lib/media-render/requirements.txt
fi

if [[ "${PLAYWRIGHT_CACHE_HIT:-}" != "true" ]]; then
  node node_modules/playwright/cli.js install --only-shell chromium
  python -m playwright install --only-shell chromium
fi

if [[ "${FFMPEG_CACHE_HIT:-}" != "true" ]]; then
  bash .github/scripts/lib/install-pinned-ffmpeg.sh "$HOME/.local/bin" "$HOME/.cache/ci-tools-ffmpeg"
fi

if [[ "${TOOLS_CACHE_HIT:-}" != "true" ]]; then
  bash .github/scripts/lib/install-pinned-duckdb.sh --cache-only "${RUNNER_TEMP:-/tmp}/duckdb" "$HOME/.cache/ci-tools"
  bash .github/scripts/pr-require-checks/install-lefthook.sh
  bash .github/scripts/lib/install-pinned-goimports.sh "${RUNNER_TEMP:-/tmp}/gobin" "$HOME/.cache/ci-tools"
fi
