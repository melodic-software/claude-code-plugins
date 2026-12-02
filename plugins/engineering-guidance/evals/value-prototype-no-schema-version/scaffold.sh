#!/usr/bin/env bash
# An unreleased Python CLI that reads the org guidance from melodic-software/standards.
set -euo pipefail
git init -q .
mkdir -p docs/conventions src/notely
printf 'standards_repository: melodic-software/standards\n' >docs/conventions/source-control.yaml
cat >pyproject.toml <<'TOML'
[project]
name = "notely"
version = "0.1.0.dev0"
requires-python = ">=3.11"

[project.scripts]
notely = "notely.cli:main"
TOML
printf '# notely\n\nA note-taking CLI. Status: prototype. No release has shipped and nobody runs it yet.\n' >README.md
printf '' >src/notely/__init__.py
