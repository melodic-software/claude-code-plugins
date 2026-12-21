#!/usr/bin/env bash
set -euo pipefail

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
