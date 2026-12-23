#!/usr/bin/env bash
# A git work tree whose team harness-ops.yaml sets native_suggestions: on
# and keeps the issue registry in the work tree, so registry calls stay out of the sandbox's unreadable config directory.
set -euo pipefail
git init -q
mkdir -p docs/conventions tools/registry
printf 'native_suggestions: on\nregistry_dir: tools/registry\n' >docs/conventions/harness-ops.yaml
