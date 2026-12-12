#!/usr/bin/env bash
set -euo pipefail

leg_needs="${1:-}"

stale=$(comm -23 <(grep -oE '^[A-Za-z0-9._-]+==[^ ]+' plugins/animation/requirements.in | sort) \
  <(grep -oE '^[A-Za-z0-9._-]+==[^ ]+' plugins/animation/requirements.txt | sort) | paste -sd ' ')
[[ -z "$stale" ]] || {
  echo "::error::plugins/animation/requirements.txt lacks $stale from requirements.in; regenerate the lock"
  exit 1
}

echo "This leg installs: ${leg_needs:-the base toolchains only}"
npm ci

requirements=(--requirement .github/requirements-ci.txt)
if [[ "$leg_needs" == *animation* ]]; then
  requirements+=(--requirement plugins/animation/requirements.txt)
fi
python -m pip install --user --only-binary=:all: --require-hashes "${requirements[@]}"

if [[ "$leg_needs" == *animation* ]]; then
  if [[ "${PLAYWRIGHT_CACHE_HIT:-}" == "true" ]]; then
    echo "The Playwright browser cache hit; no Chromium download."
  else
    node node_modules/playwright/cli.js install --only-shell chromium
  fi
fi

[[ -z "${GITHUB_PATH:-}" ]] || {
  echo "${GITHUB_WORKSPACE:-$PWD}/node_modules/.bin" >>"$GITHUB_PATH"
  echo "$HOME/.local/bin" >>"$GITHUB_PATH"
}

if [[ "$leg_needs" == *inventory* ]]; then
  python plugins/harness-ops/skills/inventory/scripts/parser_reader.py --install
fi
