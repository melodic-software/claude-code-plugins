#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=.github/scripts/lib/shared-action-release.bash
. "${BASH_SOURCE[0]%/*}/shared-action-release.bash"

bin_dir=${1:?usage: install-pinned-typos.sh <bin-dir>}
shared_action_release::load typos
release="https://github.com/crate-ci/typos/releases/download/v$VERSION/typos-v$VERSION"
BIN=typos URL="$release-x86_64-unknown-linux-musl.tar.gz" ARCHIVE_MEMBER=./typos \
  URL_ARM64="$release-aarch64-unknown-linux-musl.tar.gz" \
  shared_action_release::install "$bin_dir"
