#!/usr/bin/env bash
# A git repository with no retired leftovers, so check reports a clean retirements row.
set -euo pipefail
git init -q -b main
printf '# demo\n' >README.md
