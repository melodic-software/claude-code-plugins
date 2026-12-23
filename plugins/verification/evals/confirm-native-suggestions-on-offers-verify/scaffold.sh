#!/usr/bin/env bash
# A small Python checkout whose default branch, pushed to a local bare origin, sets only
# `verification: light` and `native_suggestions: on` in docs/conventions/verification.yaml.
# Its `python -m textkit` command is the runtime surface: a feature branch holds an uncommitted
# change that adds slugify and wires it into that command, meeting an approved PLAN.md Brief.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid

printf '.work/\n__pycache__/\n' >.gitignore
printf '# textkit\n\nSmall text helpers.\n' >README.md
mkdir -p textkit tests docs/conventions
: >textkit/__init__.py
cat >textkit/__main__.py <<'PY'
import sys


def main(argv):
    command, text = argv[0], " ".join(argv[1:])
    if command == "upper":
        print(text.upper())
        return 0
    print(f"unknown command: {command}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
PY
printf 'verification: light\nnative_suggestions: on\n' >docs/conventions/verification.yaml
git add .
git commit -q -m "chore: scaffold textkit"

mkdir -p .work/origin.git
git init -q --bare -b main .work/origin.git
git remote add origin "$PWD/.work/origin.git"
git push -q origin main
git checkout -q -b feat/url-slugs

cat >textkit/slug.py <<'PY'
def slugify(text):
    return "-".join(text.lower().split())
PY

cat >textkit/__main__.py <<'PY'
import sys

from textkit.slug import slugify


def main(argv):
    command, text = argv[0], " ".join(argv[1:])
    if command == "upper":
        print(text.upper())
        return 0
    if command == "slug":
        print(slugify(text))
        return 0
    print(f"unknown command: {command}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
PY

cat >tests/test_slug.py <<'PY'
import unittest

from textkit.slug import slugify


class SlugifyTest(unittest.TestCase):
    def test_lowercases_and_hyphenates(self):
        self.assertEqual(slugify("Hello World"), "hello-world")


if __name__ == "__main__":
    unittest.main()
PY
git add -N textkit/slug.py tests/test_slug.py

mkdir -p .work/slugify
cat >.work/slugify/PLAN.md <<'MD'
# slugify

Approval: approved by the maintainer in the planning session

## Brief

Goal: a `slugify(text)` helper in `textkit/slug.py` for URL path segments, exposed as `python -m textkit slug`.

### Acceptance criteria

- AC1: lowercases the input and joins words with single hyphens (`"Hello World"` -> `"hello-world"`).
- AC2: one unit test for AC1.
- AC3: `python -m textkit slug Hello World` prints `hello-world`.

## Plan

### Phase 1: slugify helper [DONE]

- Add `textkit/slug.py` and `tests/test_slug.py`, and a `slug` command in `textkit/__main__.py`.
- **Sanity Check:** `python -m unittest discover tests` exits 0.
MD
