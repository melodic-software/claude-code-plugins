#!/usr/bin/env bash
set -euo pipefail

leg_needs="${1:-}"
echo "This shard installs: ${leg_needs:-the base toolchains only}"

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
npm ci --prefix scripts/ci-deps

requirements=(--requirement .github/requirements-ci.txt)
[[ "$leg_needs" != *animation* ]] || requirements+=(--requirement plugins/animation/requirements.txt)
[[ "$leg_needs" != *demovideo* ]] || requirements+=(--requirement plugins/playwright/skills/demo-video/requirements.txt)
[[ "$leg_needs" != *mediarender* ]] || requirements+=(--requirement lib/media-render/requirements.txt)
python -m pip install --user --only-binary=:all: --require-hashes "${requirements[@]}"

if [[ "$leg_needs" == *mediarender* ]]; then
  python -m playwright install --only-shell chromium
fi

if [[ "$leg_needs" == *animation* || "$leg_needs" == *browser* ]]; then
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

if [[ "$leg_needs" == *visualcheck* ]]; then
  bash plugins/testing/skills/check-visual-parity/scripts/visual-compare.sh install --deps-dir .work
fi

if [[ "$leg_needs" == *demovideo* || "$leg_needs" == *mediarender* ]]; then
  bash .github/scripts/lib/install-pinned-ffmpeg.sh "$HOME/.local/bin" "$HOME/.cache/ci-tools-ffmpeg"
fi

if [[ "$leg_needs" == *duckdb* ]]; then
  DUCKDB_VERSION="${DUCKDB_VERSION:-v1.5.5}"
  case "${RUNNER_ARCH:-$(uname -m)}" in
    X64 | x86_64 | amd64)
      duckdb_arch=amd64
      duckdb_default_sha256=c61f21485e6e41d3a0c28ce9904ea18346309cf427b4cf9479bc3564348dc885
      ;;
    ARM64 | aarch64 | arm64)
      duckdb_arch=arm64
      duckdb_default_sha256=50c719e603a4e599d435e5321542458edc1cfc5f7eed65979fe9bc5ae4e3ba23
      ;;
    *)
      echo "::error::unsupported DuckDB runner architecture: ${RUNNER_ARCH:-$(uname -m)}"
      exit 1
      ;;
  esac
  DUCKDB_SHA256="${DUCKDB_SHA256:-$duckdb_default_sha256}"
  mkdir -p "${RUNNER_TEMP:-/tmp}/duckdb" "$HOME/.cache/ci-tools"
  cached="$HOME/.cache/ci-tools/duckdb-$DUCKDB_VERSION-$duckdb_arch.gz"
  [[ -f "$cached" ]] || curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$cached" \
    "https://github.com/duckdb/duckdb/releases/download/$DUCKDB_VERSION/duckdb_cli-linux-$duckdb_arch.gz"
  cp "$cached" "${RUNNER_TEMP:-/tmp}/duckdb/duckdb.gz"
  echo "$DUCKDB_SHA256  ${RUNNER_TEMP:-/tmp}/duckdb/duckdb.gz" | sha256sum -c -
  gunzip -f "${RUNNER_TEMP:-/tmp}/duckdb/duckdb.gz"
  chmod +x "${RUNNER_TEMP:-/tmp}/duckdb/duckdb"
  [[ -z "${GITHUB_PATH:-}" ]] || echo "${RUNNER_TEMP:-/tmp}/duckdb" >>"$GITHUB_PATH"
fi

if [[ "$leg_needs" == *lefthook* ]]; then
  bash .github/scripts/pr-require-checks/install-lefthook.sh
fi
