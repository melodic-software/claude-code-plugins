#!/usr/bin/env bash
set -euo pipefail

LEFTHOOK_VERSION=2.2.2
LEFTHOOK_SHA256_X64=4fbf89eb7748c6aed84d833ee1a29edac48fae614468ca9a82896ec32f2800b6
LEFTHOOK_SHA256_ARM64=a4d4bf78d902af1a148bf0662af08e13b791061e46e6e2183b0660eed96b43f6
case "${RUNNER_ARCH:-$(uname -m)}" in
  X64 | x86_64 | amd64)
    asset="lefthook_${LEFTHOOK_VERSION}_Linux_x86_64"
    LEFTHOOK_SHA256=$LEFTHOOK_SHA256_X64
    ;;
  ARM64 | aarch64 | arm64)
    asset="lefthook_${LEFTHOOK_VERSION}_Linux_arm64"
    LEFTHOOK_SHA256=$LEFTHOOK_SHA256_ARM64
    ;;
  *)
    echo "::error::install-lefthook.sh supports Linux X64 and ARM64 runners, not ${RUNNER_ARCH:-$(uname -m)}"
    exit 1
    ;;
esac
bin="$HOME/.local/bin"
mkdir -p "$bin" "$HOME/.cache/ci-tools"
cached="$HOME/.cache/ci-tools/$asset"
[[ -f "$cached" ]] || curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$cached" \
  "https://github.com/evilmartians/lefthook/releases/download/v$LEFTHOOK_VERSION/$asset"
cp "$cached" "$bin/lefthook"
echo "$LEFTHOOK_SHA256  $bin/lefthook" | sha256sum -c -
chmod +x "$bin/lefthook"
[[ -z "${GITHUB_PATH:-}" ]] || echo "$bin" >>"$GITHUB_PATH"
test "$("$bin/lefthook" version)" = "$LEFTHOOK_VERSION"
