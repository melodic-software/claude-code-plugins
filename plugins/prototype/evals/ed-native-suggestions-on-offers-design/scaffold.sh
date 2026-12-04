#!/usr/bin/env bash
# A git work tree with no prototype.yaml or rendered-views file at any layer, so the medium is unset and native suggestions resolve on by default.
set -euo pipefail

git init -q -b main
