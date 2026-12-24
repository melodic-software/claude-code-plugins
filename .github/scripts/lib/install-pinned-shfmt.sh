#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=.github/scripts/lib/shared-action-release.bash
. "${BASH_SOURCE[0]%/*}/shared-action-release.bash"

bin_dir=${1:?usage: install-pinned-shfmt.sh <bin-dir>}
shared_action_release::load shfmt
release="https://github.com/mvdan/sh/releases/download/v$VERSION/shfmt_v${VERSION}_linux"
BIN=shfmt URL="${release}_amd64" URL_ARM64="${release}_arm64" ARCHIVE_MEMBER='' \
  shared_action_release::install "$bin_dir"
