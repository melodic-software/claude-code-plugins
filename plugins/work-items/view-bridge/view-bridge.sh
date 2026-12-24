#!/usr/bin/env bash
# GENERATED from lib/session-bridge/view-bridge.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
too_old=""
for name in python3 python; do
  candidate=$(command -v "$name" 2>/dev/null) || continue
  [[ -s "$candidate" ]] || continue
  if version=$("$candidate" -c "import sys; sys.stdout.write('%d.%d' % sys.version_info[:2]); sys.exit(sys.version_info < (3, 10))" 2>/dev/null) &&
    [[ -n "$version" ]]; then
    exec "$candidate" "$here/view_bridge.py" "$@"
  fi
  [[ -z "$version" ]] || too_old=${too_old:-"$candidate is Python $version"}
done
echo "missing prerequisite: python3 3.10 or later (${too_old:-no python3 or python on PATH runs}). Install it from https://www.python.org/downloads/ and put it first on PATH." >&2
exit 2
