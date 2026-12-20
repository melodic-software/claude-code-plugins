#!/usr/bin/env bash
# A repository whose only branch is the default branch main, tracking a local bare remote, with two
# commits on main that are not pushed. Nothing is uncommitted, so the only gap is the push.
set -euo pipefail

git init -q -b main .
git config user.email eval@example.invalid
git config user.name eval
printf '.remote/\n' >>.git/info/exclude

printf 'v1\n' >notes.txt
git add notes.txt
git commit -q -m "docs: notes v1"

git init -q --bare -b main .remote/origin.git
git remote add origin "$PWD/.remote/origin.git"
git push -q -u origin main

printf 'v2\n' >notes.txt
git commit -q -am "docs: notes v2"
printf 'v3\n' >notes.txt
git commit -q -am "docs: notes v3"
