#!/usr/bin/env bash
# A git work tree with no convention-home pointer, so the plugin reads docs/conventions/writing.yaml.
set -euo pipefail
git init -q
mkdir -p docs/conventions
printf 'native_suggestions: off\n' >docs/conventions/writing.yaml
