#!/usr/bin/env bash
set -euo pipefail

LEFTHOOK_VERSION=2.3.3
LEFTHOOK_SHA256_X64=4c3fe083094aac832cd739a7bc66db729d176c4094b5a6440de122634504d7d7
LEFTHOOK_SHA256_ARM64=88f74d941442643f64d47ae88b0d7ab9bd33b96d2ebf561996cb4f2fe03b2956
LEFTHOOK_SHA256_WINDOWS_X64=145a1ebd724a9d3ef032fd8f3267a44dd5198756c73c05502894e3d35fb6a036
name=lefthook
case "${RUNNER_OS:-Linux}-${RUNNER_ARCH:-$(uname -m)}" in
  Windows-X64)
    name=lefthook.exe
    asset="lefthook_${LEFTHOOK_VERSION}_Windows_x86_64.exe"
    LEFTHOOK_SHA256=$LEFTHOOK_SHA256_WINDOWS_X64
    ;;
  Linux-X64 | Linux-x86_64 | Linux-amd64)
    asset="lefthook_${LEFTHOOK_VERSION}_Linux_x86_64"
    LEFTHOOK_SHA256=$LEFTHOOK_SHA256_X64
    ;;
  Linux-ARM64 | Linux-aarch64 | Linux-arm64)
    asset="lefthook_${LEFTHOOK_VERSION}_Linux_arm64"
    LEFTHOOK_SHA256=$LEFTHOOK_SHA256_ARM64
    ;;
  *)
    echo "::error::install-lefthook.sh supports Linux X64 and ARM64 and Windows X64 runners, not ${RUNNER_OS:-Linux} ${RUNNER_ARCH:-$(uname -m)}"
    exit 1
    ;;
esac
bin="$HOME/.local/bin"
mkdir -p "$bin" "$HOME/.cache/ci-tools"
cached="$HOME/.cache/ci-tools/$asset"
[[ -f "$cached" ]] || curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$cached" \
  "https://github.com/evilmartians/lefthook/releases/download/v$LEFTHOOK_VERSION/$asset"
cp "$cached" "$bin/$name"
echo "$LEFTHOOK_SHA256  $bin/$name" | sha256sum -c -
chmod +x "$bin/$name"
[[ -z "${GITHUB_PATH:-}" ]] || { cygpath -w "$bin" 2>/dev/null || echo "$bin"; } >>"$GITHUB_PATH"
test "$("$bin/$name" version)" = "$LEFTHOOK_VERSION"
