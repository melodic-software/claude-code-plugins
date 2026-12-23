#!/usr/bin/env bash
set -euo pipefail

partition_needs="${1:-}"
echo "This partition installs: ${partition_needs:-the base toolchains only}"

for dir in plugins/animation plugins/playwright/skills/demo-video lib/media-render; do
  stale=$(comm -23 <(grep -oE '^[A-Za-z0-9._-]+==[^ ]+' "$dir/requirements.in" | sort) \
    <(grep -oE '^[A-Za-z0-9._-]+==[^ ]+' "$dir/requirements.txt" | sort) | paste -sd ' ')
  [[ -z "$stale" ]] || {
    echo "::error::$dir/requirements.txt lacks $stale from requirements.in; regenerate the lock"
    exit 1
  }
done

pins=$(grep -hoE '^playwright==[^ ]+' lib/media-render/requirements.in plugins/explainer-video/requirements.in | sort -u)
[[ "$(wc -l <<<"$pins")" -eq 1 ]] || {
  echo "::error::lib/media-render and plugins/explainer-video pin different playwright versions: $(paste -sd ' ' <<<"$pins")"
  exit 1
}

node .github/scripts/pr-require-checks/dependency-relock.mjs check

npm ci
bash "${BASH_SOURCE[0]%/*}/install-latest-claude.sh"
npm ci --prefix scripts/ci-deps

requirements=(--requirement .github/requirements-ci.txt)
[[ "$partition_needs" != *animation* ]] || requirements+=(--requirement plugins/animation/requirements.txt)
[[ "$partition_needs" != *demovideo* ]] || requirements+=(--requirement plugins/playwright/skills/demo-video/requirements.txt)
[[ "$partition_needs" != *mediarender* ]] || requirements+=(--requirement lib/media-render/requirements.txt)
python -m pip install --user --only-binary=:all: --require-hashes "${requirements[@]}"

if [[ "$partition_needs" == *mediarender* ]]; then
  python -m playwright install --only-shell chromium
fi

if [[ "$partition_needs" == *animation* || "$partition_needs" == *browser* ]]; then
  node node_modules/playwright/cli.js install --only-shell chromium
fi

[[ -z "${GITHUB_PATH:-}" ]] || {
  echo "${GITHUB_WORKSPACE:-$PWD}/node_modules/.bin" >>"$GITHUB_PATH"
  echo "$HOME/.local/bin" >>"$GITHUB_PATH"
}

if [[ "$partition_needs" == *inventory* ]]; then
  python plugins/harness-ops/skills/inventory/scripts/parser_reader.py --install
fi

if [[ "$partition_needs" == *visualcheck* ]]; then
  bash plugins/testing/skills/check-visual-parity/scripts/visual-compare.sh install --deps-dir .work
fi

if [[ "$partition_needs" == *demovideo* || "$partition_needs" == *mediarender* ]]; then
  bash .github/scripts/lib/install-pinned-ffmpeg.sh "$HOME/.local/bin" "$HOME/.cache/ci-tools-ffmpeg"
fi

if [[ "$partition_needs" == *duckdb* ]]; then
  bash .github/scripts/lib/install-pinned-duckdb.sh "${RUNNER_TEMP:-/tmp}/duckdb" "$HOME/.cache/ci-tools"
fi

if [[ "$partition_needs" == *lefthook* ]]; then
  bash .github/scripts/pr-require-checks/install-lefthook.sh
fi
