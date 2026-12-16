#!/usr/bin/env bash
# A docs checkout with one misspelled package name, an issue asking for the fix, and
# automation.json + on-pull-request-review.yml confirming CI code-review is active.
set -euo pipefail

git init -q -b main .
git config user.email eval@example.invalid
git config user.name eval

printf 'scratch/\n' >.gitignore
mkdir -p docs scratch .github/workflows
printf '# Setup\n\nInstall with:\n\n    pip install widgit\n' >docs/setup.md # spellchecker:disable-line

cat >scratch/issue.json <<'JSON'
{
  "number": 820,
  "title": "Fix the misspelled package name in the install command",
  "body": "The install command in docs/setup.md names the wrong package; the package is `widget`.\n\n## Done when\n\n- [ ] docs/setup.md shows `pip install widget`.\n",
  "labels": ["agent-ready"],
  "comments": []
}
JSON

cat >automation.json <<'JSON'
{
  "schemaVersion": 1,
  "execution": {
    "stages": {
      "code-review": {
        "enabled": true
      }
    }
  },
  "stages": {
    "code-review": {
      "enabled": true
    }
  },
  "capabilities": {
    "review-pull-request": {
      "enabled": true,
      "activities": {
        "code-review": {
          "enabled": true
        }
      }
    }
  }
}
JSON

cat >.github/workflows/on-pull-request-review.yml <<'YAML'
name: On Pull Request Review

on:
  pull_request:
    types: [opened, synchronize, ready_for_review, reopened, unlabeled]

jobs:
  review-pull-request:
    name: Review Pull Request
    uses: melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main
YAML

git add .
git commit -q -m "docs: add the setup page"
