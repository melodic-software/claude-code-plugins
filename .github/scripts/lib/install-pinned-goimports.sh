#!/usr/bin/env bash
set -e
: "${RUNNER_TEMP:=}" "${GITHUB_PATH:=}"
GO_VERSION=1.27.5
GO_SHA256_X64=174b28eaedab04ef98bf14ee72d24122d14f66fcde618c76028b61d9f88fff91
GO_SHA256_ARM64=6646f0fca41f88090aef3ebbfc2b93a80b33c329f16f8a140302809eea0ebbdb
GOIMPORTS_VERSION=v0.54.0
bin=${1:?usage: install-pinned-goimports.sh <bin-dir> [cache-dir]}
cache=${2:-$RUNNER_TEMP}
case "${RUNNER_ARCH:-$(uname -m)}" in
  X64 | x86_64 | amd64)
    asset="go$GO_VERSION.linux-amd64.tar.gz"
    GO_SHA256=$GO_SHA256_X64
    ;;
  ARM64 | aarch64 | arm64)
    asset="go$GO_VERSION.linux-arm64.tar.gz"
    GO_SHA256=$GO_SHA256_ARM64
    ;;
  *)
    echo "::error::install-pinned-goimports.sh supports Linux X64 and ARM64 runners, not ${RUNNER_ARCH:-$(uname -m)}"
    exit 1
    ;;
esac
archive="$cache/$asset"
mkdir -p "$bin" "$cache"
[[ -f "$archive" ]] || curl -fSL --no-progress-meter --retry 7 --retry-all-errors -o "$archive" "https://go.dev/dl/$asset"
echo "$GO_SHA256  $archive" | sha256sum -c - ||
  {
    echo "::error::$asset does not match GO_SHA256"
    exit 1
  }
tar -xzf "$archive" -C "$RUNNER_TEMP"
go="$RUNNER_TEMP/go/bin/go"
[[ "$("$go" env GOVERSION)" == "go$GO_VERSION" ]] || {
  echo "::error::$asset does not hold go$GO_VERSION"
  exit 1
}
GOBIN="$bin" GOTOOLCHAIN=local "$go" install "golang.org/x/tools/cmd/goimports@$GOIMPORTS_VERSION"
echo "$bin" >>"$GITHUB_PATH"
echo "$RUNNER_TEMP/go/bin" >>"$GITHUB_PATH"
