#!/usr/bin/env bash
set -euo pipefail

DUCKDB_VERSION=v1.5.6
DUCKDB_SHA256_X64=cce2687a38681db644c248198b99ecd86170ff47e324c5f33e50c0042f142839
DUCKDB_SHA256_ARM64=1af0541e649a3ae34eb20eec2ca564308bf0e8993e5d6dba6be77bfb289a2718

case "${RUNNER_ARCH:-$(uname -m)}" in
  X64 | x86_64 | amd64)
    duckdb_arch=amd64
    DUCKDB_SHA256=$DUCKDB_SHA256_X64
    ;;
  ARM64 | aarch64 | arm64)
    duckdb_arch=arm64
    DUCKDB_SHA256=$DUCKDB_SHA256_ARM64
    ;;
  *)
    echo "::error::unsupported DuckDB runner architecture: ${RUNNER_ARCH:-$(uname -m)}"
    exit 1
    ;;
esac

cache_only=0
if [[ "${1:-}" == "--cache-only" ]]; then
  cache_only=1
  shift
fi

bin="${1:?usage: install-pinned-duckdb.sh [--cache-only] <bin-dir> <cache-dir>}"
cache="${2:?usage: install-pinned-duckdb.sh [--cache-only] <bin-dir> <cache-dir>}"

mkdir -p "$bin" "$cache"
cached="$cache/duckdb-$DUCKDB_VERSION-$duckdb_arch.gz"
[[ -f "$cached" ]] || curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$cached" \
  "https://github.com/duckdb/duckdb/releases/download/$DUCKDB_VERSION/duckdb_cli-linux-$duckdb_arch.gz"
cp "$cached" "$bin/duckdb.gz"
echo "$DUCKDB_SHA256  $bin/duckdb.gz" | sha256sum -c -
if ((cache_only == 0)); then
  gunzip -f "$bin/duckdb.gz"
  chmod +x "$bin/duckdb"
  [[ -z "${GITHUB_PATH:-}" ]] || echo "$bin" >>"$GITHUB_PATH"
else
  rm -f "$bin/duckdb.gz"
fi
