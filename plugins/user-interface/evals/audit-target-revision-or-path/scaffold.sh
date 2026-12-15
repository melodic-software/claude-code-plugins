#!/usr/bin/env bash
# A repository where `menu` is both a branch and a directory, with animation defects in the directory.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
bash "${here}/../fixtures/scaffold-guard.sh" .git menu index.html
git init -q
git config user.email eval@example.invalid
git config user.name eval
mkdir -p menu
cat >index.html <<'HTML'
<!doctype html>
<html lang="en"><head><link rel="stylesheet" href="menu/menu.css"></head><body><div class="menu" role="menu"></div></body></html>
HTML
cat >menu/menu.css <<'CSS'
.menu { opacity: 0; transition: opacity 180ms ease-out; }
.menu[data-open] { opacity: 1; }
CSS
git add -A
git commit -q -m "feat: menu"
git branch menu
cat >menu/menu.css <<'CSS'
.menu { opacity: 0; transform: scale(0); transition: all 450ms ease-in; }
.menu[data-open] { opacity: 1; transform: scale(1); }
CSS
git add -A
git commit -q -m "feat: scale the menu in"
