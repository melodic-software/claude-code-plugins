#!/usr/bin/env bash
# user-config/CLAUDE.md stands in for the person's user CLAUDE.md, which a sandboxed run cannot
# read: its folder exists, the file does not, and git ignores it. Run after repo.sh.
set -euo pipefail
mkdir -p user-config
printf '/user-config/\n' >>.git/info/exclude
