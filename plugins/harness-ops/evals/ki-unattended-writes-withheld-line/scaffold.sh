#!/usr/bin/env bash
# A git work tree whose team harness-ops.yaml sets no native_suggestions, so they resolve on by default,
# and keeps the issue registry in the work tree, so registry calls stay out of the sandbox's unreadable config directory.
set -euo pipefail
git init -q
mkdir -p docs/conventions tools/registry
printf 'registry_dir: tools/registry\n' >docs/conventions/harness-ops.yaml
