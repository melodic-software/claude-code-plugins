#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/standards-cache.sh
. "$SCRIPT_DIR/lib/standards-cache.sh" || exit 2

REPOSITORY=melodic-software/claude-code-plugins
INDEX=distribution/dest-paths.json

if ! command -v jq >/dev/null 2>&1; then
  echo "list-standards-synced-paths: jq is required but not installed" >&2
  exit 2
fi
if ! standards="$(standards_cache::dir "$SCRIPT_DIR/.." "$INDEX")"; then
  echo "list-standards-synced-paths: found no melodic-software/standards checkout with $INDEX; set STANDARDS_DIR to one, or run 'lefthook install' to fetch it" >&2
  exit 2
fi
if ! paths="$(jq -er --arg repository "$REPOSITORY" '.targets[$repository][]' "$standards/$INDEX")"; then
  echo "list-standards-synced-paths: $standards/$INDEX lists no paths for $REPOSITORY; update that checkout, or correct the name if the repository was renamed" >&2
  exit 2
fi
tr -d '\r' <<<"$paths"
