#!/usr/bin/env bash
set -euo pipefail
here="$(dirname "${BASH_SOURCE[0]}")"
bash "$here/../fixtures/repo.sh"
cat >DESIGN.md <<'EOF'
---
version: alpha
name: Ledger
rounded:
  sm: 4px
  md: 8px
components:
  card:
    rounded: "{rounded.md}"
---

## Overview

Quiet and dense, for people who keep books all day.

## Components

Cards group one record each.

## Do's and Don'ts

- Do keep one primary button per view.
EOF
cat >AGENTS.md <<'EOF'
Run `npm test` before committing.
EOF
git add .
git commit -q -m "docs: add design notes"
