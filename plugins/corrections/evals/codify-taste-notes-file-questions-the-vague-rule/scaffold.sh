#!/usr/bin/env bash
set -euo pipefail
here="$(dirname "${BASH_SOURCE[0]}")"
bash "$here/../fixtures/repo.sh"
mkdir -p notes
cat >notes/ui-rules.md <<'EOF'
# Draft UI rules

- Anything that opens closes in 60% of its entrance duration, because a person who dismissed it is
  already done with it.
- Shadows should be tasteful.
EOF
