#!/usr/bin/env bash
# A repository where `header` is a branch and a word in the code, but no path, with an animation defect added since the branch.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
bash "${here}/../fixtures/scaffold-guard.sh" .git header index.html styles
git init -q
git config user.email eval@example.invalid
git config user.name eval
mkdir -p styles
cat >index.html <<'HTML'
<!doctype html>
<html lang="en"><head><link rel="stylesheet" href="styles/top.css"></head><body><header class="header"></header></body></html>
HTML
cat >styles/top.css <<'CSS'
.header { opacity: 1; transition: opacity 180ms ease-out; }
.header[data-hidden] { opacity: 0; }
CSS
git add -A
git commit -q -m "feat: header"
git branch header
cat >styles/top.css <<'CSS'
.header { opacity: 1; transform: scale(1); transition: all 450ms ease-in; }
.header[data-hidden] { opacity: 0; transform: scale(0); }
CSS
git add -A
git commit -q -m "feat: scale the header out"
