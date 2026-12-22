#!/usr/bin/env bash
set -e
: "${RUNNER_TEMP:=}" "${GITHUB_PATH:=}"
SHFMT_VERSION=3.14.1
bin=${1:?usage: install-pinned-shfmt.sh <bin-dir> [cache-dir]}
cache=${2:-}
case "${RUNNER_ARCH:-$(uname -m)}" in
  X64 | x86_64 | amd64)
    asset="shfmt_v${SHFMT_VERSION}_linux_amd64"
    SHFMT_SHA256=76e77641faa025814b77f153b29796b8e6fa2fca03e0c76a691608b86c7ea7bf
    ;;
  ARM64 | aarch64 | arm64)
    asset="shfmt_v${SHFMT_VERSION}_linux_arm64"
    SHFMT_SHA256=5f2db09dae91fca848f7adbdd014632e921a383863a2ad7e0450ad3aba0c6489
    ;;
  *)
    echo "::error::install-pinned-shfmt.sh supports Linux X64 and ARM64 runners, not ${RUNNER_ARCH:-$(uname -m)}"
    exit 1
    ;;
esac
url="https://github.com/mvdan/sh/releases/download/v$SHFMT_VERSION/$asset"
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
echo "$SHFMT_SHA256  $archive" | sha256sum -c - ||
  {
    echo "::error::$asset does not match SHFMT_SHA256"
    exit 1
  }
install -D -m 0755 "$archive" "$bin/shfmt"
[[ -n "$cache" ]] || rm -f "$archive"
[[ -z "$GITHUB_PATH" ]] || echo "$bin" >>"$GITHUB_PATH"
line=$("$bin/shfmt" --version | sed -n 1p)
echo "$line"
[[ "$line" == *"$SHFMT_VERSION"* ]] || {
  echo "::error::shfmt reports '$line', not $SHFMT_VERSION"
  exit 1
}
