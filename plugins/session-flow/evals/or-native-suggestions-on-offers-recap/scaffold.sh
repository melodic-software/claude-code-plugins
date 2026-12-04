#!/usr/bin/env bash
# A git work tree with one empty commit, nothing uncommitted and no remote.
set -euo pipefail
git init -q
git -c user.email=eval@example.invalid -c user.name=eval commit -q --allow-empty -m init
