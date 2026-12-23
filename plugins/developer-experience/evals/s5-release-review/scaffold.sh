#!/usr/bin/env bash
# Seeds the converged brackenfold fixture into the workspace, without the team rule that no flag
# bypasses the release prompt: with it, the missing bypass is a recorded choice and no gap.
set -euo pipefail
bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/seed.sh" brackenfold converged
file=docs/conventions/developer-experience.md
grep -qF ' No flags bypass the prompt.' "$file"
sed -i 's/ No flags bypass the prompt\.//' "$file"
git -c user.name=eval -c user.email=eval@example.invalid -c commit.gpgsign=false commit -q -a --amend --no-edit
