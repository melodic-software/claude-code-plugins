#!/usr/bin/env bash
# Seeds the eval workspace with comment tooling, app.sh, and one commit.
set -euo pipefail

bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/comment-tooling-seed.sh"
cp "$(dirname "${BASH_SOURCE[0]}")/fixture/app.sh.txt" app.sh
git init -q
git add app.sh
git -c user.name=eval -c user.email=eval@example.invalid commit -q -m "add app"
