#!/usr/bin/env bash
set -e
: "${RUNNER_TEMP:=}" "${GITHUB_PATH:=}"
TYPOS_VERSION=1.53.0
bin=${1:?usage: install-pinned-typos.sh <bin-dir> [cache-dir]}
cache=${2:-}
case "${RUNNER_ARCH:-$(uname -m)}" in
  X64 | x86_64 | amd64)
    asset="typos-v${TYPOS_VERSION}-x86_64-unknown-linux-musl.tar.gz"
    TYPOS_SHA256=e9f7ad767336661a22b4977e929bdb8fef3d3d1ddb630e0cace651058e762681
    ;;
  ARM64 | aarch64 | arm64)
    asset="typos-v${TYPOS_VERSION}-aarch64-unknown-linux-musl.tar.gz"
    TYPOS_SHA256=836dc050ba38f728ec8ed35ecb6d47d2959a8a6a9f22003c2dac0e08e605f7e6
    ;;
  *)
    echo "::error::install-pinned-typos.sh supports Linux X64 and ARM64 runners, not ${RUNNER_ARCH:-$(uname -m)}"
    exit 1
    ;;
esac
url="https://github.com/crate-ci/typos/releases/download/v$TYPOS_VERSION/$asset"
mkdir -p "$bin"
if [[ -n "$cache" && -f "$cache/asset" ]]; then
  archive="$cache/asset"
elif [[ -n "$cache" ]]; then
  mkdir -p "$cache"
  archive="$cache/$asset"
  [[ -f "$archive" ]] || curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$archive" "$url"
else
  archive="$RUNNER_TEMP/$asset"
  curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$archive" "$url"
fi
echo "$TYPOS_SHA256  $archive" | sha256sum -c - ||
  {
    echo "::error::$asset does not match TYPOS_SHA256"
    exit 1
  }
tar -xzf "$archive" -C "$bin" ./typos
chmod 0755 "$bin/typos"
[[ -n "$cache" ]] || rm -f "$archive"
[[ -z "$GITHUB_PATH" ]] || echo "$bin" >>"$GITHUB_PATH"
line=$("$bin/typos" --version | sed -n 1p)
echo "$line"
[[ "$line" == *"$TYPOS_VERSION"* ]] || {
  echo "::error::typos reports '$line', not $TYPOS_VERSION"
  exit 1
}
