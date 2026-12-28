#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
if command -v flock >/dev/null 2>&1; then
  mkdir -p .dist
  exec 9>.dist/shared-files.lock
  flock -x 9
fi
if ! node -e 'process.exit(parseInt(process.versions.node) < 24 ? 1 : 0)'; then
  echo 'Shared plugin files need Node 24 or newer on PATH. Install it, then retry.' >&2
  exit 1
fi
if ! node shared-files.mjs >/dev/null; then
  echo 'Could not fetch shared plugin files. Check Git, Node and access to the pinned commit, then run node shared-files.mjs in the plugin checkout.' >&2
  exit 1
fi
exec node scripts/plugin-bundles/link-library.ts
