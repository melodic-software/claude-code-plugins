#!/usr/bin/env bash
set -euo pipefail

LEFTHOOK_VERSION=2.3.3
LEFTHOOK_SHA256_X64=4c3fe083094aac832cd739a7bc66db729d176c4094b5a6440de122634504d7d7
LEFTHOOK_SHA256_ARM64=88f74d941442643f64d47ae88b0d7ab9bd33b96d2ebf561996cb4f2fe03b2956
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
