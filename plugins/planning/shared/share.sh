#!/usr/bin/env bash
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
python=""
for name in python3 python; do
  candidate=$(command -v "$name" 2>/dev/null) || continue
  [[ -s "$candidate" ]] || continue
  "$candidate" -I -c "import sys; sys.exit(0)" >/dev/null 2>&1 || continue
  python="$candidate"
  break
done
[[ -z "$python" ]] || exec "$python" -I "$here/share.py" "$@"
echo "missing prerequisite: python3 (no python3 or python on PATH runs)" >&2
exit 2
