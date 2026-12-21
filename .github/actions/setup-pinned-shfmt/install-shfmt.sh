#!/usr/bin/env bash
set -euo pipefail

RUNNER_OS="${RUNNER_OS:-}"
RUNNER_ARCH="${RUNNER_ARCH:-$(uname -m)}"
BIN_DIR="${BIN_DIR:-}"
CACHE_DIR="${CACHE_DIR:-}"
GITHUB_PATH="${GITHUB_PATH:-}"

version=v3.14.1
case "$RUNNER_OS/$RUNNER_ARCH" in
  Linux/X64 | Linux/x86_64 | Linux/amd64)
    asset="shfmt_${version}_linux_amd64"
    name=shfmt
    sum=76e77641faa025814b77f153b29796b8e6fa2fca03e0c76a691608b86c7ea7bf
    ;;
  Linux/ARM64 | Linux/aarch64 | Linux/arm64)
    asset="shfmt_${version}_linux_arm64"
    name=shfmt
    sum=5f2db09dae91fca848f7adbdd014632e921a383863a2ad7e0450ad3aba0c6489
    ;;
  Windows/X64 | Windows/x86_64 | Windows/amd64)
    asset="shfmt_${version}_windows_amd64.exe"
    name=shfmt.exe
    sum=13629ce28442ca80b6b5a819f7574ab39e1c28c6e26734ca816c9714e04851df
    ;;
  *)
    echo "::error::setup-pinned-shfmt supports Linux (X64/ARM64) and Windows (X64) runners, not $RUNNER_OS/$RUNNER_ARCH"
    exit 1
    ;;
esac

bin=${BIN_DIR:-$HOME/.local/bin}
bin=${bin/#'~/'/$HOME/}
url="https://github.com/mvdan/sh/releases/download/$version/$asset"
mkdir -p "$bin"
if [[ -n "$CACHE_DIR" ]]; then
  cache=${CACHE_DIR/#'~/'/$HOME/}
  mkdir -p "$cache"
  [[ -f "$cache/$asset" ]] ||
    curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$cache/$asset" "$url"
  cp "$cache/$asset" "$bin/$name"
else
  curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$bin/$name" "$url"
fi
echo "$sum  $bin/$name" | sha256sum -c -
if [[ "$RUNNER_OS" == Windows ]]; then
  cygpath -w "$bin" >>"$GITHUB_PATH"
else
  chmod +x "$bin/$name"
  echo "$bin" >>"$GITHUB_PATH"
fi
got=$("$bin/$name" --version)
[[ "$got" == "$version" ]] || {
  echo "::error::shfmt --version printed '$got', not $version"
  exit 1
}
