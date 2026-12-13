#!/usr/bin/env bash
set -euo pipefail

src="${1:-.github/scripts/lib/install-pinned-goimports.sh}"
github_output="${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
sed -n 's/^GO_VERSION=\(.*\)/go=\1/p; s/^GOIMPORTS_VERSION=\(.*\)/goimports=\1/p' "$src" >>"$github_output"
